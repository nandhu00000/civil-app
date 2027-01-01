// 1 ft = 381/1250 m exactly. This scale represents decimal feet and
// legacy metric dimensions without rounding counts at whole-brick boundaries.
const feetPrecision = 12;
final decimalScale = BigInt.from(10).pow(feetPrecision);
final ticksPerFoot = decimalScale * BigInt.from(381);
final ticksPerSquareFoot = ticksPerFoot * ticksPerFoot;
const kgPerCubicFoot = 7850 * 0.3048 * 0.3048 * 0.3048;

// Cancel common factors before converting large integers to doubles for display.
double ratio(BigInt value, BigInt scale) {
  final factor = value.gcd(scale);
  return (value ~/ factor) / (scale ~/ factor);
}

BigInt scaledDecimal(String value) {
  final parts = value.trim().split('.');
  final fraction = parts.length == 2 ? parts.last : '';
  return BigInt.parse(parts.first + fraction.padRight(feetPrecision, '0'));
}

BigInt feetTicks(String feet) => scaledDecimal(feet) * BigInt.from(381);

BigInt metricTicks(String value, {bool millimetres = false}) {
  final ticks = scaledDecimal(value) * BigInt.from(1250);
  return millimetres ? ticks ~/ BigInt.from(1000) : ticks;
}

String decimalFeet(BigInt ticks) {
  final rounded = (ticks + BigInt.from(190)) ~/ BigInt.from(381);
  final whole = rounded ~/ decimalScale;
  final fraction = (rounded % decimalScale)
      .toString()
      .padLeft(feetPrecision, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty ? '$whole' : '$whole.$fraction';
}
