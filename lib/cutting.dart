import 'dart:math' as math;
import 'forms.dart';
import 'units.dart';

typedef Fields = Map<String, String>;
typedef MaterialKey = ({String grade, String spec, BigInt diameter});

BigInt lengthOf(String value, {bool zero = false}) {
  if (zero && RegExp(r'^0+(\.0+)?$').hasMatch(value.trim())) return BigInt.zero;
  if (errorFor(value, 'ft') != null) throw const FormatException('length');
  return feetTicks(value);
}

String ft(BigInt n) => '${decimalFeet(n)} ft';
double mass(MaterialKey key, BigInt length) {
  final r = ratio(key.diameter, ticksPerFoot) / 2;
  return math.pi * r * r * kgPerCubicFoot * ratio(length, ticksPerFoot);
}

String requiredText(Fields row, String name) {
  final text = (row[name] ?? '').trim();
  if (text.isEmpty || text.length > 80) throw const FormatException('text');
  return text;
}

MaterialKey materialOf(Fields row) => (
  grade: requiredText(row, 'grade'),
  spec: requiredText(row, 'spec'),
  diameter: lengthOf(row['diameter'] ?? ''),
);
String describe(MaterialKey k) => 'Ø${ft(k.diameter)} · ${k.grade} · ${k.spec}';

class Demand {
  final String room, mark;
  final MaterialKey key;
  final BigInt length;
  final int count;
  Demand(Fields row)
    : room = requiredText(row, 'room'),
      mark = requiredText(row, 'mark'),
      key = materialOf(row),
      length = lengthOf(row['length'] ?? ''),
      count = int.tryParse(row['count'] ?? '') ?? 0 {
    if (!RegExp(r'^\d+$').hasMatch(row['count'] ?? '') ||
        count < 1 ||
        count > 5000) {
      throw const FormatException('count');
    }
  }
}

class Offcut {
  final String id, project, room;
  final MaterialKey key;
  final BigInt length;
  Offcut(this.id, this.project, this.room, this.key, this.length);
  factory Offcut.read(Fields r) => Offcut(
    requiredText(r, 'id'),
    requiredText(r, 'project'),
    r['room']!,
    materialOf(r),
    lengthOf(r['length'] ?? ''),
  );
  Fields get data => {
    'id': id,
    'project': project,
    'room': room,
    'diameter': decimalFeet(key.diameter),
    'grade': key.grade,
    'spec': key.spec,
    'length': decimalFeet(length),
  };
}

class Piece {
  final Demand order;
  final BigInt start, end, loss;
  final bool cut;
  Piece(this.order, this.start, this.end, this.loss, this.cut);
  BigInt get after => end + loss;
}

class Rod {
  Rod(this.number, this.key, this.stock, [this.source]);
  final int number;
  String get id => 'R${number.toString().padLeft(2, '0')}';
  final MaterialKey key;
  final BigInt stock;
  final Offcut? source;
  final pieces = <Piece>[];
  BigInt get available =>
      stock - (pieces.isEmpty ? BigInt.zero : pieces.last.after);
  BigInt get requiredLength =>
      pieces.fold(BigInt.zero, (n, p) => n + p.order.length);
  String get rooms => pieces.map((e) => e.order.room).toSet().join(', ');
  int offset = 0;
  bool fits(BigInt amount, BigInt kerf) =>
      available == amount || available >= amount + kerf;
  void add(Demand order, BigInt kerf) {
    if (order.key != key || !fits(order.length, kerf)) {
      throw const FormatException('fit');
    }
    final start = stock - available;
    final cut = available != order.length;
    pieces.add(
      Piece(order, start, start + order.length, cut ? kerf : BigInt.zero, cut),
    );
  }
}

BigInt sum(Iterable<BigInt> values) =>
    values.fold(BigInt.zero, (a, b) => a + b);

class CuttingPlan {
  final List<Rod> rods;
  final BigInt threshold, kerf;
  final double rate;
  CuttingPlan(this.rods, this.threshold, this.kerf, this.rate) {
    int offset = 0;
    for (final rod in rods) {
      rod.offset = offset;
      offset += rod.pieces.length;
    }
  }
  late final pieces = [for (final rod in rods) ...rod.pieces];
  late final stock = sum(rods.map((r) => r.stock));
  late final purchased = sum(
    rods.where((r) => r.source == null).map((r) => r.stock),
  );
  late final requiredLength = sum(rods.map((r) => r.requiredLength));
  late final reusable = sum(rods.where(canReuse).map((r) => r.available));
  late final loss = sum(pieces.map((p) => p.loss));
  late final waste = stock - requiredLength - reusable;
  bool canReuse(Rod rod) =>
      rod.available > BigInt.zero && rod.available >= threshold;
  double get utilization => 100 * ratio(requiredLength, stock);
  double weight(BigInt Function(Rod) length) =>
      rods.fold(0.0, (a, r) => a + mass(r.key, length(r)));
  late final cost =
      rate * weight((r) => r.source == null ? r.stock : BigInt.zero);
  late final requiredKg = weight((r) => r.requiredLength);
  late final reuseKg = weight((r) => canReuse(r) ? r.available : BigInt.zero);
  late final cuts = pieces.where((p) => p.cut).length;
  Iterable<Offcut> get used => rods.map((r) => r.source).whereType<Offcut>();
}

// Compare a tight new-stock fit with a longest-stock pass. Existing material
// is tried before buying, including short stock that fits only a later piece.
CuttingPlan optimize(
  List<Fields> rows,
  Fields settings,
  List<Offcut> inventory,
) {
  requiredText(settings, 'project');
  if (rows.isEmpty) throw const FormatException('count');
  final kerf = lengthOf(settings['loss'] ?? '', zero: true);
  final minimum = lengthOf(settings['min'] ?? '', zero: true);
  final rate = double.tryParse(settings['price'] ?? '') ?? -1;
  if (rate < 0 || !rate.isFinite || rate > 1e12) {
    throw const FormatException('price');
  }
  final standards =
      (settings['stock'] ?? '')
          .split(',')
          .map((s) => lengthOf(s))
          .toSet()
          .toList()
        ..sort();
  if (standards.length > 24) throw const FormatException('length');
  final orders = rows.map(Demand.new).toList();
  if (orders.fold<int>(0, (n, o) => n + o.count) > 5000) {
    throw const FormatException('count');
  }
  if (inventory.map((e) => e.id).toSet().length != inventory.length) {
    throw const FormatException('duplicate');
  }
  // Group first so the operator can finish one material before switching.
  // Preserve row order on ties so saved progress always refers to the same cuts.
  final batches = <MaterialKey, List<int>>{};
  for (final (i, order) in orders.indexed) {
    (batches[order.key] ??= []).add(i);
  }
  final sorted = <Demand>[];
  for (final indices in batches.values) {
    indices.sort((a, b) {
      final byLength = orders[b].length.compareTo(orders[a].length);
      return byLength == 0 ? a.compareTo(b) : byLength;
    });
    for (final i in indices) {
      sorted.addAll(List.filled(orders[i].count, orders[i]));
    }
  }
  CuttingPlan pass(bool longest) {
    final bins = <Rod>[];
    final unused = [...inventory]
      ..sort(
        (a, b) => a.length == b.length
            ? a.id.compareTo(b.id)
            : a.length.compareTo(b.length),
      );
    for (final order in sorted) {
      final size = order.length;
      Rod? chosen;
      for (final rod in bins) {
        if (rod.key == order.key &&
            rod.fits(size, kerf) &&
            (chosen == null || rod.available < chosen.available)) {
          chosen = rod;
          if (rod.available == size) break;
        }
      }
      if (chosen == null) {
        bool fits(BigInt n) => n == size || n >= size + kerf;
        final pos = unused.indexWhere(
          (s) => s.key == order.key && fits(s.length),
        );
        final source = pos < 0 ? null : unused.removeAt(pos);
        final options = standards.where(fits);
        if (source == null && options.isEmpty) {
          throw const FormatException('fit');
        }
        final length =
            source?.length ?? (longest ? options.last : options.first);
        chosen = Rod(bins.length + 1, order.key, length, source);
        bins.add(chosen);
      }
      chosen.add(order, kerf);
    }
    return CuttingPlan(bins, minimum, kerf, rate);
  }

  final a = pass(false);
  if (standards.length == 1) return a;
  final b = pass(true);
  int bought(CuttingPlan p) => p.rods.where((r) => r.source == null).length;
  for (final delta in [
    bought(a) - bought(b),
    a.purchased.compareTo(b.purchased),
    a.waste.compareTo(b.waste),
    a.cuts - b.cuts,
  ]) {
    if (delta != 0) return delta < 0 ? a : b;
  }
  return a;
}

Fields defaults() => {
  'project': '',
  'stock': '40',
  'loss': '0',
  'min': '1',
  'price': '0',
};
Fields blankOrder() => {
  'mark': '',
  'room': '',
  'grade': '',
  'spec': '',
  'diameter': '',
  'length': '',
  'count': '',
};
List<Fields> example() => [
  for (final (mm, count, length) in [(10, 26, 10), (8, 8, 16)])
    {
      'mark': '$mm mm',
      'grade': 'DEMO',
      'spec': 'Example',
      'diameter': decimalFeet(metricTicks('$mm', millimetres: true)),
      'room': '16 × 10 ft',
      'count': '$count',
      'length': '$length',
    },
];

List<Fields> fieldsList(dynamic data) => [
  for (final item in data as List) Fields.from(item as Map),
];

class Job {
  final String id;
  final Fields settings;
  final List<Fields> orders;
  final List<Offcut> reserved;
  final bool demo;
  int done;
  Job(
    this.id,
    this.settings,
    this.orders,
    this.reserved, {
    this.demo = false,
    this.done = 0,
  });
  late final plan = optimize(orders, settings, reserved);
  late final double? savings = () {
    if (plan.used.isEmpty) return 0.0;
    try {
      return optimize(orders, settings, []).cost - plan.cost;
    } on FormatException {
      return null;
    }
  }();
  bool get complete => done == plan.pieces.length;
  bool processed(Rod r) => done >= r.offset + r.pieces.length;
  Offcut remainder(Rod r) =>
      Offcut('$id-${r.id}', settings['project']!, r.rooms, r.key, r.available);
  Map<String, dynamic> get json => {
    'id': id,
    'settings': settings,
    'orders': orders,
    'reserved': reserved.map((s) => s.data).toList(),
    'demo': demo,
    'done': done,
  };
  factory Job.read(Map data) {
    final job = Job(
      data['id'],
      Fields.from(data['settings']),
      fieldsList(data['orders']),
      fieldsList(data['reserved']).map(Offcut.read).toList(),
      demo: data['demo'],
      done: data['done'],
    );
    if (job.done < 0 || job.done > job.plan.pieces.length) {
      throw const FormatException('progress');
    }
    return job;
  }
}

class Ledger {
  final List<Offcut> stock;
  final Set<String> consumed;
  Job? current;
  Ledger(this.stock, [this.current, Set<String>? previous])
    : consumed = {...?previous};
  Map<String, dynamic> get json => {
    'stock': stock.map((e) => e.data).toList(),
    'job': current?.json,
    'consumed': consumed.toList(),
  };
  factory Ledger.read(Map map) => Ledger(
    fieldsList(map['stock']).map(Offcut.read).toList(),
    map['job'] == null ? null : Job.read(map['job']),
    Set<String>.from(map['consumed'] ?? []),
  );
  Ledger withStock(List<Offcut> items) => Ledger(items, current, consumed);

  Ledger releaseUnused() {
    final active = current!;
    if (active.done != 0) throw StateError('progress');
    final returned = active.plan.used.toList();
    return Ledger(
      [...stock, ...returned],
      null,
      {...consumed}..removeAll(returned.map((s) => s.id)),
    );
  }

  void start(Job job, {required bool confirmed}) {
    if (!confirmed || current?.complete == false || job.done != 0) {
      throw StateError('inactive');
    }
    final used = job.plan.used.toList();
    if (job.demo && used.isNotEmpty) throw StateError('demo');
    for (final s in used) {
      if (consumed.contains(s.id) ||
          !stock.any(
            (r) => r.id == s.id && r.key == s.key && r.length == s.length,
          )) {
        throw StateError('stock');
      }
    }
    consumed.addAll(used.map((e) => e.id));
    stock.removeWhere((r) => consumed.contains(r.id));
    current = job;
  }

  void progress(int count) {
    final job = current!;
    if (count < 0 || count > job.plan.pieces.length) {
      throw RangeError.value(count);
    }
    final before = job.done;
    job.done = count;
    if (job.demo) return;
    for (final r in job.plan.rods.where(job.plan.canReuse)) {
      if ((before >= r.offset + r.pieces.length) == job.processed(r)) continue;
      final s = job.remainder(r);
      stock.removeWhere((e) => e.id == s.id);
      if (job.processed(r)) stock.add(s);
    }
  }
}
