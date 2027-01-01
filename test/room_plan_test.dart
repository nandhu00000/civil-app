import 'package:civil_hub/forms.dart';
import 'package:civil_hub/hub.dart';
import 'package:civil_hub/room_plan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'existing room measurements are converted once, including partial drafts',
    () {
      final r = Room.fromMetres(1, length: '3.81', width: '3.048');
      expect(r.dimensions, const Size(12.5, 10));
      expect(r.dimensions, const Size(12.5, 10));
      expect(r.length, '12.5');
      expect(r.width, '10');
      final partial = Room.fromMetres(2, length: '3', width: '');
      expect(partial.dimensions, isNull);
      expect(partial.length, '9.842519685039');
      expect(partial.width, isEmpty);
    },
  );
  test('rectangle preserves the entered ratio inside the drawing area', () {
    for (final canvas in [const Size(280, 224), const Size(580, 464)]) {
      for (final room in [
        const Size(6, 3),
        const Size(2, 7),
        const Size(4, 4),
        const Size(12.345, 0.6),
      ]) {
        final rect = BlueprintPainter.fitRoom(canvas, room);
        expect(rect.width / rect.height, closeTo(room.aspectRatio, 1e-9));
        expect(rect.left, greaterThan(34));
        expect(rect.top, greaterThan(34));
        expect(rect.right, lessThan(canvas.width));
        expect(rect.bottom, lessThan(canvas.height));
      }
    }
  });

  testWidgets(
    'live plan rejects invalid edits and never offers steel quantities',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: RoomPlanScreen(RoomPlans())));
      Size? sketch() {
        final paint = tester.widget<CustomPaint>(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is BlueprintPainter,
          ),
        );
        return (paint.painter as BlueprintPainter).dimensions;
      }

      final inputs = find.byType(TextFormField);
      expect(sketch(), isNull);
      await tester.enterText(inputs.first, '5.25');
      await tester.enterText(inputs.last, '3');
      await tester.pumpAndSettle();
      expect(sketch(), const Size(5.25, 3));
      expect(find.text('5.25 ft'), findsOneWidget);
      expect(find.text('3 ft'), findsOneWidget);
      expect(find.text('Steel bars pending'), findsOneWidget);
      expect(find.text('Calculate'), findsNothing);
      expect(find.textContaining('kg'), findsNothing);
      for (final bad in ['0', '-3', 'NaN', '1,2', '1.2345678901234', '']) {
        await tester.enterText(inputs.first, bad);
        await tester.pumpAndSettle();
        expect(sketch(), isNull);
        expect(find.text('5.25 ft'), findsNothing);
      }
      await tester.enterText(inputs.first, '2');
      await tester.pumpAndSettle();
      expect(sketch(), const Size(2, 3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rooms persist separately from each other and the cutting schedule',
    (tester) async {
      await tester.pumpWidget(const CivilHub());
      Future<void> tap(Finder target) async {
        await tester.pumpAndSettle();
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> back() async {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      final inputs = find.byType(TextFormField);
      await tap(find.text(steel.title));
      await tester.enterText(inputs.first, 'Zone A');
      await tap(find.text('Room plan'));
      await tester.enterText(inputs.first, '6');
      await tester.enterText(inputs.last, '3');
      await tap(find.text('Add room'));
      expect(find.text('6 ft'), findsNothing);
      await tester.enterText(inputs.first, '4');
      await tester.enterText(inputs.last, '2');
      await tap(find.byType(DropdownButton<Room>));
      await tap(find.text('Room 1').last);
      expect(find.text('6 ft'), findsOneWidget);
      await tap(find.byTooltip('Remove room'));
      await tap(find.text('Cancel'));
      expect(find.text('6 ft'), findsOneWidget);
      await tap(find.byTooltip('Remove room'));
      await tap(find.text('Remove'));
      expect(find.text('4 ft'), findsOneWidget);
      await back();
      expect(find.text('Zone A'), findsOneWidget);
      await back();
      await tap(find.text(steel.title));
      await tap(find.text('Room plan'));
      expect(find.text('4 ft'), findsOneWidget);
      await tap(find.byTooltip('Clear room'));
      await tap(find.text('Clear'));
      expect(find.text('4 ft'), findsNothing);
      await back();
      expect(find.text('Zone A'), findsOneWidget);
    },
  );
}
