part of 'cutting_screen.dart';

void showBend(BuildContext context, Piece piece, Translate t) {
  showDialog<void>(
    context: context,
    builder: (_) => BendDialog(piece.order.length, t),
  );
}

class BendProfile {
  final List<BigInt> lengths;
  final List<double> angles;
  final BigInt allowance;
  BendProfile(this.lengths, this.angles, this.allowance);
  BigInt get total => sum(lengths) + allowance;

  factory BendProfile.approved(
    String segments,
    String bends,
    String extra,
    BigInt cut,
  ) {
    final lengths = segments.split(',').map((v) => lengthOf(v)).toList();
    final angles = bends
        .split(',')
        .map((v) => double.tryParse(v.trim()) ?? double.nan)
        .toList();
    if (lengths.length < 2 ||
        angles.length != lengths.length - 1 ||
        angles.any((v) => !v.isFinite || v == 0 || v.abs() >= 180)) {
      throw const FormatException('bend');
    }
    final result = BendProfile(lengths, angles, lengthOf(extra, zero: true));
    if (result.total != cut) throw const FormatException('bend');
    return result;
  }
}

class BendDialog extends StatefulWidget {
  const BendDialog(this.length, this.t, {super.key});
  final BigInt length;
  final Translate t;
  @override
  State<BendDialog> createState() => _BendState();
}

class _BendState extends State<BendDialog> {
  final fields = <String, String>{};
  int mode = 0;
  bool approved = false;
  bool invalid = false;
  BendProfile? shape;
  Translate get t => widget.t;
  void clear(String _) => setState(() {
    approved = false;
    invalid = false;
    shape = null;
  });
  void draw() {
    try {
      final profile = BendProfile.approved(
        fields['segments'] ?? '',
        mode == 1 ? '45,-45' : fields['angles'] ?? '',
        fields['extra'] ?? '',
        widget.length,
      );
      setState(() {
        shape = profile;
        invalid = false;
      });
    } on FormatException {
      setState(() => invalid = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = mode == 0
        ? BendProfile([widget.length], [], BigInt.zero)
        : shape;
    return AlertDialog(
      title: Text(t('Bend diagram', 'வளைவு படம்')),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text('${t('Cut length', 'வெட்டு நீளம்')} · ${ft(widget.length)}'),
              Wrap(
                spacing: 6,
                children: [
                  for (final (i, name) in [
                    t('Straight', 'நேர்'),
                    '45°',
                    t('Custom', 'தனிப்பயன்'),
                  ].indexed)
                    ChoiceChip(
                      label: Text(name),
                      selected: mode == i,
                      onSelected: (_) {
                        mode = i;
                        clear('');
                      },
                    ),
                ],
              ),
              if (mode != 0) ...[
                Text(
                  mode == 1
                      ? t(
                          'Enter three approved straight runs for +45°, −45°.',
                          '+45°, −45° க்கு மூன்று நேரான நீளங்களை இடவும்.',
                        )
                      : t(
                          'Enter comma-separated straight runs and signed turn angles. Use one angle between each pair.',
                          'நேரான நீளங்களையும் ஒவ்வொரு திருப்பத்தின் கோணத்தையும் காற்புள்ளியால் பிரிக்கவும்.',
                        ),
                ),
                input(
                  fields,
                  'segments',
                  t('Straight runs (ft)', 'நேரான நீளங்கள் (ft)'),
                  onChanged: clear,
                ),
                if (mode == 2)
                  input(
                    fields,
                    'angles',
                    t('Angles (°)', 'கோணங்கள் (°)'),
                    onChanged: clear,
                  ),
                input(
                  fields,
                  'extra',
                  t('Total bend allowance (ft)', 'மொத்த வளைவு கூடுதல் (ft)'),
                  numeric: true,
                  onChanged: clear,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t(
                      'These values are from the approved drawing.',
                      'அங்கீகரித்த வரைபட மதிப்புகள்.',
                    ),
                  ),
                  value: approved,
                  onChanged: (v) => setState(() {
                    approved = v!;
                    shape = null;
                  }),
                ),
                FilledButton(
                  onPressed: approved ? draw : null,
                  child: Text(t('Check and draw', 'சரிபார்த்து வரை')),
                ),
                if (invalid)
                  Text(
                    t(
                      'Check angles and runs. Runs plus allowance must equal the scheduled cut length.',
                      'கோணங்களையும் நீளங்களையும் சரிபார்க்கவும். மொத்தம் வெட்டு நீளத்திற்கு சமமாக இருக்க வேண்டும்.',
                    ),
                    style: const TextStyle(color: red),
                  ),
              ],
              if (profile != null) ...[
                SizedBox(
                  height: 132,
                  child: CustomPaint(painter: BendPainter(profile)),
                ),
                Text(
                  '${t("Straight runs", "நேரான நீளங்கள்")} · ${profile.lengths.map(ft).join(" + ")}',
                ),
                for (final (i, angle) in profile.angles.indexed)
                  Text(
                    '${t("Turn after", "திருப்பம்")} ${ft(sum(profile.lengths.take(i + 1)))} · $angle°',
                  ),
                Text('${t("Allowance", "கூடுதல்")} · ${ft(profile.allowance)}'),
                Text('${t("Total", "மொத்தம்")} · ${ft(profile.total)}'),
                Text(
                  t(
                    'Schematic only. Positions use cumulative straight runs. No bend radii inferred.',
                    'காட்சி மட்டும். இடங்கள் நேரான நீளங்களின் கூட்டுத்தொகை. வளைவு ஆரம் கணிக்கப்படவில்லை.',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Close', 'மூடு')),
        ),
      ],
    );
  }
}

class BendPainter extends CustomPainter {
  final BendProfile profile;
  BendPainter(this.profile);
  @override
  void paint(Canvas canvas, Size size) {
    final points = [Offset.zero];
    var radians = 0.0;
    for (final (i, len) in profile.lengths.indexed) {
      points.add(
        points.last + Offset.fromDirection(radians, ratio(len, ticksPerFoot)),
      );
      if (i < profile.angles.length) {
        radians -= profile.angles[i] * math.pi / 180;
      }
    }
    final xs = points.map((p) => p.dx), ys = points.map((p) => p.dy);
    final bounds = Rect.fromLTRB(
      xs.reduce(math.min),
      ys.reduce(math.min),
      xs.reduce(math.max),
      ys.reduce(math.max),
    );
    final scale = math.min(
      (size.width - 24) / bounds.width,
      (size.height - 24) / bounds.height,
    );
    Offset map(Offset p) =>
        size.center(Offset.zero) + (p - bounds.center) * scale;
    final paint = Paint()
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (int i = 1; i < points.length; i++) {
      canvas.drawLine(map(points[i - 1]), map(points[i]), paint..color = blue);
    }
    for (final point in points.skip(1).take(profile.angles.length)) {
      canvas.drawCircle(map(point), 6, paint..color = yellow);
    }
  }

  @override
  bool shouldRepaint(BendPainter old) => old.profile != profile;
}
