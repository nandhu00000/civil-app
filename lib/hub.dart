import 'package:flutter/material.dart';
import 'forms.dart';
import 'estimates.dart';
import 'room_plan.dart';
import 'cutting_screen.dart';

part 'results.dart';

const ink = Color(0xff0c2027), lime = Color(0xffd7fa7d);

class CivilHub extends StatelessWidget {
  const CivilHub({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Civil Hub',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      scaffoldBackgroundColor: ink,
      appBarTheme: const AppBarTheme(backgroundColor: ink),
      colorScheme: ColorScheme.fromSeed(
        seedColor: lime,
        brightness: Brightness.dark,
      ).copyWith(primary: lime, onPrimary: ink),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: ink,
      ),
    ),
    home: const Home(),
  );
}

Widget page(List<Widget> children) => SingleChildScrollView(
  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
  padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
  child: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 580),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: children,
      ),
    ),
  ),
);

const accent = TextStyle(
  color: lime,
  fontWeight: FontWeight.bold,
  letterSpacing: 1.5,
  fontSize: 12,
);

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final drafts = [Draft(steel), Draft(brick)];
  final rooms = RoomPlans();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: page([
        const Row(
          spacing: 10,
          children: [
            Icon(Icons.foundation, size: 36, color: lime),
            Expanded(
              child: Text(
                'Civil Hub',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
            ),
            Text('FEET • FT', style: accent),
          ],
        ),
        const SizedBox(height: 12),
        const Text('SITE TOOLKIT', style: accent),
        const Text(
          'Calculators',
          style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800),
        ),
        for (final (i, draft) in drafts.indexed)
          Material(
            color: i == 0 ? const Color(0xffacd9ff) : const Color(0xffffba88),
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => Editor(draft, rooms: rooms)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: DefaultTextStyle(
                  style: const TextStyle(color: ink, fontSize: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              i == 0 ? '01   /   STEEL' : '02   /   BRICK',
                              style: accent.copyWith(color: ink),
                            ),
                          ),
                          Icon(
                            i == 0
                                ? Icons.view_column_rounded
                                : Icons.view_quilt_rounded,
                            color: ink,
                            size: 44,
                          ),
                        ],
                      ),
                      Text(
                        draft.tool.title,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(draft.tool.description),
                      const SizedBox(height: 4),
                      const Text(
                        'Calculate    →',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: () => openCutting(context),
          icon: const Icon(Icons.content_cut),
          label: const Text('Cutting plans · வெட்டுத் திட்டம்'),
        ),
        const Text(
          'Calculator drafts stay in memory. Cutting progress and offcuts are saved on this device.',
        ),
      ]),
    ),
  );
}

class Editor extends StatefulWidget {
  final Draft draft;
  final RoomPlans? rooms;
  const Editor(this.draft, {super.key, this.rooms});
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  Draft get draft => widget.draft;
  late final rooms = widget.rooms ?? RoomPlans();
  Values? errors;
  bool confirmed = false;
  final fieldKeys = <String, GlobalKey>{};
  final confirmationKey = GlobalKey();

  void submit() {
    FocusScope.of(context).unfocus();
    final outcome = calculate(draft);
    final issues = outcome.errors;
    if (!confirmed) issues['confirmation'] = 'Confirm the assumptions above';
    setState(() => errors = issues.isEmpty ? null : issues);
    if (issues.isNotEmpty) {
      final first = fieldKeys[issues.keys.first] ?? confirmationKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = first.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(
            target,
            alignment: .2,
            duration: const Duration(milliseconds: 250),
          );
        }
      });
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => Results(outcome.result!)),
    );
  }

  void change(VoidCallback action) => setState(() {
    action();
    confirmed = false;
    fieldKeys.clear();
    errors = null;
  });
  Future<void> reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear this form?'),
        content: Text(
          draft.tool == steel
              ? 'Only the cutting schedule will be cleared. Room plans and brick entries will be kept.'
              : 'Your other calculator will keep its entries.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) change(draft.reset);
  }

  Widget panel(Values data, List<Field> schema, [int? index]) {
    final tool = draft.tool;
    return Container(
      key: ObjectKey(data),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xff18333c),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        spacing: 18,
        children: [
          if (index != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${tool.row} ${index + 1}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (draft.rows.length > tool.minimum)
                  TextButton(
                    onPressed: () => change(() => draft.rows.removeAt(index)),
                    child: const Text('Remove'),
                  ),
              ],
            ),
          for (final (key, label, unit) in schema)
            TextFormField(
              key: fieldKeys.putIfAbsent(
                index == null ? key : '$index.$key',
                () => GlobalKey(),
              ),
              initialValue: data[key],
              autocorrect: false,
              decoration: InputDecoration(
                labelText: unit == 'ft' ? '$label (ft)' : label,
                suffixText: unit == 'text' || unit == 'ft' ? null : unit,
                errorMaxLines: 3,
                errorText: errors?[index == null ? key : '$index.$key'],
              ),
              keyboardType: unit == 'text'
                  ? TextInputType.text
                  : TextInputType.numberWithOptions(decimal: unit != 'pcs'),
              onChanged: (value) {
                data[key] = value;
                if (confirmed || errors != null) {
                  setState(() {
                    confirmed = false;
                    errors = null;
                  });
                }
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    draft.ensureFeet();
    final tool = draft.tool;
    return Scaffold(
      appBar: AppBar(
        title: Text(tool.title),
        actions: [
          TextButton(
            onPressed: reset,
            child: Text(tool == steel ? 'Reset bars' : 'Reset'),
          ),
        ],
      ),
      body: SafeArea(
        child: page([
          if (tool == steel)
            Material(
              color: const Color(0xff133e63),
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.circular(18),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                leading: const Icon(
                  Icons.architecture,
                  color: Color(0xffacd9ff),
                  size: 32,
                ),
                title: const Text(
                  'Room plan',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
                ),
                subtitle: const Text(
                  'Preview rooms in feet (ft). Bar calculation pending.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  FocusScope.of(context).unfocus();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => RoomPlanScreen(rooms)),
                  );
                },
              ),
            ),
          if (tool == steel)
            OutlinedButton.icon(
              onPressed: () => openCutting(context),
              icon: const Icon(Icons.content_cut),
              label: const Text('Cutting plans · வெட்டுத் திட்டம்'),
            ),
          Text(
            tool == steel ? 'CUTTING SCHEDULE' : 'WALL DIMENSIONS',
            style: accent,
          ),
          Text(tool.hint),
          const Text(
            'Use decimal feet for every length. Enter 0 for no allowance.',
          ),
          panel(draft.fields, tool.fields),
          for (final (i, row) in draft.rows.indexed)
            panel(row, tool.rowFields, i),
          OutlinedButton(
            onPressed: () => change(() => draft.rows.add({})),
            child: Text('+  Add ${tool.row.toLowerCase()}'),
          ),
          CheckboxListTile(
            key: confirmationKey,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              tool == steel
                  ? 'Counts include all repetitions and the extra allowance is counted only once.'
                  : 'This is one layer. All openings are inside the wall and do not overlap.',
            ),
            value: confirmed,
            onChanged: (value) => setState(() {
              confirmed = value ?? false;
              errors?.remove('confirmation');
              if (errors?.isEmpty == true) errors = null;
            }),
          ),
          FilledButton.icon(
            onPressed: submit,
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('Calculate'),
          ),
          if (errors != null)
            Semantics(
              liveRegion: true,
              child: Text(
                errors!.length == 1 && errors!.containsKey('confirmation')
                    ? errors!['confirmation']!
                    : 'Review the highlighted fields and confirm the assumptions.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ]),
      ),
    );
  }
}
