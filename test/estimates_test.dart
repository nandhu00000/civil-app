import 'package:civil_hub/estimates.dart';
import 'package:civil_hub/forms.dart';
import 'package:civil_hub/hub.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Draft bars() {
  final d = Draft.fromMetric(steel);
  d.fields = {'reference': 'Zone B rev 2', 'waste': '5'};
  d.rows.first.addAll({
    'mark': 'A1',
    'grade': 'A',
    'diameter': '12',
    'length': '4',
    'count': '12',
  });
  return d;
}

Draft wall() {
  final d = Draft.fromMetric(brick);
  d.fields = {
    'width': '5',
    'height': '3',
    'brickLength': '215',
    'brickHeight': '65',
    'vertical': '10',
    'bed': '10',
    'waste': '5',
  };
  d.rows.add({'width': '1', 'height': '2'});
  return d;
}

void main() {
  test('steel mass and allowance use unrounded lengths and unit mass', () {
    final d = bars();
    final s = calculate(d).result as SteelEstimate;
    expect(s.lengthFt, closeTo(48 / 0.3048, 1e-10));
    expect(s.lines.single.group.diameterFt, closeTo(12 / 304.8, 1e-12));
    expect(s.baseKg, closeTo(42.615076, 0.000001));
    expect(s.extraKg, closeTo(2.130754, 0.000001));
    expect(s.totalKg.toStringAsFixed(2), '44.75');
    d.fields['waste'] = '0';
    expect(
      (calculate(d).result as SteelEstimate).totalKg.toStringAsFixed(2),
      '42.62',
    );
  });

  test(
    'split rows preserve totals and different grades and diameters stay separate',
    () {
      final d = bars();
      d.rows.first['count'] = '5';
      d.rows.add({...d.rows.first, 'mark': 'A2', 'count': '7'});
      final split = calculate(d).result as SteelEstimate;
      expect(split.groups.values.single.feet, closeTo(48 / 0.3048, 1e-10));
      expect(split.totalKg.toStringAsFixed(2), '44.75');
      d.rows.add({...d.rows.first, 'mark': 'A3', 'grade': 'B'});
      d.rows.add({...d.rows.first, 'mark': 'A4', 'diameter': '0.07874015748'});
      final s = calculate(d).result as SteelEstimate;
      expect(s.groups.length, 3);
      expect(s.lines.last.kg, closeTo(s.lines.first.kg * 4, 1e-9));
    },
  );

  test('deduct openings and round once after breakage', () {
    final d = wall();
    final b = calculate(d).result as BrickEstimate;
    expect(b.grossFt2, closeTo(15 / 0.09290304, 1e-10));
    expect(b.openingsFt2, closeTo(2 / 0.09290304, 1e-10));
    expect(b.netFt2, closeTo(13 / 0.09290304, 1e-10));
    expect(b.moduleFt2, closeTo(16875 / 92903.04, 1e-10));
    expect(b.base, BigInt.from(771));
    expect(b.total, BigInt.from(809));
    final two = wall();
    two.rows.add({'width': '1', 'height': '1'});
    two.fields['waste'] = '0';
    expect((calculate(two).result as BrickEstimate).total, BigInt.from(712));
  });

  test('integer boundaries and unequal joints', () {
    final d = wall()..rows.clear();
    d.fields.addAll({'width': '2.25', 'height': '1.5'});
    BrickEstimate result() => calculate(d).result as BrickEstimate;
    expect(result().base, BigInt.from(200));
    expect(result().total, BigInt.from(210));
    d.fields.addAll({'width': '7.381893044619', 'waste': '0'});
    expect(result().total, BigInt.from(201));
    final unequal = wall()..fields.addAll({'vertical': '5', 'bed': '15'});
    expect(
      (calculate(unequal).result as BrickEstimate).moduleFt2,
      closeTo(17600 / 92903.04, 1e-10),
    );
  });

  test('no estimate for invalid schedule or nonpositive net wall', () {
    final d = wall();
    d.rows.add({'width': '5', 'height': '2.6'});
    expect(calculate(d).result, isNull);
    expect(calculate(d).errors.keys, ['1.width']);
    d.rows.last['height'] = '9.84';
    expect(calculate(d).result, isNull);
    d.rows.clear();
    d.fields['width'] = '0.1234567890123';
    expect(calculate(d).result, isNull);
    final s = bars();
    s.rows.add({...s.rows.first});
    expect(calculate(s).result, isNull);
    s.rows.clear();
    expect(calculate(s).result, isNull);
  });

  test('feet inputs retain mass, grouping and unchanged non-length fields', () {
    final d = Draft(steel);
    d.fields = {'reference': 'Level 1', 'waste': '5'};
    d.rows.first.addAll({
      'mark': 'S1',
      'grade': 'A',
      'diameter': '0.04',
      'length': '10',
      'count': '12',
    });
    final result = calculate(d).result as SteelEstimate;
    expect(result.totalKg, closeTo(35.196133302596, 1e-10));
    expect(result.lengthFt, 120);
    expect(
      result.lines.single.kgPerFoot,
      closeTo(35.196133302596 / 126, 1e-10),
    );
    expect(result.lines.single.pieces, 12);
    expect(result.allowancePercent, 5);
  });

  test('feet inputs and openings respect exact whole-brick boundaries', () {
    final d = Draft(brick);
    d.fields = {
      'width': '12',
      'height': '5',
      'brickLength': '0.7',
      'brickHeight': '0.2',
      'vertical': '0.05',
      'bed': '0.05',
      'waste': '5',
    };
    d.rows.add({'width': '2', 'height': '1.875'});
    final b = calculate(d).result as BrickEstimate;
    expect(b.netFt2, 56.25);
    expect(b.moduleFt2, 0.1875);
    expect(b.perFt2, closeTo(16 / 3, 1e-10));
    expect(b.total, BigInt.from(315));
    d.fields['width'] = '12.000000000001';
    expect((calculate(d).result as BrickEstimate).total, BigInt.from(316));
  });

  for (final draft in [bars(), wall()]) {
    testWidgets('calculate, edit and recalculate ${draft.tool.title}', (
      tester,
    ) async {
      await tester.pumpWidget(MaterialApp(home: Editor(draft)));
      Future<void> press(Finder item) async {
        await tester.pumpAndSettle();
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      final button = find.text('Calculate');
      final check = find.byType(CheckboxListTile);
      final isSteel = draft.tool == steel;
      expect(
        find.text(isSteel ? 'Diameter (ft)' : 'Brick length (ft)'),
        findsOneWidget,
      );
      final original = isSteel ? '44.75 kg' : '809 bricks';
      await press(button);
      expect(find.text('Confirm the assumptions above'), findsOneWidget);
      await press(check);
      await press(button);
      expect(find.text(original), findsOneWidget);
      expect(
        find.textContaining(isSteel ? 'kg/ft' : 'Bricks per ft²'),
        findsWidgets,
      );
      await press(find.text('Edit inputs'));
      expect(find.text(original), findsNothing);
      final allowance = find.byType(TextFormField).at(isSteel ? 1 : 6);
      await tester.ensureVisible(allowance);
      await tester.enterText(allowance, '0');
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(check).value, isFalse);
      await press(check);
      await press(button);
      expect(find.text(isSteel ? '42.62 kg' : '771 bricks'), findsWidgets);
      expect(find.text(original), findsNothing);
    });
  }
}
