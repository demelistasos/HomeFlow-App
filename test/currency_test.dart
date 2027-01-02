// Νομίσματα: φαίνονται μόνο όσα έχουν λογαριασμό, και το καθένα έχει τη δική του ισοτιμία. Μόνο ψεύτικα δεδομένα.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/currency.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/phase4.dart';
import 'package:homeflow/data/phase5.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/forms.dart';

J acc(String id, String cur, num bal, {String kind = 'current', bool archived = false}) => {
      'id': id, 'bank': 'Τράπεζα $id', 'name': '', 'owner': '', 'currency': cur, 'kind': kind, 'archived': archived, 'order': 0,
      'history': [<String, dynamic>{'date': '2026-12-01', 'balance': bal}], 'moves': <dynamic>[]};

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  Db dbWith(List<J> accs, [Map<String, dynamic> settings = const {}]) => Db(normalize({'accounts': accs, 'settings': {...settings}}));

  group('υπολογισμοί', () {
    test('σύνολα με πολλά νομίσματα', () {
      final db = dbWith([acc('a', 'EUR', 100), acc('b', 'GBP', 80), acc('c', 'USD', 116), acc('d', 'CHF', 50, archived: true)]);
      expect(db.usedCurrencies(), ['EUR', 'USD', 'GBP']); // ο κλειστός δεν μετράει
      // χωρίς ισοτιμία δεν μετράει σαν ευρώ
      expect(db.moneyTotals().all, closeTo(200, .001));
      expect(db.setRate('0,8', 'GBP'), isNull);
      expect(db.moneyTotals().all, closeTo(300, .001));
      expect(db.moneyTotals().by['GBP'], 80);
      expect(db.kindSubtotal('current'), {'EUR': 100, 'GBP': 80, 'USD': 116});
      expect(db.assetPie().foreign['GBP'], closeTo(100, .001));
      expect(db.settings['usdPerEur'], 1.16); // η μία ισοτιμία δεν πειράζει την άλλη
      // μένει και μετά από αποθήκευση και άνοιγμα
      expect(Db(normalize(jsonDecode(jsonEncode(db.data)) as Map)).rateOf('GBP'), .8);
    });

    test('Excel: λέει μόνο τις ισοτιμίες που χρειάζονται', () {
      String head(Db db) => jsonEncode(db.summaryBook(2026, 'money').sheets.firstWhere((s) => s.name == 'Λογαριασμοί').rows.take(4).map((r) => r.map((c) => '${c is XC ? c.v : c}').toList()).toList());
      expect(head(dbWith([acc('a', 'EUR', 100)])), isNot(contains('Ισοτιμία')));
      expect(head(dbWith([acc('a', 'GBP', 100)], {'rates': {'GBP': .87}})), contains('1 € = 0,87 £'));
    });

    test('Excel: οι κινήσεις σε λίρες δεν γράφονται με €', () {
      final db = dbWith([acc('a', 'GBP', 100)..['moves'] = [<String, dynamic>{'id': 'm1', 'date': '2026-12-05', 'amount': 20, 'text': 'x', 'kind': 'in'}]], {'rates': {'GBP': .87}});
      final row = db.summaryBook(2026, 'money').sheets.firstWhere((s) => s.name == 'Κινήσεις λογαριασμών').rows.last;
      expect(row.first, contains('(£)'));
      expect([(row[3] as XC).s, (row[4] as XC).s], ['num', 'num']);
    });

    test('λογαριασμός που φαίνεται μόνο εν μέρει δεν βγάζει κάρτα νομίσματος', () {
      expect(dbWith([acc('a', 'EUR', 100), acc('b', 'GBP', 80)..['limited'] = true]).usedCurrencies(), ['EUR']);
    });

    test('ισοτιμία: κόμμα, τελεία, χιλιάδες, λάθη', () {
      expect(parseRate('0,87', 'GBP'), .87);
      expect(parseRate('0.87', 'GBP'), .87);
      expect(parseRate('0,8712', 'GBP'), .8712);
      expect(parseRate('17.000', 'IDR'), 17000);
      expect(parseRate('17,000', 'IDR'), 17000);
      expect(parseRate('1.650,5', 'ARS'), 1650.5);
      expect(parseRate('1.055', 'CHF'), 1.055);
      for (final x in ['', '0', 'abc', '-3', '1,2,3,4']) { expect(parseRate(x, 'CHF'), isNull, reason: x); }
      expect(parseRate('0,02', 'TRY'), isNull); // ανάποδα
    });

    test('κατάλογος: κάθε κωδικός μία φορά', () {
      expect({for (final c in currencies) c.code}.length, currencies.length);
      expect({for (final c in currencies) c.symbol}.length, currencies.length);
      expect(money(5, 'XYZ'), '5,00\u00A0XYZ');
    });
  });

  Future<AppState> open(WidgetTester t, List<J> accs, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-cur-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final app = AppState(Storage.at(dir.path));
    await t.runAsync(() async {
      await app.init(timers: false);
      final d = jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map<String, dynamic>;
      await app.replaceData(d..['accounts'] = accs, 'δοκιμή');
    });
    app.go('money');
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(seconds: 4));
    expect(t.takeException(), isNull);
    return app;
  }

  // CUR_SHOTS=<φάκελος>: γράφει και εικόνες
  final shots = Platform.environment['CUR_SHOTS'];
  Future<void> shot(WidgetTester t, String name) async {
    if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile(Uri.file('$shots/$name.png')));
  }

  const sizes = {'phone': Size(390, 844), 'ipad': Size(820, 1180), 'desktop': Size(1440, 900)};
  for (final e in sizes.entries) {
    testWidgets('${e.key}: μόνο ευρώ, χωρίς άλλα νομίσματα', (t) async {
      await open(t, [acc('a', 'EUR', 1500)], e.value);
      expect(find.textContaining('Σύνολο σε ευρώ'), findsOneWidget);
      expect(find.textContaining('ολάρια'), findsNothing);
      expect(find.textContaining('1 € ='), findsNothing);
      expect(find.text('Σε ευρώ'), findsNothing);
      await shot(t, '${e.key}-euro');
    });

    testWidgets('${e.key}: νέος λογαριασμός σε λίρες', (t) async {
      final app = await open(t, [acc('a', 'EUR', 1500)], e.value);
      await t.tap(find.textContaining('Νέος λογαριασμός').first);
      await t.pump(const Duration(milliseconds: 500));
      await t.ensureVisible(find.text('Άλλο νόμισμα…'));
      await t.pump();
      await t.tap(find.text('Άλλο νόμισμα…'));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      await t.enterText(find.widgetWithText(TextField, 'π.χ. λίρες ή GBP'), 'ΛΙΡΕΣ');
      await t.pump();
      expect(find.text('Δολάρια ΗΠΑ'), findsNothing);
      await shot(t, '${e.key}-pick');
      await t.tap(find.text('Λίρες Αγγλίας'));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      await t.enterText(find.widgetWithText(TextField, 'π.χ. ΕΤΕ'), 'Μπαρκλέις');
      final amounts = find.byType(AmountField);
      expect(amounts, findsNWidgets(2));
      await t.enterText(amounts.last, '435');
      // χωρίς ισοτιμία δεν αποθηκεύεται
      await t.tap(find.text('✓ Αποθήκευση').last);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Γράψτε την ισοτιμία.'), findsOneWidget);
      expect(app.db!.accounts.length, 1);
      await t.enterText(amounts.first, '0,87');
      await t.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('114,94'), findsOneWidget);
      await shot(t, '${e.key}-form');
      await t.tap(find.text('✓ Αποθήκευση').last);
      await t.pump(const Duration(milliseconds: 800));
      expect(app.db!.accounts.length, 2);
      expect(app.db!.moneyTotals().all, closeTo(2000, .01));
      expect(find.text('Σε λίρες Αγγλίας'), findsOneWidget);
      expect(find.text('Σε ευρώ'), findsOneWidget);
      expect(find.textContaining('ολάρια'), findsNothing);
      await t.pump(const Duration(seconds: 6));
      await shot(t, '${e.key}-pounds');
      expect(t.takeException(), isNull);
    });

    testWidgets('${e.key}: τέσσερα νομίσματα και ένα χωρίς ισοτιμία', (t) async {
      await open(t, [acc('a', 'EUR', 1500), acc('b', 'USD', 580), acc('c', 'GBP', 200), acc('d', 'IDR', 9000000)], e.value);
      expect(find.textContaining('Χωρίς ισοτιμία'), findsNWidgets(2));
      await shot(t, '${e.key}-many');
      await t.tap(e.key == 'phone' ? find.text('Σε δολάρια ΗΠΑ') : find.textContaining('αλλαγή').first);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(AmountField), findsOneWidget);
      expect(find.text('1,1'), findsOneWidget);
    });
  }
}
