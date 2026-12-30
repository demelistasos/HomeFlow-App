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
import 'package:homeflow/data/storage.dart';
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

  test('ο πίνακας: έξοδα, έσοδα κάτω από το σύνολο, χωρίς τις παλιές χρονιές', () {
    final t = _table();
    expect((t.sheet, t.year), ('ΕΞΟΔΑ 2025', 2025));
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
  }
}
