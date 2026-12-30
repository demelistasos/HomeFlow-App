// Επιλογή λογαριασμού στη φόρμα κίνησης: τι φαίνεται αμέσως, με λίγους και με πολλούς λογαριασμούς.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/data/tx.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/forms.dart';
import 'package:homeflow/ui/theme.dart';

J acc(String id, String name, int order, {String bank = 'Τράπεζα', String kind = 'current', String cur = 'EUR'}) => {
      'id': id, 'bank': bank, 'name': name, 'owner': '', 'currency': cur, 'kind': kind, 'archived': false, 'order': order, 'history': <dynamic>[], 'moves': <dynamic>[]};
void use(Db db, String id, int n, [String date = '2026-11-01']) {
  for (var i = 0; i < n; i++) {
    db.transactions.add({'id': uid(), 'date': date, 'type': 'expense', 'amount': 1, 'categoryId': db.categories.first['id'], 'accountId': id});
  }
}

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });
  List<String> ids(Db db, [String sel = '']) => [for (final a in db.topAccounts(sel)) strOf(a['id'])];

  test('λίγοι: όλοι, χωρίς να έχει γίνει καμία κίνηση, τα μετρητά πρώτα', () {
    final db = Db(normalize(defaultData()));
    for (var i = 0; i < 5; i++) { db.accounts.add(acc('a$i', 'Λ$i', i)); }
    db.accounts.add(acc('m', 'Μετρητά', 9, bank: '', kind: 'cash'));
    db.accounts.addAll([acc('x', 'Κλειστός', 10)..['archived'] = true, acc('d', 'Δολάρια', 11, cur: 'USD')]);
    expect(ids(db), ['m', 'a0', 'a1', 'a2', 'a3', 'a4']);
  });

  test('πολλοί: τα μετρητά και οι συχνοί του τελευταίου χρόνου, και ο επιλεγμένος', () {
    final db = Db(normalize(defaultData()));
    for (var i = 0; i < 9; i++) { db.accounts.add(acc('a$i', 'Λ$i', i)); }
    db.accounts.add(acc('m', 'Μετρητά', 9, bank: '', kind: 'cash'));
    expect(ids(db), ['m', 'a0', 'a1', 'a2', 'a3', 'a4']);
    use(db, 'a7', 3);
    use(db, 'a5', 8);
    use(db, 'a8', 50, '2024-01-01'); // παλιά χρήση δεν μετράει
    expect(ids(db), ['m', 'a5', 'a7', 'a0', 'a1', 'a2']);
    expect(ids(db, 'a8'), ['m', 'a5', 'a7', 'a0', 'a1', 'a2', 'a8']);
  });

  testWidgets('φόρμα: «Άλλοι λογαριασμοί», επιλογή και αποθήκευση', (t) async {
    t.view.physicalSize = const Size(360, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-acc-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final app = AppState(Storage.at(dir.path));
    await t.runAsync(() async { await app.init(timers: false); await app.startFresh(); });
    final db = app.db!;
    for (var i = 0; i < 8; i++) { db.accounts.add(acc('a$i', 'Λογαριασμός με μεγάλο όνομα $i', i, bank: 'Πολύ μεγάλο όνομα τράπεζας')); }
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(seconds: 4));
    app.hooks!.openTx('expense');
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(AccTile), findsNWidgets(6));
    await t.ensureVisible(find.text('＋ Άλλοι λογαριασμοί (2)'));
    await t.pump();
    await t.tap(find.text('＋ Άλλοι λογαριασμοί (2)'));
    await t.pump();
    expect(find.byType(AccTile), findsNWidgets(8));
    await t.ensureVisible(find.textContaining('όνομα 7'));
    await t.pump();
    await t.tap(find.textContaining('όνομα 7'));
    await t.pump();
    await t.tap(find.text('▴ Μόνο οι συχνοί'));
    await t.pump();
    expect(t.widget<AccTile>(find.widgetWithText(AccTile, 'Λογαριασμός με μεγάλο όνομα 7')).sel, isTrue, reason: 'ο επιλεγμένος μένει στην οθόνη');
    expect(t.takeException(), isNull);
  });

  testWidgets('μέλος που δεν βλέπει όλα: ο λογαριασμός επιλέγεται χωρίς να φαίνεται υπόλοιπο', (t) async {
    final db = Db(normalize(defaultData()));
    db.accounts.addAll([acc('a', 'Κανονικός', 0), acc('b', 'Χαρτζιλίκι', 1)..['limited'] = true]);
    Future<void> show(String sel) => t.pumpWidget(MaterialApp(theme: buildTheme(Hf.light), home: Scaffold(body: AccPicker(db: db, type: 'expense', sel: sel, onSelect: (_) {}))));
    await show('a');
    expect(find.textContaining('υπόλοιπο'), findsOneWidget);
    await show('b');
    expect(find.byType(AccTile), findsNWidgets(2));
    expect(find.textContaining('υπόλοιπο'), findsNothing);
  });
}
