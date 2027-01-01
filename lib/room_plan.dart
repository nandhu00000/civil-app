import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'forms.dart';
import 'units.dart';
import 'cutting_screen.dart';

class Room {
  Room(this.number) : _inFeet = true, length = '', width = '';
  Room.fromMetres(this.number, {required this.length, required this.width});
  final int number;
  String length;
  String width;
  // Previously untagged, in-memory room drafts used metres.
  bool? _inFeet;
  String get title => 'Room $number';

  void ensureFeet() {
    if (_inFeet == true) return;
    String convert(String raw) {
      if (errorFor(raw, 'm') != null) return '';
      return decimalFeet(metricTicks(raw));
    }

    length = convert(length);
    width = convert(width);
    _inFeet = true;
  }

  Size? get dimensions {
    ensureFeet();
    if (errorFor(length, 'ft') != null || errorFor(width, 'ft') != null) {
      return null;
    }
    return Size(double.parse(length), double.parse(width));
  }
}

// A sketch is deliberately independent of the cutting schedule and its totals.
class RoomPlans {
  final rooms = [Room(1)];
  int _nextNumber = 2;
  late Room selected = rooms.first;

  void add() {
    selected = Room(_nextNumber++);
    rooms.add(selected);
  }

  void removeSelected() {
    if (rooms.length == 1) {
      rooms[0] = Room(selected.number);
      selected = rooms.first;
    } else {
      final index = rooms.indexOf(selected);
      rooms.removeAt(index);
      selected = rooms[math.min(index, rooms.length - 1)];
    }
  }
}

class RoomPlanScreen extends StatefulWidget {
  const RoomPlanScreen(this.plans, {super.key});
  final RoomPlans plans;
  @override
  State<RoomPlanScreen> createState() => _RoomPlanScreenState();
}

class _RoomPlanScreenState extends State<RoomPlanScreen> {
  RoomPlans get plans => widget.plans;
  Room get room => plans.selected;

  void switchRoom(VoidCallback action) {
    FocusScope.of(context).unfocus();
    setState(action);
  }

  Future<void> remove() async {
    final action = plans.rooms.length == 1 ? 'Clear' : 'Remove';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action ${room.title}?'),
        content: const Text('Only this room’s dimensions will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) switchRoom(plans.removeSelected);
  }

  Widget measurement(String label, String value, ValueChanged<String> edit) =>
      TextFormField(
        initialValue: value,
        decoration: InputDecoration(labelText: '$label (ft)', errorMaxLines: 4),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: label == 'Length'
            ? TextInputAction.next
            : TextInputAction.done,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: (raw) => errorFor(raw ?? '', 'ft'),
        onChanged: (raw) => setState(() => edit(raw)),
      );

  @override
  Widget build(BuildContext context) {
    final dims = room.dimensions;
    final removeLabel = plans.rooms.length == 1 ? 'Clear room' : 'Remove room';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Room plan'),
        actions: [
          IconButton(
            tooltip: removeLabel,
            onPressed: remove,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: DropdownButton<Room>(
                          value: room,
                          isExpanded: true,
                          items: [
                            for (final r in plans.rooms)
                              DropdownMenuItem(
                                value: r,
                                child: Text(
                                  r.title,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (r) {
                            if (r != null) switchRoom(() => plans.selected = r);
                          },
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => switchRoom(plans.add),
                        icon: const Icon(Icons.add),
                        label: const Text('Add room'),
                      ),
                    ],
                  ),
                  const Text('Use decimal feet, for example 12.5 ft by 10 ft.'),
                  LayoutBuilder(
                    key: ValueKey((room, 'ft')),
                    builder: (context, box) {
                      const spacing = 12.0;
                      final full = box.maxWidth;
                      final size =
                          full < 240 ||
                              MediaQuery.textScalerOf(context).scale(16) > 21
                          ? full
                          : (full - spacing) / 2;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          SizedBox(
                            width: size,
                            child: measurement(
                              'Length',
                              room.length,
                              (raw) => room.length = raw,
                            ),
                          ),
                          SizedBox(
                            width: size,
                            child: measurement(
                              'Width',
                              room.width,
                              (raw) => room.width = raw,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: ColoredBox(
                      color: const Color(0xff0b3459),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                Text(
                                  room.title.toUpperCase(),
                                  style: const TextStyle(
                                    letterSpacing: 1.6,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Text(
                                  'ILLUSTRATIVE PLAN',
                                  style: TextStyle(
                                    letterSpacing: 1.2,
                                    color: Color(0xffa6ddff),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AspectRatio(
                            aspectRatio: 1.25,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CustomPaint(painter: BlueprintPainter(dims)),
                                if (dims == null)
                                  const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(18),
                                      child: Text(
                                        'Enter two positive dimensions to see the plan.',
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  )
                                else ...[
                                  Positioned(
                                    top: 0,
                                    left: 24,
                                    right: 0,
                                    child: SizedBox(
                                      height: 32,
                                      child: dimensionLabel(room.length),
                                    ),
                                  ),
                                  Positioned(
                                    top: 24,
                                    left: 0,
                                    bottom: 0,
                                    child: RotatedBox(
                                      quarterTurns: 3,
                                      child: SizedBox(
                                        height: 32,
                                        child: dimensionLabel(room.width),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Text(
                    'Steel bars pending',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: Color(0xffd7fa7d),
                    ),
                  ),
                  const Text(
                    'Room dimensions alone cannot determine reinforcement. Bar counts and cut lengths require the approved design inputs and calculation formula.',
                  ),
                  const Text(
                    'Each room is shown separately. The grid is a drawing guide only. Do not use this sketch for construction.',
                  ),
                  if (dims != null)
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CuttingStudio(
                            room:
                                '${room.title} · ${room.length} × ${room.width} ft',
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.content_cut),
                      label: const Text('Enter approved cuts for this room'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget dimensionLabel(String raw) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 4),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        '${raw.trim()} ft',
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: Color(0xffd0f7ff),
        ),
      ),
    ),
  );
}

class BlueprintPainter extends CustomPainter {
  const BlueprintPainter(this.dimensions);
  final Size? dimensions;

  static Rect fitRoom(Size canvas, Size room) {
    final bounds = Rect.fromLTWH(
      46,
      46,
      math.max(0, canvas.width - 68),
      math.max(0, canvas.height - 68),
    );
    final scale = math.min(
      bounds.width / room.width,
      bounds.height / room.height,
    );
    return Rect.fromCenter(
      center: bounds.center,
      width: room.width * scale,
      height: room.height * scale,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = const Color(0x2256b9ff);
    for (double x = 0; x < size.width; x += 16) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 16) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (dimensions == null) return;
    final rect = fitRoom(size, dimensions!);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xff99dfff)
      ..strokeWidth = 1;
    // Dimension lines have diagonal end ticks. The grid never encodes spacing.
    for (final x in [rect.left, rect.right]) {
      canvas.drawLine(Offset(x, 28), Offset(x, rect.top - 5), pen);
      canvas.drawLine(Offset(x - 4, 38), Offset(x + 4, 30), pen);
    }
    for (final y in [rect.top, rect.bottom]) {
      canvas.drawLine(Offset(28, y), Offset(rect.left - 5, y), pen);
      canvas.drawLine(Offset(30, y + 4), Offset(38, y - 4), pen);
    }
    canvas.drawLine(Offset(rect.left, 34), Offset(rect.right, 34), pen);
    canvas.drawLine(Offset(34, rect.top), Offset(34, rect.bottom), pen);
    canvas.drawRect(rect, Paint()..color = const Color(0xff114775));
    pen
      ..color = const Color(0xffe3f7ff)
      ..strokeWidth = 2;
    canvas.drawRect(rect, pen);
    if (rect.shortestSide > 16) {
      canvas.drawRect(rect.deflate(5), pen..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(BlueprintPainter oldDelegate) =>
      oldDelegate.dimensions != dimensions;
}
