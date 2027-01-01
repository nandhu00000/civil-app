import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:civil_hub/hub.dart';
import 'package:civil_hub/forms.dart';

void main() {
  test('required fields and numeric rules', () {
    expect(Draft(steel).check(), hasLength(7));
    expect(Draft(brick).rows, isEmpty);
    for (final value in [
      '',
      '0',
      '-1',
      '3 m',
      '1,2',
      '5e1',
      'NaN',
      '9' * 350,
    ]) {
      expect(errorFor(value, 'ft'), isNotNull);
    }
    expect(errorFor('0.25', 'ft'), isNull);
    expect(errorFor('0', '%'), isNull);
    expect(errorFor('-1', '%'), isNotNull);
    for (final value in ['0', '2.3', '-4', '9007199254740992']) {
      expect(errorFor(value, 'pcs'), isNotNull);
    }
  });
  test('duplicate marks', () {
    final d = Draft(steel);
    d.fields = {'reference': 'B', 'waste': '0'};
    d.rows.first.addAll({
      'mark': 'A1',
      'grade': 'A',
      'diameter': '0.04',
      'length': '4',
      'count': '12',
    });
    expect(d.check(), isEmpty);
    d.rows.add({...d.rows.first, 'mark': ' a1 '});
    expect(d.check().keys, ['1.mark']);
  });
  test('openings', () {
    final d = Draft(brick);
    d.fields = {
      'width': '5',
      'height': '3',
      'brickLength': '0.7',
      'brickHeight': '0.2',
      'vertical': '0.05',
      'bed': '0.05',
      'waste': '5',
    };
    d.rows.addAll([
      {'width': '1', 'height': '2'},
      {'width': '6', 'height': '4'},
    ]);
    expect(d.check().keys, ['1.width', '1.height']);
  });
  testWidgets('drafts survive navigation and reset separately', (tester) async {
    await tester.pumpWidget(const CivilHub());
    Future<void> tap(String label) async {
      final item = find.text(label);
      await tester.pumpAndSettle();
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await tap(steel.title);
    await tester.enterText(find.byType(TextFormField).first, 'Zone B');
    await tap('+  Add bar group');
    expect(find.text('Bar group 2'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(brick.title);
    await tap('+  Add opening');
    expect(find.text('Opening 1'), findsOneWidget);
    await tap('Reset');
    await tap('Clear');
    expect(find.text('Opening 1'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(steel.title);
    expect(find.text('Zone B'), findsOneWidget);
  });
}
