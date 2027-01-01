import 'dart:math' as math;
import 'forms.dart';
import 'units.dart';

sealed class Estimate {
  const Estimate();
}

typedef BarGroup = ({String grade, double diameterFt});
typedef BarLine = ({
  String mark,
  BarGroup group,
  int pieces,
  String cutFt,
  double feet,
  double kgPerFoot,
  double kg,
});

class SteelEstimate extends Estimate {
  final String reference;
  final double allowancePercent;
  final List<BarLine> lines;
  final Map<BarGroup, ({double feet, double kg})> groups = {};
  double baseKg = 0;
  double lengthFt = 0;
  double get extraKg => baseKg * allowancePercent / 100;
  double get totalKg => baseKg + extraKg;

  SteelEstimate._(this.reference, this.allowancePercent, this.lines) {
    for (final line in lines) {
      final current = groups[line.group] ?? (feet: 0.0, kg: 0.0);
      groups[line.group] = (
        feet: current.feet + line.feet,
        kg: current.kg + line.kg,
      );
      baseKg += line.kg;
      lengthFt += line.feet;
    }
  }

  static BarLine _line(Values row) {
    final diameter = ratio(Draft.ticks(row, 'diameter'), ticksPerFoot);
    final radiusFt = diameter / 2;
    final kgPerFoot = math.pi * radiusFt * radiusFt * kgPerCubicFoot;
    final pieces = int.parse(row['count']!);
    final feet = ratio(Draft.ticks(row, 'length'), ticksPerFoot) * pieces;
    return (
      mark: row['mark']!.trim(),
      group: (grade: row['grade']!.trim(), diameterFt: diameter),
      pieces: pieces,
      cutFt: row['length']!.trim(),
      feet: feet,
      kgPerFoot: kgPerFoot,
      kg: feet * kgPerFoot,
    );
  }
}

BigInt _ceilRatio(BigInt n, BigInt d) => (n + d - BigInt.one) ~/ d;

class BrickEstimate extends Estimate {
  final BigInt _gross, _openings, _module, _waste;
  BrickEstimate._(this._gross, this._openings, this._module, this._waste);

  BigInt get _net => _gross - _openings;
  double get grossFt2 => ratio(_gross, ticksPerSquareFoot);
  double get openingsFt2 => ratio(_openings, ticksPerSquareFoot);
  double get netFt2 => ratio(_net, ticksPerSquareFoot);
  double get moduleFt2 => ratio(_module, ticksPerSquareFoot);
  double get perFt2 => 1 / moduleFt2;
  double get allowancePercent => ratio(_waste, decimalScale);
  BigInt get base => _ceilRatio(_net, _module);
  BigInt get total {
    final hundred = BigInt.from(100) * decimalScale;
    return _ceilRatio(_net * (hundred + _waste), _module * hundred);
  }
}

typedef Outcome = ({Values errors, Estimate? result});

Outcome calculate(Draft draft) {
  final errors = draft.check();
  if (errors.isNotEmpty) return (errors: errors, result: null);
  final fields = draft.fields;
  if (draft.tool == steel) {
    return (
      errors: errors,
      result: SteelEstimate._(
        fields['reference']!.trim(),
        double.parse(fields['waste']!),
        draft.rows.map(SteelEstimate._line).toList(),
      ),
    );
  }
  BigInt area(Values row) =>
      Draft.ticks(row, 'width') * Draft.ticks(row, 'height');
  final gross = area(fields);
  var openings = BigInt.zero;
  for (final (i, row) in draft.rows.indexed) {
    openings += area(row);
    if (openings >= gross) {
      errors['$i.width'] = 'Openings must leave some wall area';
      return (errors: errors, result: null);
    }
  }
  final module =
      (Draft.ticks(fields, 'brickLength') + Draft.ticks(fields, 'vertical')) *
      (Draft.ticks(fields, 'brickHeight') + Draft.ticks(fields, 'bed'));
  return (
    errors: errors,
    result: BrickEstimate._(
      gross,
      openings,
      module,
      scaledDecimal(fields['waste']!),
    ),
  );
}
