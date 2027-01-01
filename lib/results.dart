part of 'hub.dart';

String _number(double n, [int digits = 12]) {
  if (n != 0 && n.abs() < 0.000001) return n.toStringAsPrecision(5);
  return double.parse(
    n.toStringAsFixed(digits),
  ).toString().replaceFirst(RegExp(r'\.0$'), '');
}

String _mass(double kg, [int digits = 2]) {
  final fixed = kg.toStringAsFixed(digits);
  return kg > 0 && double.parse(fixed) == 0 ? _number(kg) : fixed;
}

class Results extends StatelessWidget {
  final Estimate estimate;
  const Results(this.estimate, {super.key});

  Widget hero(String label, String value, String detail, Color color) =>
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(24),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(color: ink, fontSize: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Text(label, style: accent.copyWith(color: ink)),
              Text(
                value,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 36,
                ),
              ),
              Text(detail),
            ],
          ),
        ),
      );

  Widget section(String title, List<Widget> children) => Container(
    decoration: BoxDecoration(
      color: const Color(0xff18333c),
      borderRadius: BorderRadius.circular(20),
    ),
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(title, style: accent),
        ...children,
      ],
    ),
  );

  Widget line(String label, String value) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: 12,
    runSpacing: 4,
    children: [
      Text(label),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
    ],
  );

  List<Widget> steelDetails(SteelEstimate s) => [
    hero(
      'ESTIMATED STEEL',
      '${_mass(s.totalKg)} kg',
      '${_mass(s.totalKg / 1000, 5)} t including ${_number(s.allowancePercent)}% allowance',
      const Color(0xffacd9ff),
    ),
    section('SCHEDULE', [
      Text(s.reference),
      line('Cut length', '${_number(s.lengthFt)} ft'),
      line('Scheduled mass', '${_mass(s.baseKg)} kg'),
      line('Extra allowance', '+${_mass(s.extraKg)} kg'),
    ]),
    section('BY GRADE AND DIAMETER', [
      for (final entry in s.groups.entries)
        line(
          '${entry.key.grade} · Ø${_number(entry.key.diameterFt)} ft',
          '${_number(entry.value.feet)} ft  /  ${_mass(entry.value.kg)} kg',
        ),
      const Text(
        'Group weights exclude the allowance. Keep grades separate when ordering.',
      ),
    ]),
    section('BAR MARKS', [
      for (final bar in s.lines) ...[
        line(
          '${bar.mark} · ${bar.group.grade} · Ø${_number(bar.group.diameterFt)} ft',
          '${_mass(bar.kg)} kg',
        ),
        Text(
          '${bar.pieces} pcs · ${_number(bar.feet)} ft × ${_number(bar.kgPerFoot)} kg/ft',
        ),
        if (bar != s.lines.last) const Divider(height: 1),
      ],
    ]),
    const Text(
      'Nominal mass assumes a round section and steel density of 222.2872457472 kg/ft³. Each weight uses the total cut length × π × (diameter in feet ÷ 2)² × density. The allowance applies to the unrounded sum.',
    ),
  ];

  List<Widget> brickDetails(BrickEstimate b) => [
    hero(
      'ESTIMATED QUANTITY',
      '${b.total} ${b.total == BigInt.one ? 'brick' : 'bricks'}',
      'Includes ${_number(b.allowancePercent)}% breakage',
      const Color(0xffffba88),
    ),
    section('WALL AREA', [
      line('Full wall', '${_number(b.grossFt2)} ft²'),
      line('Openings', '−${_number(b.openingsFt2)} ft²'),
      const Divider(height: 1),
      line('Net area', '${_number(b.netFt2)} ft²'),
    ]),
    section('SINGLE LAYER', [
      line('Brick face with joints', '${_number(b.moduleFt2)} ft²'),
      line('Bricks per ft²', _number(b.perFt2, 6)),
      line('Whole bricks before breakage', '${b.base}'),
      line('Extra whole bricks', '+${b.total - b.base}'),
    ]),
    const Text(
      'Net wall area is divided by the brick face area including one vertical joint and one bed joint. Breakage is applied to the unrounded count, then the total is rounded up once. Cuts, bond and reuse may change the actual quantity.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        estimate is SteelEstimate ? 'Steel estimate' : 'Brick estimate',
      ),
    ),
    body: SafeArea(
      child: page([
        if (estimate is SteelEstimate)
          FilledButton.icon(
            onPressed: () => openCutting(context, estimate as SteelEstimate),
            icon: const Icon(Icons.content_cut),
            label: const Text('View Cutting Plan'),
          ),
        ...switch (estimate) {
          SteelEstimate s => steelDetails(s),
          BrickEstimate b => brickDetails(b),
        },
        const Text(
          'Estimate only. Check the drawings, dimensions and supplier information before ordering.',
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit inputs'),
        ),
      ]),
    ),
  );
}
