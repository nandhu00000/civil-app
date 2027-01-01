import 'units.dart';

const steel = Tool(
  "Steel Calculator",
  "Sketch rooms or estimate weight from a bar schedule.",
  "Use approved final cut lengths and total counts for one schedule revision. This tool does not design reinforcement.",
  "Bar group",
  [
    ("reference", "Area / schedule revision", "text"),
    ("waste", "Extra allowance", "%"),
  ],
  [
    ("mark", "Bar mark", "text"),
    ("grade", "Grade", "text"),
    ("diameter", "Diameter", "ft"),
    ("length", "Cut length per bar", "ft"),
    ("count", "Total pieces", "pcs"),
  ],
  1,
);
const brick = Tool(
  "Brick Calculator",
  "Estimate bricks after openings and breakage.",
  "One rectangular layer only. Measure the full wall before deductions. Enter brick face sizes without mortar. Check that openings do not overlap.",
  "Opening",
  [
    ("width", "Wall length", "ft"),
    ("height", "Wall height", "ft"),
    ("brickLength", "Brick length", "ft"),
    ("brickHeight", "Brick height", "ft"),
    ("vertical", "Vertical joint", "ft"),
    ("bed", "Bed joint", "ft"),
    ("waste", "Breakage allowance", "%"),
  ],
  [("width", "Width", "ft"), ("height", "Height", "ft")],
  0,
);

typedef Field = (String, String, String);
typedef Values = Map<String, String>;

class Tool {
  final String title, description, hint, row;
  final List<Field> fields, rowFields;
  final int minimum;
  const Tool(
    this.title,
    this.description,
    this.hint,
    this.row,
    this.fields,
    this.rowFields,
    this.minimum,
  );
}

String? errorFor(String raw, String unit) {
  final value = raw.trim();
  if (value.isEmpty) return 'Required';
  if (unit == 'text') return null;
  if (unit == 'pcs') {
    final count = int.tryParse(value);
    return RegExp(r'^\d+$').hasMatch(value) &&
            count != null &&
            count > 0 &&
            count <= 9007199254740991
        ? null
        : 'Enter a positive whole count';
  }
  final number = double.tryParse(value);
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(value) ||
      number == null ||
      !number.isFinite) {
    return 'Use digits and a decimal point';
  }
  final parts = value.split('.');
  final maxDigits = unit == 'ft' ? 10 : 9;
  final precision = unit == 'ft' ? feetPrecision : 6;
  if (parts.first.length > maxDigits ||
      (parts.length == 2 && parts.last.length > precision)) {
    return 'Use up to $maxDigits digits and $precision decimal places';
  }
  return unit != '%' && number <= 0 ? 'Enter a value above zero' : null;
}

class Draft {
  final Tool tool;
  Values fields = {};
  final rows = <Values>[];
  bool? _inFeet;
  Draft(this.tool) {
    reset();
  }
  Draft.fromMetric(this.tool) {
    reset();
    _inFeet = false;
  }

  // Keep the original exact value while its displayed conversion is unchanged.
  static final _converted =
      Expando<Map<String, ({String text, BigInt ticks})>>();

  void ensureFeet() {
    if (_inFeet == true) return;
    void convert(Values data, String key, {bool mm = false}) {
      final raw = data[key];
      if (raw == null) return;
      if (errorFor(raw, mm ? 'mm' : 'm') != null) {
        data[key] = '';
        return;
      }
      final ticks = metricTicks(raw, millimetres: mm);
      final text = decimalFeet(ticks);
      data[key] = text;
      (_converted[data] ??= {})[key] = (text: text, ticks: ticks);
    }

    if (tool == steel) {
      for (final row in rows) {
        convert(row, 'diameter', mm: true);
        convert(row, 'length');
      }
    } else {
      for (final data in [fields, ...rows]) {
        convert(data, 'width');
        convert(data, 'height');
      }
      for (final key in ['brickLength', 'brickHeight', 'vertical', 'bed']) {
        convert(fields, key, mm: true);
      }
    }
    _inFeet = true;
  }

  static BigInt ticks(Values data, String key) {
    final original = _converted[data]?[key];
    if (original != null && original.text == data[key]) return original.ticks;
    return feetTicks(data[key]!);
  }

  void reset() {
    _inFeet = true;
    fields = {};
    rows.clear();
    for (int i = 0; i < tool.minimum; i++) {
      rows.add({});
    }
  }

  Values check() {
    ensureFeet();
    final errors = <String, String>{};
    void scan(List<Field> schema, Values data, String prefix) {
      for (final (key, _, unit) in schema) {
        final message = errorFor(data[key] ?? '', unit);
        if (message != null) errors[prefix + key] = message;
      }
    }

    scan(tool.fields, fields, '');
    if (rows.length < tool.minimum) errors['rows'] = 'Add a bar group';
    final marks = <String>{};
    for (final (i, row) in rows.indexed) {
      final prefix = '$i.';
      scan(tool.rowFields, row, prefix);
      if (tool == steel) {
        final mark = (row['mark'] ?? '').trim().toLowerCase();
        if (mark.isNotEmpty && !marks.add(mark)) {
          errors['$i.mark'] = 'Review duplicate bar mark';
        }
      } else {
        for (final dim in ['width', 'height']) {
          if (!errors.containsKey(dim) &&
              !errors.containsKey(prefix + dim) &&
              ticks(row, dim) > ticks(fields, dim)) {
            errors[prefix + dim] = 'Exceeds wall dimension';
          }
        }
      }
    }
    return errors;
  }
}
