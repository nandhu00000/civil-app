import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'cutting.dart';
import 'estimates.dart';
import 'units.dart';

part 'operation.dart';
part 'bend.dart';

const channel = MethodChannel('civilhub/cutting');
typedef Translate = String Function(String, String);
const paper = Color(0xff18333c);
const accent = Color(0xffd7fa7d);
const titleStyle = TextStyle(fontSize: 19, fontWeight: FontWeight.w700);

void openCutting(BuildContext context, [SteelEstimate? estimate]) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => CuttingStudio(estimate: estimate)),
  );
}

Widget panel(List<Widget> children) => Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: paper,
    borderRadius: BorderRadius.circular(18),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: children,
  ),
);

Widget columnPage(List<Widget> items) => SingleChildScrollView(
  padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
  child: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 840),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: items,
      ),
    ),
  ),
);

Future<bool> confirm(
  BuildContext context,
  Translate t,
  String title,
  String body,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('Cancel', 'ரத்து')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('Confirm', 'உறுதி')),
          ),
        ],
      ),
    ) ??
    false;

Widget input(
  Fields data,
  String key,
  String label, {
  bool numeric = false,
  void Function(String)? onChanged,
}) => TextFormField(
  key: ValueKey((data, key)),
  initialValue: data[key],
  maxLength: 80,
  decoration: InputDecoration(
    labelText: label,
    counterText: '',
    floatingLabelBehavior: FloatingLabelBehavior.always,
  ),
  keyboardType: numeric
      ? const TextInputType.numberWithOptions(decimal: true)
      : TextInputType.text,
  onChanged: (v) {
    data[key] = v;
    onChanged?.call(v);
  },
);

String problem(Translate t, Object e) {
  final code = e is FormatException ? e.message : '';
  return switch (code) {
    'text' => t(
      'Enter project, mark, room, grade and specification.',
      'திட்டம், குறி, அறை, தரம், வகை தேவை.',
    ),
    'length' => t(
      'Use positive decimal feet, up to 12 decimal places. Only loss and reuse minimum may be zero.',
      'நீளத்தை அடியில் சரியாக உள்ளிடவும். இழப்பும் குறைந்தபட்ச மீதியும் மட்டும் பூஜ்யமாக இருக்கலாம்.',
    ),
    'fit' => t(
      'A piece cannot fit with this cut loss. Check stock lengths.',
      'வெட்டு இழப்புடன் துண்டு பொருந்தவில்லை. கம்பி நீளத்தைச் சரிபார்க்கவும்.',
    ),
    'count' => t(
      'Use whole quantities, 1–5,000 pieces in total.',
      'மொத்தம் 1–5,000 முழுத் துண்டுகள் தேவை.',
    ),
    'price' => t(
      'Check the non-negative cost per kg.',
      'ஒரு கிலோ விலையைச் சரிபார்க்கவும்.',
    ),
    'duplicate' => t('Duplicate material ID.', 'ஏற்கெனவே உள்ள அடையாளம்.'),
    _ => t(
      'Could not save. Check device storage and try again.',
      'சேமிக்க இயலவில்லை. மீண்டும் முயலவும்.',
    ),
  };
}

class CuttingStudio extends StatefulWidget {
  const CuttingStudio({super.key, this.estimate, this.room});
  final String? room;
  final SteelEstimate? estimate;
  @override
  State<CuttingStudio> createState() => _StudioState();
}

class _StudioState extends State<CuttingStudio> {
  Ledger? ledger;
  bool failed = false, tamil = false, busy = false;
  bool useStock = true;
  final settings = defaults();
  final rows = <Fields>[];
  String t(String en, String ta) => tamil ? ta : en;
  @override
  void initState() {
    super.initState();
    final s = widget.estimate;
    if (s != null) {
      settings['project'] = s.reference;
      for (final l in s.lines) {
        rows.add({
          'room': '',
          'mark': l.mark,
          'grade': l.group.grade,
          'spec': '',
          'diameter': l.group.diameterFt
              .toStringAsFixed(12)
              .replaceFirst(RegExp(r'\.?0+$'), ''),
          'length': l.cutFt,
          'count': '${l.pieces}',
        });
      }
    } else {
      rows.add(blankOrder()..['room'] = widget.room ?? '');
    }
    load();
  }

  Future<void> load() async {
    try {
      final raw = await channel.invokeMethod<String>('load');
      final result = raw == null ? Ledger([]) : Ledger.read(jsonDecode(raw));
      if (mounted) {
        setState(() {
          ledger = result;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> persist(Ledger next) async {
    await channel.invokeMethod<void>('save', jsonEncode(next.json));
    if (mounted) setState(() => ledger = next);
  }

  void message(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
  Future<void> view({bool demo = false, bool resume = false}) async {
    try {
      final data = ledger!;
      final job = resume
          ? data.current!
          : Job(
              DateTime.now().microsecondsSinceEpoch.toString(),
              demo
                  ? (defaults()..['project'] = '16 × 10 ft · DEMO')
                  : Fields.from(settings),
              demo ? example() : rows.map(Fields.from).toList(),
              demo || !useStock ? [] : [...data.stock],
              demo: demo,
            );
      job.plan; // Validate before changing routes.
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              Operation(job: job, ledger: data, onSave: persist, tamil: tamil),
        ),
      );
    } on FormatException catch (e) {
      if (mounted) message(problem(t, e));
    }
  }

  Future<void> addStock() async {
    final data = <String, String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('Register offcut', 'மீதிக் கம்பி சேர்க்க')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              input(data, 'id', t('Unique ID', 'தனி எண்')),
              input(data, 'project', t('Source project', 'மூலத் திட்டம்')),
              input(data, 'room', t('Source room', 'மூல அறை')),
              ...materialInputs(data),
              input(
                data,
                'length',
                t('Available length (ft)', 'மீதி நீளம் (ft)'),
                numeric: true,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('Cancel', 'ரத்து')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('Save', 'சேமி')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      requiredText(data, 'room');
      final s = Offcut.read(data);
      if (RegExp(r'^\d+-R\d+$').hasMatch(s.id) ||
          ledger!.consumed.contains(s.id) ||
          ledger!.stock.any((v) => v.id == s.id) ||
          (ledger!.current?.plan.used.any((v) => v.id == s.id) ?? false)) {
        throw const FormatException('duplicate');
      }
      await persist(ledger!.withStock([...ledger!.stock, s]));
    } catch (e) {
      if (mounted) message(problem(t, e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Widget> materialInputs(Fields row) => [
    input(row, 'diameter', t('Diameter (ft)', 'விட்டம் (ft)'), numeric: true),
    input(row, 'grade', t('Steel grade', 'எஃகு தரம்')),
    input(row, 'spec', t('Material specification', 'பொருள் விவரம்')),
  ];

  @override
  Widget build(BuildContext context) {
    final data = ledger;
    final active = data?.current;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Cutting plans', 'வெட்டுத் திட்டம்')),
        actions: [
          TextButton(
            onPressed: () => setState(() => tamil = !tamil),
            child: Text(t('தமிழ்', 'English')),
          ),
        ],
      ),
      body: SafeArea(
        child: data == null
            ? (failed
                  ? Center(
                      child: TextButton(
                        onPressed: load,
                        child: Text(
                          t(
                            'Cannot read saved plan · Retry',
                            'திட்டத்தைப் படிக்க இயலவில்லை · மீண்டும் முயலவும்',
                          ),
                        ),
                      ),
                    )
                  : const Center(child: CircularProgressIndicator()))
            : AbsorbPointer(
                absorbing: busy,
                child: columnPage([
                  if (active != null)
                    panel([
                      Text(active.settings['project']!, style: titleStyle),
                      Text(
                        '${active.done} / ${active.plan.pieces.length} ${t("pieces completed", "துண்டுகள் முடிந்தன")}',
                      ),
                      FilledButton(
                        onPressed: () => view(resume: true),
                        child: Text(t('Open saved plan', 'சேமித்த திட்டம்')),
                      ),
                      if (active.done == 0)
                        TextButton(
                          onPressed: () async {
                            if (!await confirm(
                                  context,
                                  t,
                                  t(
                                    'Release unused stock?',
                                    'பயன்படுத்தாத மீதியை விடுவிக்கவா?',
                                  ),
                                  t(
                                    'Only confirm if no physical cuts were made. This discards the plan and returns its reserved offcuts.',
                                    'வெட்டாதபோது மட்டும் உறுதி செய்க. திட்டம் நீங்கி மீதி திரும்பும்.',
                                  ),
                                ) ||
                                !mounted) {
                              return;
                            }
                            setState(() => busy = true);
                            try {
                              await persist(data.releaseUnused());
                            } catch (e) {
                              if (mounted) message(problem(t, e));
                            } finally {
                              if (mounted) setState(() => busy = false);
                            }
                          },
                          child: Text(
                            t('Discard uncut plan', 'வெட்டாத திட்டம் நீக்கு'),
                          ),
                        ),
                    ]),
                  OutlinedButton.icon(
                    onPressed: () => view(demo: true),
                    icon: const Icon(Icons.play_circle_outline),
                    label: Text(
                      t(
                        'Try the 16 × 10 ft example',
                        '16 × 10 ft எடுத்துக்காட்டு',
                      ),
                    ),
                  ),
                  Text(
                    t(
                      'Use approved final cut lengths and counts. Extra weight allowance does not add pieces. Plans are estimates, not reinforcement designs.',
                      'அங்கீகரித்த வெட்டு நீளம், எண்ணிக்கையை மட்டும் பயன்படுத்தவும். கூடுதல் எடை துண்டுகளாக மாறாது. இது வடிவமைப்பு அல்ல.',
                    ),
                  ),
                  panel([
                    Text(
                      t('Stock settings', 'முழுக் கம்பி விவரம்'),
                      style: titleStyle,
                    ),
                    input(
                      settings,
                      'project',
                      t('Project / revision', 'திட்டம் / பதிப்பு'),
                    ),
                    input(
                      settings,
                      'stock',
                      t(
                        'Stock lengths (ft), e.g. 40, 30',
                        'கம்பி நீளங்கள் (ft), எ.கா. 40, 30',
                      ),
                    ),
                    input(
                      settings,
                      'loss',
                      t('Loss per cut (ft)', 'வெட்டு இழப்பு (ft)'),
                      numeric: true,
                    ),
                    input(
                      settings,
                      'min',
                      t(
                        'Minimum reusable length (ft)',
                        'மீண்டும் பயன்படுத்தும் குறைந்தபட்சம் (ft)',
                      ),
                      numeric: true,
                    ),
                    input(
                      settings,
                      'price',
                      t(
                        'Price per kg · 0 to omit',
                        'கிலோ விலை · வேண்டாவிட்டால் 0',
                      ),
                      numeric: true,
                    ),
                    Text(
                      t(
                        'Stock lengths apply to every material. Only matching grade, diameter and specification can share a rod.',
                        'அனைத்து வகைக்கும் இந்த நீளங்கள். தரம், விட்டம், வகை பொருந்தினால் மட்டுமே ஒரே கம்பி பயன்படுத்தப்படும்.',
                      ),
                    ),
                  ]),
                  panel([
                    Text(
                      '${t("Reusable stock", "மீதிக் கம்பிகள்")} · ${data.stock.length}',
                      style: titleStyle,
                    ),
                    for (final s in data.stock)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${s.id} · 1 × ${ft(s.length)}'),
                        subtitle: Text(
                          '${describe(s.key)}\n${s.project} · ${s.room}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          tooltip: t('Remove', 'நீக்கு'),
                          onPressed: () async {
                            if (await confirm(
                                  context,
                                  t,
                                  t('Remove offcut?', 'மீதியை நீக்கவா?'),
                                  s.id,
                                ) &&
                                mounted) {
                              setState(() => busy = true);
                              try {
                                await persist(
                                  data.withStock([...data.stock]..remove(s)),
                                );
                              } catch (e) {
                                if (mounted) message(problem(t, e));
                              } finally {
                                if (mounted) setState(() => busy = false);
                              }
                            }
                          },
                        ),
                      ),
                    OutlinedButton(
                      onPressed: addStock,
                      child: Text(t('Register offcut', 'மீதிக் கம்பி சேர்க்க')),
                    ),
                    if (data.stock.isNotEmpty)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: useStock,
                        onChanged: (v) => setState(() => useStock = v),
                        title: Text(
                          t(
                            'Suggest matching offcuts',
                            'பொருந்தும் மீதிகளைப் பரிந்துரை',
                          ),
                        ),
                      ),
                  ]),
                  for (final (i, row) in rows.indexed)
                    panel([
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${t("Requirement", "தேவை")} ${i + 1}',
                              style: titleStyle,
                            ),
                          ),
                          if (rows.length > 1)
                            IconButton(
                              tooltip: t('Remove', 'நீக்கு'),
                              onPressed: () => setState(() => rows.removeAt(i)),
                              icon: const Icon(Icons.delete_outline),
                            ),
                        ],
                      ),
                      input(row, 'room', t('Room name', 'அறை பெயர்')),
                      input(row, 'mark', t('Bar mark', 'கம்பி குறி')),
                      ...materialInputs(row),
                      input(
                        row,
                        'length',
                        t('Final cut length (ft)', 'வெட்டு நீளம் (ft)'),
                        numeric: true,
                      ),
                      input(
                        row,
                        'count',
                        t('Pieces', 'துண்டுகள்'),
                        numeric: true,
                      ),
                    ]),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => rows.add(blankOrder())),
                    icon: const Icon(Icons.add),
                    label: Text(t('Add requirement', 'தேவை சேர்')),
                  ),
                  FilledButton.icon(
                    onPressed: () => view(),
                    icon: const Icon(Icons.content_cut),
                    label: Text(
                      t('View Cutting Plan', 'வெட்டுத் திட்டம் பார்க்க'),
                    ),
                  ),
                ]),
              ),
      ),
    );
  }
}
