part of 'cutting_screen.dart';

const blue = Color(0xff62baff),
    yellow = Color(0xffffda64),
    red = Color(0xffff6767),
    green = Color(0xff55da94),
    grey = Color(0xff9ca9b5),
    scrap = Color(0xff384047);

class Operation extends StatefulWidget {
  final Job job;
  final Ledger ledger;
  final bool tamil;
  final Future<void> Function(Ledger) onSave;
  const Operation({
    super.key,
    required this.job,
    required this.ledger,
    required this.tamil,
    required this.onSave,
  });
  @override
  State<Operation> createState() => _OperationState();
}

class _OperationState extends State<Operation>
    with SingleTickerProviderStateMixin {
  late Ledger ledger = widget.ledger;
  late Job job = widget.job;
  CuttingPlan get plan => job.plan;
  late bool started = ledger.current == job;
  late int cursor = math.min(job.done, plan.pieces.length - 1);
  late bool tamil = widget.tamil;
  bool busy = false, playing = false, preview = false;
  late final AnimationController motion;
  String t(String en, String ta) => tamil ? ta : en;
  Rod get rod => plan.rods.lastWhere((r) => r.offset <= cursor);
  int get index => cursor - rod.offset;
  Piece get piece => plan.pieces[cursor];
  String pct(double v) => '${v.toStringAsFixed(2)}%';
  String get disclaimer => job.demo
      ? t(
          'DEMO · Test quantities only. No inventory changes.',
          'மாதிரி மட்டும் · இருப்பு மாறாது.',
        )
      : t(
          'Confirm material and approved schedule before cutting.',
          'வெட்டும் முன் பொருளையும் அங்கீகரித்த பட்டியலையும் சரிபார்க்கவும்.',
        );
  @override
  void initState() {
    super.initState();
    motion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1850),
        )..addStatusListener((status) {
          if (status != AnimationStatus.completed || !playing) return;
          if (cursor + 1 < plan.pieces.length) {
            setState(() => cursor++);
            motion.forward(from: 0);
          } else {
            setState(() => playing = false);
          }
        });
  }

  @override
  void dispose() {
    scroll.dispose();
    motion.dispose();
    super.dispose();
  }

  void jump(int position) {
    motion.stop();
    setState(() {
      cursor = position;
      playing = false;
      preview = false;
    });
  }

  void play({bool replay = false}) {
    if (playing && !replay) {
      motion.stop();
      setState(() => playing = false);
      return;
    }
    setState(() {
      if (replay) cursor = 0;
      if (replay || !preview || motion.isCompleted) motion.value = 0;
      preview = true;
      playing = true;
    });
    motion.forward();
  }

  void message(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> change(
    int target, {
    bool start = false,
    bool reset = false,
  }) async {
    jump(cursor);
    if (start && !job.demo) {
      if (ledger.current?.complete == false) {
        message(
          t(
            'Finish the saved plan before starting another.',
            'முதலில் சேமித்த திட்டத்தை முடிக்கவும்.',
          ),
        );
        return;
      }
      final ids = plan.used.map((s) => '${s.id} · ${ft(s.length)}').join('\n');
      if (!await confirm(
            context,
            t,
            t('Start this plan?', 'திட்டத்தைத் தொடங்கவா?'),
            [
              t(
                'The last saved plan will be replaced. Check all approved inputs.',
                'முந்தைய திட்டம் மாற்றப்படும். உள்ளீடுகளைச் சரிபார்க்கவும்.',
              ),
              if (ids.isNotEmpty)
                t(
                  'Reserve and deduct these offcuts now?',
                  'இம்மீதிகளை இப்போது ஒதுக்கி நீக்கவா?',
                ),
              ids,
            ].join('\n'),
          ) ||
          !mounted) {
        return;
      }
    }
    if (reset &&
        (!await confirm(
              context,
              t,
              t('Reset cutting operation?', 'பதிவுகளை மீட்டமைக்கவா?'),
              t(
                'Clear completion records and remove saved outputs. Input stock stays reserved. Physical cuts cannot be reversed.',
                'பதிவுகளும் உருவான மீதிகளும் நீக்கப்படும். மூலக் கம்பிகள் ஒதுக்கப்பட்டிருக்கும். வெட்டியதை மீட்க முடியாது.',
              ),
            ) ||
            !mounted)) {
      return;
    }
    setState(() => busy = true);
    try {
      if (job.demo) {
        job.done = target;
      } else {
        final next = Ledger.read(jsonDecode(jsonEncode(ledger.json)));
        if (start) {
          next.start(job, confirmed: true);
        } else {
          next.progress(target);
        }
        await widget.onSave(next);
        ledger = next;
        job = next.current!;
      }
      started = true;
      if (mounted) jump(math.min(target, plan.pieces.length - 1));
    } catch (e) {
      if (mounted) message(problem(t, e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<String> get summary {
    final p = plan;
    final processed = p.rods.where(job.processed).length;
    final finished = p.pieces.take(job.done).where((v) => v.cut).length;
    return [
      '${t("Total rods", "மொத்தக் கம்பிகள்")} · ${p.rods.length}   ${t("New", "புதியவை")} · ${p.rods.length - p.used.length}',
      '${t("Processed / remaining", "முடிந்தவை / மீதம்")} · $processed / ${p.rods.length - processed}',
      '${t("Pieces", "துண்டுகள்")} · ${job.done} / ${p.pieces.length}     ${t("Cuts", "வெட்டுகள்")} · $finished / ${p.cuts}',
      '${t("Purchased", "வாங்குவது")} · ${ft(p.purchased)}',
      '${t("Required", "தேவை")} · ${ft(p.requiredLength)} · ${p.requiredKg.toStringAsFixed(2)} kg',
      '${t("Remaining", "மீதம்")} · ${ft(p.stock - p.requiredLength - p.loss)}',
      '${t("Reusable", "மறுபயன்")} · ${ft(p.reusable)} · ${p.reuseKg.toStringAsFixed(2)} kg',
      '${t("Waste incl. cut loss", "இழப்பு உட்பட கழிவு")} · ${ft(p.waste)} · ${p.weight((r) => r.stock - r.requiredLength - (p.canReuse(r) ? r.available : BigInt.zero)).toStringAsFixed(2)} kg',
      '${t("Utilization", "பயன்பாடு")} · ${pct(p.utilization)}',
      if (p.rate > 0) ...[
        '${t("Estimated cost", "மதிப்பீடு")} · ${p.cost.toStringAsFixed(2)} @ ${p.rate}/kg',
        '${t("Savings vs new stock", "புதியதை விட சேமிப்பு")} · ${job.savings?.toStringAsFixed(2) ?? "—"}',
      ] else
        t(
          'Enter a price per kg for cost and savings.',
          'செலவு, சேமிப்புக்கு கிலோ விலை தேவை.',
        ),
      '${t("Progress", "முன்னேற்றம்")} · ${pct(job.done * 100 / p.pieces.length)}',
    ];
  }

  String get assumptions => t(
    'Best-fit estimate • loss after each actual cut • measure from LEFT • no loss on exact end pieces.',
    'பொருத்த மதிப்பீடு • ஒவ்வொரு வெட்டுக்குப் பின் இழப்பு • இடமிருந்து அளக்கவும் • கடைசி முழுத் துண்டில் இழப்பில்லை.',
  );
  String sourceLine(Rod r) =>
      '${r.id} · ${describe(r.key)} · ${ft(r.stock)} · ${r.source?.id ?? t("New", "புதியது")}';
  String tail(Rod r) =>
      '${ft(r.available)} · ${r.available == BigInt.zero
          ? t("No remainder", "மீதமில்லை")
          : plan.canReuse(r)
          ? t("Reusable", "மறுபயன்")
          : t("Waste", "கழிவு")}';
  String step(Rod r, int i) {
    final p = r.pieces[i];
    return '${r.offset + i + 1}. ${p.order.room} · ${p.order.mark} · ${ft(p.order.length)} · ${p.cut ? t("Cut at", "வெட்டு") : t("End", "முடிவு")} ${ft(p.end)} · ${t("Left", "மீதி")} ${ft(r.stock - p.after)}';
  }

  Future<void> export(String action) async {
    jump(cursor);
    setState(() => busy = true);
    try {
      final result = await channel.invokeMethod<bool>(action, {
        'title': job.settings['project'],
        'summary': [
          disclaimer,
          ...summary,
          assumptions,
          '${t("Loss", "இழப்பு")} ${ft(plan.kerf)} · ${t("Reuse minimum", "மறுபயன் குறைந்தபட்சம்")} ${ft(plan.threshold)}',
          t(
            'Blue required · Green complete · Yellow reusable · Red cut · Grey waste',
            'நீலம் தேவை · பச்சை முடிந்தது · மஞ்சள் மறுபயன் · சிவப்பு வெட்டு · சாம்பல் கழிவு',
          ),
        ],
        'rods': [
          for (final r in plan.rods)
            {
              'title': sourceLine(r),
              'tail': tail(r),
              'reuse': plan.canReuse(r),
              'pieces': [
                for (final (i, p) in r.pieces.indexed)
                  {
                    'start': ratio(p.start, r.stock),
                    'end': ratio(p.end, r.stock),
                    'after': ratio(p.after, r.stock),
                    'cut': p.cut,
                    'done': r.offset + i < job.done,
                    'text': step(r, i),
                  },
              ],
            },
        ],
      });
      if (mounted && result == true && action == 'download') {
        message(t('PDF saved', 'PDF சேமிக்கப்பட்டது'));
      }
    } catch (_) {
      if (mounted) {
        message(
          t(
            'Export unavailable. Check Android storage or print services.',
            'ஏற்றுமதி இயலவில்லை. சேமிப்பிடத்தைச் சரிபார்க்கவும்.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget rodView(Rod r, {bool live = false}) {
    final active = live ? index : -1;
    final completed = (job.done - r.offset).clamp(0, r.pieces.length);
    final desc =
        '${sourceLine(r)} · ${r.pieces.length} ${t("pieces", "துண்டுகள்")} · ${tail(r)}';
    return Semantics(
      label: desc,
      child: SizedBox(
        height: live ? 98 : 42,
        child: AnimatedBuilder(
          animation: live ? motion : const AlwaysStoppedAnimation<double>(0),
          builder: (_, child) {
            final time = live && preview ? motion.value : 0.0;
            final selected = live ? r.pieces[index] : null;
            final destination = selected == null
                ? 0.0
                : ratio(selected.end, r.stock);
            final start = selected == null
                ? 0.0
                : ratio(selected.start, r.stock);
            final pos = live && preview
                ? start + (destination - start) * (time * 1.5).clamp(0.0, 1.0)
                : destination;
            return Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: RodPainter(
                    r,
                    completed,
                    active,
                    plan.canReuse(r),
                    time,
                    preview && live,
                  ),
                ),
                if (live && selected!.cut)
                  LayoutBuilder(
                    builder: (_, box) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: box.maxWidth * pos - 12,
                          top: 0,
                          child: const Icon(
                            Icons.content_cut,
                            color: red,
                            size: 24,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget controls() => panel([
    Text(sourceLine(rod), style: titleStyle),
    Text('${piece.order.room} · ${piece.order.mark}'),
    Text(
      '${t("Step", "படி")} ${cursor + 1} / ${plan.pieces.length}   ·   ${t("Piece", "துண்டு")} ${index + 1} / ${rod.pieces.length}',
    ),
    Text(
      '${t("Measure", "அளவு")} ${ft(piece.order.length)}   ·   ${piece.cut ? t("Cut at", "வெட்டு") : t("Stock end", "கம்பி முடிவு")} ${ft(piece.end)}',
      style: const TextStyle(
        color: accent,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    ),
    Text(
      t('From the left end · start at ', 'இடது முனையிலிருந்து தொடக்கம் ') +
          ft(piece.start),
    ),
    rodView(rod, live: true),
    Text(
      '${t("After this step", "இப்படிக்குப் பின்")} · ${ft(rod.stock - piece.after)}    ${t("Loss", "இழப்பு")} · ${ft(piece.loss)}',
    ),
    if (!piece.cut)
      Text(
        t(
          'Use the end piece without another cut.',
          'கடைசித் துண்டை வெட்டாமல் பயன்படுத்தவும்.',
        ),
      ),
    if (preview)
      Text(
        t(
          'Animation only · records unchanged',
          'காட்சி மட்டும் · பதிவு மாறாது',
        ),
      ),
    Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        OutlinedButton(
          onPressed: cursor == 0 ? null : () => jump(cursor - 1),
          child: Text(t('Previous Step', 'முந்தைய படி')),
        ),
        OutlinedButton(
          onPressed: cursor + 1 == plan.pieces.length
              ? null
              : () => jump(cursor + 1),
          child: Text(t('Next Step', 'அடுத்த படி')),
        ),
        TextButton.icon(
          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
          onPressed: play,
          label: Text(
            playing ? t('Pause', 'இடைநிறுத்து') : t('Play', 'இயக்கு'),
          ),
        ),
        TextButton(
          onPressed: () => play(replay: true),
          child: Text(t('Replay', 'மீண்டும் இயக்கு')),
        ),
        TextButton(
          onPressed: () => showBend(context, piece, t),
          child: Text(t('Bend diagram', 'வளைவு படம்')),
        ),
      ],
    ),
    if (!started)
      FilledButton(
        onPressed: () => change(0, start: true),
        child: Text(t('Start Cutting Plan', 'வெட்டத் தொடங்கு')),
      )
    else ...[
      if (cursor != job.done && !job.complete)
        OutlinedButton(
          onPressed: () => jump(job.done),
          child: Text(
            t('Return to first unfinished piece', 'அடுத்த பணிக்குத் திரும்பு'),
          ),
        ),
      FilledButton(
        onPressed: cursor != job.done ? null : () => change(job.done + 1),
        child: Text(t('Mark as Completed', 'முடிந்தது')),
      ),
      if (job.complete)
        Text(
          t('All pieces complete', 'அனைத்தும் முடிந்தன'),
          style: const TextStyle(color: accent),
        ),
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton(
            onPressed: cursor == job.done
                ? () async {
                    if (await confirm(
                          context,
                          t,
                          t('Complete Rod', 'கம்பியை முடி'),
                          t(
                            'Confirm all remaining pieces on this rod are complete.',
                            'மீதமுள்ள அனைத்துத் துண்டுகளும் முடிந்ததை உறுதிசெய்க.',
                          ),
                        ) &&
                        mounted) {
                      change(rod.offset + rod.pieces.length);
                    }
                  }
                : null,
            child: Text(t('Complete Rod', 'கம்பியை முடி')),
          ),
          TextButton(
            onPressed: job.done > 0 ? () => change(job.done - 1) : null,
            child: Text(t('Undo Completion', 'கடைசிப் பதிவை நீக்கு')),
          ),
          TextButton(
            onPressed: job.done > 0 ? () => change(0, reset: true) : null,
            child: Text(t('Reset Cutting Operation', 'மீட்டமை')),
          ),
        ],
      ),
      if (!job.demo)
        Text(
          t(
            'Progress saves automatically. Reusable ends enter stock when their rod is complete. Undo removes the last completion record.',
            'முன்னேற்றம் தானாகச் சேமிக்கப்படும். கம்பி முடிந்ததும் மீதி இருப்பில் சேரும்.',
          ),
        ),
    ],
  ]);

  final scroll = ScrollController();
  @override
  Widget build(BuildContext context) {
    final p = plan;
    final legend = <Color, String>{
      blue: t('Required', 'தேவை'),
      yellow: t('Reusable', 'மறுபயன்'),
      red: t('Cut', 'வெட்டு'),
      green: t('Done', 'முடிந்தது'),
      grey: t('Unallocated', 'ஒதுக்காதது'),
      scrap: t('Waste / loss', 'கழிவு'),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Cutting plan', 'வெட்டுத் திட்டம்')),
        actions: [
          TextButton(
            onPressed: () => setState(() => tamil = !tamil),
            child: Text(t('தமிழ்', 'English')),
          ),
        ],
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                itemCount: p.rods.length + 1,
                itemBuilder: (_, i) {
                  if (i == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [
                        Text(job.settings['project']!, style: titleStyle),
                        Text(disclaimer, style: const TextStyle(color: yellow)),
                        LinearProgressIndicator(
                          value: job.done / p.pieces.length,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        Text('${summary[0]}  ·  ${summary.last}'),
                        if (p.used.isNotEmpty)
                          Text(
                            '${t("Matching offcuts", "பொருத்தமான மீதிகள்")} · ${p.used.map((s) => s.id).join(", ")}',
                          ),
                        controls(),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            for (final item in legend.entries)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.square_rounded,
                                    color: item.key,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(item.value),
                                ],
                              ),
                          ],
                        ),
                        panel([
                          Text(t('Dashboard', 'சுருக்கம்'), style: titleStyle),
                          for (final s in summary) Text(s),
                          Text(assumptions),
                          Text(
                            '${t("Loss per cut", "வெட்டு இழப்பு")} ${ft(p.kerf)} · ${t("Reuse minimum", "குறைந்தபட்சம்")} ${ft(p.threshold)}',
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final (action, en, ta) in [
                                ('download', 'Download PDF', 'PDF பதிவிறக்கு'),
                                ('print', 'Print Cutting Plan', 'அச்சிடு'),
                                ('share', 'Share Cutting Plan', 'பகிர்'),
                              ])
                                OutlinedButton(
                                  onPressed: () => export(action),
                                  child: Text(t(en, ta)),
                                ),
                            ],
                          ),
                        ]),
                        Text(
                          t('Rod sequence', 'கம்பி வரிசை'),
                          style: titleStyle,
                        ),
                      ],
                    );
                  }
                  final r = p.rods[i - 1];
                  return Card(
                    color: paper,
                    margin: const EdgeInsets.only(top: 12),
                    child: ExpansionTile(
                      title: Text(sourceLine(r)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          rodView(r),
                          Text(
                            '${r.pieces.length} ${t("pieces", "துண்டுகள்")} · ${tail(r)}',
                          ),
                          Text(
                            r.rooms,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (p.canReuse(r))
                            Text(
                              job.remainder(r).id,
                              style: const TextStyle(color: yellow),
                            ),
                        ],
                      ),
                      children: [
                        for (int j = 0; j < r.pieces.length; j++)
                          ListTile(
                            title: Text(step(r, j)),
                            leading: Icon(
                              r.offset + j < job.done
                                  ? Icons.check_circle
                                  : r.pieces[j].cut
                                  ? Icons.content_cut
                                  : Icons.straighten,
                              color: r.offset + j < job.done ? green : blue,
                            ),
                            onTap: () {
                              jump(r.offset + j);
                              scroll.jumpTo(0);
                            },
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RodPainter extends CustomPainter {
  final Rod rod;
  final int completed, active;
  final bool reuse, preview;
  final double time;
  RodPainter(
    this.rod,
    this.completed,
    this.active,
    this.reuse,
    this.time,
    this.preview,
  );
  @override
  void paint(Canvas canvas, Size size) {
    double x(BigInt n) => ratio(n, rod.stock) * size.width;
    final top = active < 0 ? 10.0 : 42.0;
    final height = active < 0 ? 20.0 : 30.0;
    final paint = Paint();
    void label(
      String value,
      double start,
      double end,
      double mid,
      Color color,
    ) {
      if (end - start < 24) return;
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: color,
            fontFamily: 'Roboto',
            fontSize: active < 0 ? 10 : 12,
          ),
        ),
      )..layout();
      if (painter.width + 5 <= end - start) {
        painter.paint(
          canvas,
          Offset((start + end - painter.width) / 2, mid - painter.height / 2),
        );
      }
      painter.dispose();
    }

    void bar(double start, double end, Color color, [double lift = 0]) {
      canvas.drawRect(
        Rect.fromLTRB(start, top - lift, end, top + height - lift),
        paint..color = color,
      );
    }

    bar(0, size.width, grey);
    for (final (i, p) in rod.pieces.indexed) {
      final split = preview
          ? (i < active
                ? 1.0
                : i == active
                ? ((time - .7) / .3).clamp(0.0, 1.0)
                : 0.0)
          : 0.0;
      final from = x(p.start), to = x(p.end);
      bar(from, to, i < completed ? green : blue, split * 11);
      label(
        ft(p.order.length),
        from,
        to,
        top + height / 2 - split * 11,
        const Color(0xff082233),
      );
      if (p.loss > BigInt.zero) bar(to, x(p.after), scrap);
      if (p.cut) {
        if (active >= 0) {
          label(
            decimalFeet(p.end),
            to - (to - from) / 2,
            to + math.min((to - from) / 2, size.width - to),
            top + height + 14,
            Colors.white,
          );
        }
        paint
          ..strokeWidth = (active == i ? 3 : 1)
          ..color = red;
        canvas.drawLine(
          Offset(to, top - 4),
          Offset(to, top + height + 4),
          paint,
        );
      }
    }
    if (rod.available > BigInt.zero) {
      bar(x(rod.stock - rod.available), size.width, reuse ? yellow : scrap);
      label(
        ft(rod.available),
        x(rod.stock - rod.available),
        size.width,
        top + height / 2,
        reuse ? Colors.black : Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(RodPainter old) => true;
}
