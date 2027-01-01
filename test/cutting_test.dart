import 'dart:convert';
import 'dart:math';
import 'package:civil_hub/cutting.dart';
import 'package:civil_hub/cutting_screen.dart';
import 'package:civil_hub/units.dart';
import 'package:flutter/material.dart';
import 'package:civil_hub/estimates.dart';
import 'package:civil_hub/forms.dart';
import 'package:civil_hub/hub.dart';
import 'package:flutter_test/flutter_test.dart';

Fields config() => defaults()..['project'] = 'Site A';
Fields demand(String len, int n) => {
  'room': 'A',
  'mark': 'A1',
  'grade': 'Fe',
  'spec': 'S',
  'diameter': '0.04',
  'length': len,
  'count': '$n',
};
void main() {
  test('reference schedule yields 11 rods, 34 pieces, 52 ft remaining', () {
    final p = optimize(example(), config(), []);
    expect(p.rods, hasLength(11));
    expect(p.pieces, hasLength(34));
    expect(p.cuts, 28);
    expect(p.purchased, feetTicks('440'));
    expect(p.requiredLength, feetTicks('388'));
    expect(p.reusable, feetTicks('52'));
    expect(p.utilization.toStringAsFixed(2), '88.18');
    expect(p.waste, BigInt.zero);
    final ten = p.rods
        .where((r) => r.pieces.first.order.mark == '10 mm')
        .toList();
    expect(ten.map((r) => r.pieces.length), [4, 4, 4, 4, 4, 4, 2]);
    expect(ten.last.available, feetTicks('20'));
    expect(
      p.rods
          .where((r) => r.pieces.first.order.mark == '8 mm')
          .map((r) => ft(r.available)),
      List.filled(4, '8 ft'),
    );
  });
  test('kerf positions, end piece, waste and rejection', () {
    final s = config()
      ..['loss'] = '0.25'
      ..['min'] = '10';
    final p = optimize([demand('10', 3)], s, []);
    expect(p.pieces.map((c) => ft(c.end)), ['10 ft', '20.25 ft', '30.5 ft']);
    expect(p.waste, feetTicks('10'));
    expect(p.loss, feetTicks('0.75'));
    expect(p.reusable, BigInt.zero);
    expect(optimize([demand('40', 1)], s, []).cuts, 0);
    for (final invalid in ['39.99', '-1', '0', 'NaN', '41']) {
      expect(
        () => optimize([demand(invalid, 1)], s, []),
        throwsFormatException,
      );
    }
    expect(() => optimize([demand('10', 0)], s, []), throwsFormatException);
  });
  test('multiple rooms, stock lengths and distinct specifications', () {
    final rows = [
      demand('12', 1),
      demand('8', 1)..['room'] = 'B',
      demand('8', 1)..['grade'] = 'B',
      demand('8', 1)..['spec'] = 'B',
      demand('8', 1)..['diameter'] = '0.08',
    ];
    final p = optimize(rows, config()..['stock'] = '20,40', []);
    expect(p.rods.length, 4);
    expect(p.rods.first.stock, feetTicks('20'));
    expect(p.rods.first.rooms, 'A, B');
    expect(p.rods.first.pieces.last.cut, isFalse);
  });
  test(
    'inventory requires consent, survives saving, is never double spent',
    () {
      final row = demand('8', 2);
      final s = Offcut('L1', 'old', 'R', materialOf(row), feetTicks('20'));
      final job = Job('A', config()..['price'] = '2', [row], [s]);
      final db = Ledger([s]);
      expect(job.plan.purchased, BigInt.zero);
      expect(job.savings!, greaterThan(0));
      expect(() => db.start(job, confirmed: false), throwsStateError);
      expect(db.stock.single.id, 'L1');
      db.start(job, confirmed: true);
      expect(db.stock, isEmpty);
      db.progress(1);
      final loaded = Ledger.read(jsonDecode(jsonEncode(db.json)));
      expect(loaded.current!.done, 1);
      loaded.progress(2);
      loaded.progress(2);
      expect(loaded.stock.single.length, feetTicks('4'));
      loaded.progress(1);
      expect(loaded.stock, isEmpty);
      loaded.progress(2);
      expect(
        () => loaded.start(Job('next', config(), [row], [s]), confirmed: true),
        throwsStateError,
      );
      expect(() => optimize([row], config(), [s, s]), throwsFormatException);
    },
  );
  test('randomized stock conservation and matching', () {
    final rng = Random(18);
    for (int i = 0; i < 100; i++) {
      final rows = List.generate(
        8,
        (j) => demand('${1 + rng.nextInt(19)}', rng.nextInt(8) + 1)
          ..['mark'] = 'M$j'
          ..['room'] = 'R$j'
          ..['spec'] = 'S${j % 2}',
      );
      final p = optimize(
        rows,
        config()
          ..['loss'] = '0.125'
          ..['stock'] = '20,30,40'
          ..['min'] = '2',
        [],
      );
      expect(p.requiredLength + p.reusable + p.waste, p.stock);
      for (final r in p.rods) {
        var start = BigInt.zero;
        for (final c in r.pieces) {
          expect(c.start, start);
          expect(c.order.key, r.key);
          start = c.after;
        }
        expect(start + r.available, r.stock);
        expect(r.available >= BigInt.zero, isTrue);
      }
      for (final row in rows) {
        expect(
          p.pieces.where((c) => c.order.mark == row['mark']).length,
          int.parse(row['count']!),
        );
      }
    }
  });
  test('custom bends require a matched schedule and angle count', () {
    expect(
      BendProfile.approved('2,3,4', '45,-45', '1', feetTicks('10')).total,
      feetTicks('10'),
    );
    expect(
      () => BendProfile.approved('2,3', '45', '1', feetTicks('10')),
      throwsFormatException,
    );
    expect(
      () => BendProfile.approved('2,3', '45,90', '1', feetTicks('6')),
      throwsFormatException,
    );
  });
  test('reserved stock is released only from an uncut plan', () {
    final row = demand('8', 2);
    final source = Offcut(
      'stock-01',
      'Store',
      'A',
      materialOf(row),
      feetTicks('20'),
    );
    final ledger = Ledger([source]);
    ledger.start(Job('first', config(), [row], [source]), confirmed: true);
    final released = ledger.releaseUnused();
    expect(released.stock.single.id, source.id);
    expect(released.consumed, isEmpty);
    ledger.progress(1);
    expect(ledger.releaseUnused, throwsStateError);
    ledger.progress(2);
    final later = Ledger.read(jsonDecode(jsonEncode(ledger.json)));
    expect(later.consumed, contains(source.id));
    expect(
      () => later
          .withStock([source])
          .start(Job('second', config(), [row], [source]), confirmed: true),
      throwsStateError,
    );
  });

  testWidgets('demo navigation, language, play, cut, undo and export data', (
    tester,
  ) async {
    Map? report;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'load') return null;
      expect(call.method, 'download');
      report = call.arguments as Map;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: CuttingStudio()));
    await tester.pumpAndSettle();
    Future<void> tap(String text, {bool settle = true}) async {
      final f = find.text(text).first;
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
      }
    }

    await tap('தமிழ்');
    await tap('English');
    await tap('Try the 16 × 10 ft example');
    expect(find.textContaining('88.18%'), findsOneWidget);
    await tap('Start Cutting Plan');
    await tap('Play', settle: false);
    await tester.pump(const Duration(milliseconds: 600));
    await tap('Pause');
    expect(find.textContaining('0.00%'), findsWidgets);
    await tap('Mark as Completed');
    expect(find.textContaining('2.94%'), findsWidgets);
    await tap('Undo Completion');
    await tap('Download PDF');
    expect((report!['rods'] as List).length, 11);
    expect(find.textContaining('0.00%'), findsWidgets);
  });

  testWidgets('steel result to confirmed allocation, reload and completion', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final row = demand('8', 2);
    final offcut = Offcut(
      'L1',
      'Previous',
      'A',
      materialOf(row),
      feetTicks('20'),
    );
    var raw = jsonEncode(Ledger([offcut]).json);
    Ledger read() => Ledger.read(jsonDecode(raw));
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'load') return raw;
      expect(call.method, 'save');
      raw = call.arguments as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final d = Draft(steel)..fields = {'reference': 'A', 'waste': '0'};
    d.rows.first.addAll(row);
    await tester.pumpWidget(MaterialApp(home: Results(calculate(d).result!)));
    Future<void> press(String name) async {
      await tester.pumpAndSettle();
      final item = find.text(name).last;
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await press('View Cutting Plan');
    for (final entry in {
      'Room name': 'Room A',
      'Material specification': 'S',
    }.entries) {
      final f = find.widgetWithText(TextFormField, entry.key);
      await tester.ensureVisible(f);
      await tester.enterText(f, entry.value);
    }
    await press('View Cutting Plan');
    await press('Start Cutting Plan');
    expect(read().stock.single.id, 'L1');
    await press('Confirm');
    expect(read().stock, isEmpty);
    await press('Mark as Completed');
    expect(read().current!.done, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: CuttingStudio()));
    await press('Open saved plan');
    await press('Complete Rod');
    await press('Confirm');
    expect(read().current!.complete, isTrue);
    expect(read().stock.single.length, feetTicks('4'));
    await press('Reset Cutting Operation');
    await press('Confirm');
    expect(read().current!.done, 0);
    expect(read().stock, isEmpty);
  });
}
