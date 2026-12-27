// Βασικές κατηγορίες σε νέο αρχείο, προσθήκη άλλων, και καμία αλλαγή σε αρχεία που υπάρχουν ήδη.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/phase3.dart';
import 'package:homeflow/data/phase5.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';

List<String> names(Db db, String type) => [for (final c in db.catsOf(type)) strOf(c['name'])];
Db reopen(Db db) => Db(normalize(jsonDecode(jsonEncode(db.data)) as Map));

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  test('νέο αρχείο: μόνο οι βασικές, και μετά από νέο άνοιγμα', () {
    var db = Db(normalize(defaultData()));
    for (var i = 0; i < 2; i++) {
      expect(names(db, 'expense'), ['Σούπερ μάρκετ', 'Ρεύμα', 'Νερό', 'Τηλέφωνο & ίντερνετ', 'Καύσιμα', 'Γιατροί & φάρμακα', 'Έξοδοι', 'Διάφορα']);
      expect(names(db, 'income'), ['Μισθός', 'Άλλα έσοδα']);
      db = reopen(db);
    }
  });

  test('χωράφι, ενοίκια, εφορία και αυτοκίνητο: η κατηγορία μπαίνει μόλις χρειαστεί, μία φορά', () {
    var db = Db(normalize(defaultData()));
    expect(db.saveWater('2', '2026-07-01'), isNull);
    expect(db.fieldPay(2026, amountStr: '40', date: '2026-10-01', addExpense: true), isNull);
    db.rentCatId();
    db.taxCatId();
    final car = <String, dynamic>{'id': 'k1', 'name': 'Αμάξι', 'fuelCategoryId': '', 'km': <dynamic>[], 'services': <dynamic>[]};
    db.cars.add(car);
    for (final w in ['Λάδια', 'Φρένα']) {
      expect(db.saveService(car, ServiceDraft()..work = w..date = '2026-10-02'..amountStr = '80'), isNull);
    }
    db = reopen(db);
    db..fieldCatId()..rentCatId()..taxCatId();
    expect(names(db, 'expense').skip(8), unorderedEquals(['Χωράφι – πότισμα', 'Εφορία', 'Αυτοκίνητο']));
    expect(names(db, 'income'), unorderedEquals(['Μισθός', 'Άλλα έσοδα', 'Ενοίκια']));
    expect(db.transactions.map((t) => db.catName(t['categoryId'] as String?)), ['Χωράφι – πότισμα', 'Αυτοκίνητο', 'Αυτοκίνητο']);
  });

  test('αρχείο που υπάρχει ήδη: ίδιες κατηγορίες και κινήσεις', () {
    final raw = jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map;
    final cats = [for (final c in raw['categories'] as List) (c as Map)['name']], tx = (raw['transactions'] as List).length;
    final db = Db(normalize(raw));
    expect(db.categories.map((c) => c['name']).take(cats.length), cats);
    expect(db.transactions.length, tx);
    expect(db.settings.containsKey('basicCats'), isFalse);
  });

  testWidgets('Ρυθμίσεις: έτοιμη πρόταση ή δικό του όνομα', (t) async {
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-cats-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final app = AppState(Storage.at(dir.path));
    await t.runAsync(() async { await app.init(timers: false); await app.replaceData(defaultData(), 'δοκιμή'); });
    app.go('settings', tab: 'exp');
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(seconds: 4));

    Future<void> open() async {
      final b = find.text('+ Νέα κατηγορία εξόδων');
      await t.ensureVisible(b);
      await t.pump();
      await t.tap(b);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }
    await open();
    await t.tap(find.textContaining('Κατοικίδια'));
    await t.pump(const Duration(seconds: 1));
    expect(app.db!.catsOf('expense').last, containsPair('icon', '🐾'));
    await open();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('Κατοικίδια')), findsNothing, reason: 'υπάρχει ήδη');
    await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Μουσική');
    await t.tap(find.text('✓ Αποθήκευση'));
    await t.pump(const Duration(seconds: 1));
    expect(names(app.db!, 'expense').skip(8), ['Κατοικίδια', 'Μουσική']);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 5));
  });
}
