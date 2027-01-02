// Πέρασμα από δικό σας Excel. Τα αρχεία στο test/fixtures είναι φτιαχτά, με φτιαχτά ποσά και ονόματα:
// το αποθετήριο είναι δημόσιο και δεν μπαίνει ποτέ πραγματικό αρχείο εδώ.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/excel_import.dart';
import 'package:homeflow/data/excel_read.dart';
import 'package:homeflow/data/excel_table.dart';
import 'package:homeflow/data/phase5.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/data/xlsx.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/excel_dialog.dart';

Uint8List _file(String name) => File('test/fixtures/$name').readAsBytesSync();
XlTable _table([String name = 'pinakas.xls']) => findTables(readExcel(_file(name))).single;

Db _db() {
  final d = defaultData();
  (d['settings'] as Map)['persons'] = ['Άννα'];
  return Db(normalize(d));
}
String _cat(Db db, String name) => strOf(db.categories.firstWhere((c) => c['name'] == name)['id']);
void _tx(Db db, String cat, double amount, String date, {bool dayKnown = true, String type = 'expense'}) => db.transactions.add({
      'id': uid(), 'date': date, 'dayKnown': dayKnown, 'type': type, 'amount': amount, 'categoryId': _cat(db, cat), 'note': '', 'person': '', 'method': '', 'planned': false, 'tenantId': '', 'recurringId': '',
    });
XlLine _line(ExcelImport i, String label) => i.lines.firstWhere((l) => l.row.label == label);

void main() {
  // με την πραγματική γραμματοσειρά, για να φαίνεται αν κάτι δεν χωράει
  setUpAll(() => (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load());
  setUp(() => clock = () => DateTime(2025, 12, 20, 12));
  tearDown(() => clock = DateTime.now);

  group('ανάγνωση', () {
    for (final name in ['pinakas.xls', 'pinakas.xlsx', 'excel-default.xls']) {
      test('$name: ποσά, κείμενα, σχόλια, τύποι', () {
        final s = readExcel(_file(name));
        expect(s.map((x) => x.name), ['ΕΞΟΔΑ 2025', 'ΑΛΛΟ']);
        expect(s.first.cells[(4, 2)], 12.25);
        expect(s.first.cells[(5, 1)], 50, reason: 'τύπος =20+30');
        expect(s.first.cells[(6, 1)], '5+6', reason: 'γραμμένο ως κείμενο');
        expect(cleanNote(s.first.notes[(7, 2)]), 'ΔΕΗ 3 · νερό 5');
        // πολλά κείμενα: συνεχίζουν από εγγραφή σε εγγραφή
        for (var i = 0; i < 400; i++) { expect(s.last.text(i, 0), 'κείμενο με αρκετά γράμματα, για να συνεχίζει σε δεύτερη εγγραφή $i'); }
      });
    }

    test('αρχείο με κωδικό', () {
      expect(() => readExcel(_file('kleidomeno.xls')), throwsA(isA<ExcelError>().having((e) => e.password, 'password', true)));
      expect(() => readExcel(_file('kleidomeno.xls'), password: 'λάθος'), throwsA(isA<ExcelError>().having((e) => e.password, 'password', true)));
      expect(readExcel(_file('kleidomeno.xls'), password: 'dokimi').first.cells[(4, 2)], 12.25);
    });

    test('χαλασμένο ή άλλο αρχείο: μήνυμα, όχι σφάλμα', () {
      expect(() => readExcel(Uint8List.fromList(utf8.encode('όχι excel'))), throwsA(isA<ExcelError>()));
      expect(() => readExcel(Uint8List.sublistView(_file('pinakas.xls'), 0, 3000)), throwsA(isA<ExcelError>()));
      expect(() => readExcel(Uint8List.sublistView(_file('pinakas.xlsx'), 0, 3000)), throwsA(isA<ExcelError>()));
    });
  });

  group('απλά Excel', () {
    XlSheet sheet(List<List<Object?>> rows, [String name = 'Φύλλο1']) {
      final s = XlSheet(name);
      for (final (r, row) in rows.indexed) { for (final (c, v) in row.indexed) { if (v != null) s.put(r, c, v is num ? v.toDouble() : v); } }
      return s;
    }
    XlTable one(List<List<Object?>> rows, [String name = 'Φύλλο1']) => findTables([sheet(rows, name)]).single;
    List<(String, String, double, String, bool)> all(XlTable t) => [for (final r in t.rows) for (final c in r.cells) (r.type, r.label, c.amount, c.date, c.dayKnown)];

    test('λίστα με επικεφαλίδες', () {
      final t = one([
        ['Τα έξοδά μου'],
        ['Ημερομηνία', 'Περιγραφή', 'Ποσό'],
        [45992, 'Ψώνια', 20.5], // 1/12/2025
        ['3/12/2025', 'Βενζίνη', '1.030,40 €'],
        [null, 'Ψώνια', 7],
        ['κάποτε', 'Άγνωστο', 9],
        ['Σύνολο', null, 1057.9],
      ]);
      expect(all(t), [
        ('expense', 'Ψώνια', 20.5, '2025-12-01', true),
        ('expense', 'Ψώνια', 7, '2025-12-03', true),
        ('expense', 'Βενζίνη', 1030.4, '2025-12-03', true),
      ]);
      expect(t.skipped, 1);
    });

    test('χωρίς επικεφαλίδες', () {
      expect(all(one([[45992, 'Ψώνια', 20], [45993, 'Καφές', 3]])), [('expense', 'Ψώνια', 20, '2025-12-01', true), ('expense', 'Καφές', 3, '2025-12-02', true)]);
    });

    test('δύο στήλες, ο μήνας από το όνομα του φύλλου', () {
      expect(all(one([['Ενοίκιο', 400], ['Ρεύμα', 60]], 'Μάρτιος 2025')), [('expense', 'Ενοίκιο', 400, '2025-03-01', false), ('expense', 'Ρεύμα', 60, '2025-03-01', false)]);
      expect(all(one([['Έξοδο', 'Ποσό'], ['Ρεύμα', 60]], 'Μάρτιος 2025')), [('expense', 'Ρεύμα', 60, '2025-03-01', false)]);
    });

    test('έσοδα και έξοδα: δύο στήλες, πρόσημο, ή στήλη με το είδος', () {
      final want = [('income', 'Μισθός', 900.0, '2025-12-01', true), ('expense', 'Ψώνια', 30.0, '2025-12-02', true)];
      expect(all(one([['Ημ/νία', 'Αιτιολογία', 'Έσοδα', 'Έξοδα', 'Υπόλοιπο'], [45992, 'Μισθός', 900, null, 900], [45993, 'Ψώνια', null, 30, 870]])), want);
      expect(all(one([['Ημ/νία', 'Αιτιολογία', 'Πίστωση', 'Χρέωση'], [45992, 'Μισθός', 900, null], [45993, 'Ψώνια', null, -30]])), want);
      expect(all(one([['Ημ/νία', 'Αιτιολογία', 'Ποσό'], [45992, 'Μισθός', 900], [45993, 'Ψώνια', -30]])), want);
      expect(all(one([['Ημ/νία', 'Τύπος', 'Κατηγορία', 'Ποσό'], [45992, 'Έσοδο', 'Μισθός', 900], [45993, 'Έξοδο', 'Ψώνια', 30]])), want);
    });

    test('λίγοι μήνες, και μήνες στις γραμμές', () {
      final want = [
        ('expense', 'Ρεύμα', 50.0, '2025-01-01', false), ('expense', 'Ρεύμα', 60.0, '2025-02-01', false), ('expense', 'Ρεύμα', 70.0, '2025-03-01', false),
        ('expense', 'Νερό', 10.0, '2025-01-01', false), ('expense', 'Νερό', 12.0, '2025-03-01', false),
      ];
      expect(all(one([['', 'Ιανουάριος', 'Φεβρουάριος', 'Μάρτιος'], ['Ρεύμα', 50, 60, 70], ['Νερό', 10, null, 12]])), want);
      expect(all(one([['', 'Ρεύμα', 'Νερό'], ['Ιαν', 50, 10], ['Φεβ', 60, null], ['Μάρ', 70, 12]])), want);
      expect(all(one([['Μήνας', 'Έσοδα', 'Έξοδα'], ['Ιανουάριος', 900, 700]])), [('income', '', 900, '2025-01-01', false), ('expense', '', 700, '2025-01-01', false)]);
    });

    test('ημερομηνίες και ποσά, όπως τα γράφει ο καθένας', () {
      for (final (v, want) in <(Object, (String, bool)?)>[
        ('2025-03-12', ('2025-03-12', true)), ('12-3-25', ('2025-03-12', true)), ('12 Μαρτίου 2025', ('2025-03-12', true)), ('Μάρ 2025', ('2025-03-01', false)),
        ('03/2025', ('2025-03-01', false)), ('31/2/2025', null), ('καλημέρα', null), (12.0, null),
      ]) { expect(dateIn(v, year: 2025), want, reason: '$v'); }
      expect(dateIn(44530.0, year: 2025, d1904: true)?.$1, '2025-12-01');
      for (final (v, want) in <(Object, double?)>[('17,30 €', 17.3), ('1.234,56', 1234.56), ('1,234.56', 1234.56), ('1.234', 1234), ('-5', -5), ('5-', -5), ('10+20', 30), ('ψωμί', null)]) { expect(amountIn(v), want, reason: '$v'); }
    });

    test('τίποτα γνωστό: το φύλλο έρχεται χωρίς στήλες, και τις δείχνει ο χρήστης', () {
      final t = one([['α', 5]]);
      expect((t.rows.length, t.spec!.hasAmount), (0, false));
      expect(all(readList(t.sheet, t.spec!.copy(cols: {XlRole.note: 0, XlRole.amount: 1}, ym: '2025-04'))), [('expense', 'α', 5, '2025-04-01', false)]);
      expect(findTables([sheet([['μόνο κείμενο']])]), isEmpty);
    });

    test('με ημερομηνία: ό,τι υπάρχει δεν ξαναμπαίνει, ό,τι μοιάζει το αποφασίζει ο χρήστης', () {
      final db = _db();
      _tx(db, 'Σούπερ μάρκετ', 20, '2025-12-01');
      _tx(db, 'Σούπερ μάρκετ', 30, '2025-12-04');
      XlTable t() => one([['Ημερομηνία', 'Κατηγορία', 'Περιγραφή', 'Ποσό', 'Πρόσωπο'], [45992, 'Σούπερ μάρκετ', '', 20], [45992, 'Σούπερ μάρκετ', '', 20], [45993, 'Σούπερ μάρκετ', '', 30], [45994, 'Σούπερ μάρκετ', 'λαϊκή', 8, 'ΑΝΝΑ']]);
      final imp = ExcelImport(db, t()), items = imp.lines.single.items;
      expect(items.map((i) => (i.state, i.on)), [(XlState.same, false), (XlState.fresh, true), (XlState.fresh, false), (XlState.fresh, true)]);
      expect(items[2].why, contains('μοιάζει'));
      expect(imp.apply().count, 2);
      final last = db.transactions.last;
      expect((last['date'], last['dayKnown'], last['amount'], last['note'], last['person']), ('2025-12-03', true, 8, 'λαϊκή', 'Άννα'));
      expect(ExcelImport(db, t()).count, 0, reason: 'δεύτερη φορά τίποτα');
    });

    test('όλα τα έξοδα χωρίς κατηγορία με ένα πάτημα', () {
      final db = _db();
      final imp = ExcelImport(db, one([['Ημερομηνία', 'Περιγραφή', 'Ποσό'], [45992, 'ααα', 1], [45993, 'βββ', 2], [45994, 'γγγ', 3]]));
      expect((imp.open.length, imp.count), (3, 0));
      imp.setAll(newCat, income: false);
      expect((imp.open.length, imp.count), (0, 3));
    });

    test('το Excel που βγάζει η ίδια η εφαρμογή διαβάζεται πίσω', () {
      final db = _db();
      _tx(db, 'Σούπερ μάρκετ', 20, '2025-11-02');
      _tx(db, 'Ρεύμα', 41, '2025-10-01', dayKnown: false);
      _tx(db, 'Μισθός', 900, '2025-11-01', type: 'income');
      final tables = findTables(readExcel(Uint8List.fromList(buildXlsx(db.summaryBook(2025, 'home')))));
      final t = tables.firstWhere((t) => t.sheet.name.startsWith('Κινήσεις'));
      expect(all(t).map((x) => (x.$1, x.$3, x.$4, x.$5)).toSet(), {('expense', 20.0, '2025-11-02', true), ('expense', 41.0, '2025-10-01', false), ('income', 900.0, '2025-11-01', true)});
      for (final t in tables) { expect(ExcelImport(db, t).count, 0, reason: t.sheet.name); }
    });
  });

  test('ο πίνακας: έξοδα, έσοδα κάτω από το σύνολο, χωρίς τις παλιές χρονιές', () {
    final t = _table();
    expect((t.sheet.name, t.year), ('ΕΞΟΔΑ 2025', 2025));
    expect([for (final r in t.rows) if (!r.income) r.label], ['Δ.Ε.Η.', 'S.M.+ΨΩΜΙ', 'ΕΞΟΔΟΙ', 'ΒΟΥΝΟ']);
    expect([for (final r in t.rows) if (r.income) r.label], ['ΑΝΝΑ']);
    final eksodoi = t.rows[2].cells.first;
    expect((eksodoi.amount, eksodoi.asText), (11, true));
    expect(t.mismatches, [(1, 61.0, 72.0)], reason: 'το κείμενο «5+6» δεν μετράει στο σύνολο του Excel');
  });

  test('άδεια εφαρμογή: κατηγορίες, πέρασμα χωρίς μέρα, αναίρεση, δεύτερη φορά τίποτα', () {
    final db = _db();
    db.settings['accByCat'] = <String, dynamic>{_cat(db, 'Ρεύμα'): 'a1'};
    final before = jsonEncode(db.data);
    var imp = ExcelImport(db, _table());
    expect(db.catName(_line(imp, 'Δ.Ε.Η.').cat), 'Ρεύμα');
    expect(db.catName(_line(imp, 'S.M.+ΨΩΜΙ').cat), 'Σούπερ μάρκετ');
    expect(db.catName(_line(imp, 'ΕΞΟΔΟΙ').cat), 'Έξοδοι');
    expect(imp.open.map((l) => l.row.label), ['ΒΟΥΝΟ', 'ΑΝΝΑ']);
    expect(_line(imp, 'ΑΝΝΑ').person, 'Άννα');
    imp.setCat(_line(imp, 'ΒΟΥΝΟ'), newCat);
    imp.setCat(_line(imp, 'ΑΝΝΑ'), _cat(db, 'Μισθός'));
    expect(_line(imp, 'ΒΟΥΝΟ').items.map((i) => i.state), [XlState.fresh, XlState.negative]);
    expect(jsonEncode(db.data), before, reason: 'τίποτα δεν γράφεται πριν το πέρασμα');

    final r = imp.apply();
    expect(r.count, 10);
    final v = db.transactions.firstWhere((t) => db.catName(strOf(t['categoryId'])) == 'ΒΟΥΝΟ');
    expect((v['amount'], v['date'], v['dayKnown'], v['note'], v['source']), (8, '2025-02-01', false, 'ΔΕΗ 3 · νερό 5', 'excel'));
    expect(db.transactions.where((t) => t['type'] == 'income').map((t) => (t['person'], t['amount'])), [('Άννα', 100), ('Άννα', 110)]);
    expect(db.settings['accByCat'], {_cat(db, 'Ρεύμα'): 'a1'});

    imp = ExcelImport(db, _table());
    expect(imp.count, 0);
    expect(_line(imp, 'ΑΝΝΑ').cat, _cat(db, 'Μισθός'), reason: 'θυμάται την κατηγορία');
    r.undo();
    expect(jsonEncode(db.data), before);
  });

  test('σύγκριση: ίδιο, λιγότερα, περισσότερα, και μήνας που έχει ξαναπεράσει', () {
    final db = _db();
    _tx(db, 'Ρεύμα', 5, '2025-01-10');
    _tx(db, 'Ρεύμα', 6, '2025-01-12'); // 5 + 6 = 11 του Excel
    _tx(db, 'Σούπερ μάρκετ', 45, '2025-02-03'); // το Excel έχει 60
    _tx(db, 'Ρεύμα', 20, '2025-03-01', dayKnown: false); // το Excel έχει 13
    _tx(db, 'Μισθός', 100, '2025-01-05', type: 'income');
    final imp = ExcelImport(db, _table());
    XlItem at(String l, int m) => _line(imp, l).items.firstWhere((i) => i.cell.month == m);
    expect(at('Δ.Ε.Η.', 1).state, XlState.same);
    expect((at('S.M.+ΨΩΜΙ', 2).state, at('S.M.+ΨΩΜΙ', 2).add, at('S.M.+ΨΩΜΙ', 2).on), (XlState.less, 15, false));
    expect((at('Δ.Ε.Η.', 3).state, at('Δ.Ε.Η.', 3).can), (XlState.more, false));
    expect((at('ΕΞΟΔΟΙ', 3).state, at('ΕΞΟΔΟΙ', 3).on), (XlState.fresh, false), reason: 'ο Μάρτιος έχει ξαναπεράσει από Excel');
    expect(at('ΑΝΝΑ', 1).state, XlState.same, reason: 'τα έσοδα συγκρίνονται σε όποια κατηγορία κι αν είναι');
    at('S.M.+ΨΩΜΙ', 2).choice = true;
    imp.setCat(_line(imp, 'ΒΟΥΝΟ'), _cat(db, 'Διάφορα'));
    expect(at('S.M.+ΨΩΜΙ', 2).on, true, reason: 'η επιλογή μένει όταν αλλάζει άλλη γραμμή');
    imp.apply();
    expect(db.transactions.where((t) => t['source'] == 'excel' && t['amount'] == 15).single['note'], contains('διαφορά από το Excel'));
  });

  test('δύο γραμμές στην ίδια κατηγορία δεν παίρνουν το ίδιο ποσό της εφαρμογής', () {
    final db = _db();
    _tx(db, 'Διάφορα', 11, '2025-01-09');
    final imp = ExcelImport(db, _table());
    imp.setCat(_line(imp, 'Δ.Ε.Η.'), _cat(db, 'Διάφορα'));
    imp.setCat(_line(imp, 'ΕΞΟΔΟΙ'), _cat(db, 'Διάφορα')); // και οι δύο 11 τον Ιανουάριο
    expect([for (final l in ['Δ.Ε.Η.', 'ΕΞΟΔΟΙ']) _line(imp, l).items.first.state], [XlState.same, XlState.fresh]);
  });

  test('μήνες που δεν ήρθαν ακόμα δεν είναι επιλεγμένοι', () {
    clock = () => DateTime(2025, 2, 10, 12);
    final imp = ExcelImport(_db(), _table());
    expect([for (final i in _line(imp, 'Δ.Ε.Η.').items) i.on], [true, true, false]);
  });

  for (final (name, size) in [('κινητό', const Size(400, 860)), ('υπολογιστής', const Size(1280, 900))]) {
    testWidgets('οθόνη, $name: κατηγορία, μήνες, πέρασμα, αναίρεση', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final dir = Directory.systemTemp.createTempSync('hf-excel-');
      addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
      final app = AppState(Storage.at(dir.path));
      await t.runAsync(() async { await app.init(timers: false); await app.replaceData(_db().data, 'δοκιμή'); });
      app.go('list');
      await t.pumpWidget(HomeFlowApp(app: app));
      await t.pump(const Duration(seconds: 4));
      expect(find.textContaining('Από Excel'), findsOneWidget);
      showExcelImport(app.navKey.currentContext!, app, [_table()]);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f.first);
        await t.pump();
        await t.tap(f.first);
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.text('Θέλουν κατηγορία 2 γραμμές'), findsOneWidget);
      expect(find.textContaining('Ιανουάριος: το σύνολο εξόδων'), findsOneWidget);
      await tap(find.text('+ Νέα: ΒΟΥΝΟ'));
      expect(find.text('Θέλει κατηγορία 1 γραμμή'), findsOneWidget);
      await tap(find.text('S.M.+ΨΩΜΙ'));
      await tap(find.textContaining('Ιανουάριος · 50,00'));
      expect(find.text('Πέρασμα 7 ποσών'), findsOneWidget);
      await t.tap(find.text('Πέρασμα 7 ποσών'));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Πέρασμα των υπολοίπων'));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(ExcelImportView), findsNothing);
      expect(app.db!.transactions.length, 7);
      await t.tap(find.text('Αναίρεση'));
      await t.pump(const Duration(seconds: 1));
      expect(app.db!.transactions, isEmpty);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('οθόνη, $name: απλή λίστα, στήλες, άλλο φύλλο, όλα μαζί', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final dir = Directory.systemTemp.createTempSync('hf-excel-');
      addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
      final app = AppState(Storage.at(dir.path));
      await t.runAsync(() async { await app.init(timers: false); await app.replaceData(_db().data, 'δοκιμή'); });
      await t.pumpWidget(HomeFlowApp(app: app));
      await t.pump(const Duration(seconds: 4));
      final a = XlSheet('Έξοδα Δεκεμβρίου'), b = XlSheet('Σημειώσεις');
      for (final (r, (d, l, x)) in [(45992.0, 'Πρώτο με μεγάλη περιγραφή που δεν χωράει', 10.0), (45993.0, 'Δεύτερο', 20.0), (45994.0, 'Τρίτο', 30.0)].indexed) { a..put(r + 1, 0, d)..put(r + 1, 1, l)..put(r + 1, 2, x); }
      a..put(0, 0, 'Ημερομηνία')..put(0, 1, 'Περιγραφή')..put(0, 2, 'Ποσό');
      b..put(0, 0, 'Ένα')..put(0, 1, 5.0)..put(1, 0, 'Δύο')..put(1, 1, 6.0);
      showExcelImport(app.navKey.currentContext!, app, findTables([b, a]));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f.first);
        await t.pump();
        await t.tap(f.first);
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.textContaining('Διαβάστηκαν 3 ποσά'), findsOneWidget);
      await tap(find.text('Στήλες'));
      expect(find.text('C: Ποσό'), findsOneWidget);
      await tap(find.text('Είναι έσοδα'));
      expect(find.text('Νέα κατηγορία για κάθε έσοδο'), findsOneWidget);
      await tap(find.text('Είναι έξοδα'));
      await tap(find.text('Άλλο φύλλο…'));
      await tap(find.text('Σημειώσεις'));
      expect(find.text('Ποιος μήνας;'), findsOneWidget);
      await tap(find.text('Άλλο φύλλο…'));
      await tap(find.text('Έξοδα Δεκεμβρίου'));
      await tap(find.text('Νέα κατηγορία για κάθε έξοδο'));
      await tap(find.text('Πέρασμα 3 ποσών'));
      await t.pump(const Duration(seconds: 1));
      expect(app.db!.transactions.map((x) => (x['date'], x['amount'])), [('2025-12-01', 10), ('2025-12-02', 20), ('2025-12-03', 30)]);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 10));
    });
  }
}
