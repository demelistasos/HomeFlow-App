// Φάση 5: σύνοψη μήνα (PDF), συγκεντρωτικό Excel, CSV, κατηγορίες, συνημμένα.
// Σύγκριση με το παλιό HomeFlow (expected.json από node tool/parity/oracle.js): τα ίδια νούμερα στη σύνοψη
// και ακριβώς τα ίδια αρχεία μέσα στο .xlsx. Μόνο ψεύτικα δεδομένα δοκιμής.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/phase5.dart';
import 'package:homeflow/data/tx.dart';
import 'package:homeflow/data/xlsx.dart';
import 'package:homeflow/ui/report_pdf.dart';

import 'phase4_test.dart' show near;

import 'parity/wording.dart';

/// Σύγκριση δομών JSON με ανοχή στους αριθμούς (π.χ. 1200 και 1200.0)
void same(dynamic a, dynamic b, String path) {
  if (a is XC) a = a.toJson();
  if (a is num && b is num) {
    near(a, b, path);
  } else if (a is List && b is List) {
    // στο JSON του παλιού οι κενές θέσεις στο τέλος μιας γραμμής δεν υπάρχουν· εδώ μπορεί να είναι null
    final n = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < n; i++) {
      same(i < a.length ? a[i] : null, i < b.length ? b[i] : null, '$path[$i]');
    }
  } else if (a is Map && b is Map) {
    for (final k in {...a.keys, ...b.keys}) {
      if (k == 's' && a[k] == null && !b.containsKey(k)) continue;
      same(a[k], b[k], '$path.$k');
    }
  } else {
    expect(a, b, reason: path);
  }
}

void main() {
  final fixtureText = File('test/parity/fixture.json').readAsStringSync();
  final exp = reword(jsonDecode(File('test/parity/expected.json').readAsStringSync())) as Map<String, dynamic>;
  final p5 = exp['p5'] as Map<String, dynamic>;
  late Db db;

  setUpAll(() => clock = () => DateTime(2026, 12, 12, 12));
  setUp(() {
    db = Db(normalize(jsonDecode(fixtureText) as Map));
    db.generateRecurring();
  });

  group('σύνοψη μήνα: ίδια με το παλιό', () {
    test('σύνολα, κατηγορίες, ενοίκια, εκκρεμότητες, διάταξη', () {
      for (final e in (p5['report'] as Map<String, dynamic>).entries) {
        final y = int.parse(e.key.substring(0, 4)), m = int.parse(e.key.substring(5));
        final r = db.monthReport(y, m), w = e.value as Map<String, dynamic>;
        final s = e.key;
        near(r.tI, w['tI'], '$s tI');
        near(r.tE, w['tE'], '$s tE');
        near(r.yI, w['yI'], '$s yI');
        near(r.yE, w['yE'], '$s yE');
        near(r.extra, w['extra'], '$s extra');
        same([for (final c in r.cI) {'name': c.name, 'extra': c.extra, 'v': c.v}], w['cI'], '$s cI');
        same([for (final c in r.cE) {'name': c.name, 'extra': c.extra, 'v': c.v}], w['cE'], '$s cE');
        same([
          for (final x in r.rent)
            {'name': x.t['name'], 'property': strOf(x.t['property']), 'share': db.shareOf(x.t), 'due': x.st.due, 'paid': x.st.paid, 'bal': x.bal, 'state': x.state, 'bad': x.bad}
        ], w['rent'], '$s rent');
        same([for (final x in r.todo) {'sort': x.sort, 'text': x.text, 'when': x.when, 'amt': x.amt, 'late': x.late}], w['todo'], '$s todo');
        same({'dense': r.layout.dense, 'cats': r.layout.cats, 'rent': r.layout.rent, 'todo': r.layout.todo}, w['L'], '$s L');
      }
    });
    test('διάταξη σε μία σελίδα με πολλές γραμμές', () {
      for (final l in p5['layouts'] as List) {
        final x = rptLayout(l[0] as int, l[1] as int, l[2] as int);
        same({'dense': x.dense, 'cats': x.cats, 'rent': x.rent, 'todo': x.todo}, l[3], 'layout $l');
      }
    });
  });

  group('Excel: ίδιο με το παλιό', () {
    Map<String, Object?> sheetJson(XSheet s) =>
        {'name': s.name, 'rows': s.rows, 'widths': s.widths, 'freeze': s.freeze, if (s.landscape) 'landscape': true, 'active': s.active};
    void sameBook(XBook b, Map<String, dynamic> w, String key) {
      expect(b.title, w['title'], reason: key);
      final ws = w['sheets'] as List;
      expect(b.sheets.map((s) => s.name).toList(), ws.map((s) => s['name']).toList(), reason: '$key: φύλλα');
      for (var i = 0; i < ws.length; i++) {
        same(sheetJson(b.sheets[i]), ws[i], '$key/${ws[i]['name']}');
      }
    }

    test('συγκεντρωτικό (όλα τα φύλλα, γραμμή-γραμμή)', () {
      for (final e in (p5['books'] as Map<String, dynamic>).entries) {
        final parts = e.key.split('/');
        sameBook(db.summaryBook(int.parse(parts[0]), parts[1]), e.value as Map<String, dynamic>, e.key);
      }
    });
    test('λίστα κινήσεων', () {
      final all = [...db.transactions]..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
      sameBook(db.txBook(all, 'Όλες οι κινήσεις'), p5['txBook'] as Map<String, dynamic>, 'tx');
      sameBook(db.txBook(db.txIn(2026, 11), 'Κινήσεις Νοέμβριος 2026'), p5['txBook2'] as Map<String, dynamic>, 'tx2');
    });
    test('τα αρχεία μέσα στο .xlsx είναι ίδια, χαρακτήρα-χαρακτήρα', () {
      final xl = p5['xlsx'] as Map<String, dynamic>;
      for (final e in xl.entries) {
        final XBook book;
        if (e.key == 'tx') {
          final all = [...db.transactions]..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
          book = db.txBook(all, 'Όλες οι κινήσεις');
        } else {
          final parts = e.key.split('/');
          book = db.summaryBook(int.parse(parts[0]), parts[1]);
        }
        final files = unzipText(buildXlsx(book))..remove('docProps/core.xml');
        final want = (e.value as Map<String, dynamic>).cast<String, String>();
        expect(files.keys.toList(), want.keys.toList(), reason: e.key);
        for (final f in want.keys) {
          expect(files[f], want[f], reason: '${e.key}: $f');
        }
      }
    });
    test('η χρονιά σε CSV', () {
      expect(db.yearCsv(2026), p5['csv']['text']);
    });
  });

  group('κατηγορίες', () {
    test('σειρά, νέα, σβήσιμο, πρόβλεψη', () {
      final exp0 = db.catsOf('expense');
      final second = exp0[1];
      db.moveCat(second, -1);
      expect(db.catsOf('expense').first, same2(second));
      expect(db.catsOf('expense').map((c) => c['order']).toList(), List.generate(exp0.length, (i) => i));
      db.moveCat(db.catsOf('expense').first, -1); // δεν πάει πιο πάνω
      expect(db.catsOf('expense').first, same2(second));
      expect(db.addCat('expense', '  ', 'cX'), 'Γράψτε ένα όνομα.');
      expect(db.addCat('expense', 'Κατοικίδια', 'cX'), isNull);
      final c = db.catById('cX')!;
      expect(c['icon'], '📦');
      expect(db.catsOf('expense').last, same2(c));
      db.setCatBudget(c, '120,5');
      expect(c['budget'], 120.5);
      db.setCatBudget(c, '');
      expect(c['budget'], isNull);
      expect(db.deleteCat(c), isTrue);
      expect(db.catById('cX'), isNull);
      expect(db.deleteCat(second), isFalse, reason: 'έχει κινήσεις');
    });
  });

  test('PDF μήνα: μία σελίδα Α4, και με πολλές γραμμές', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Directory('build').createSync(recursive: true);
    for (final (y, m) in [(2026, 11), (2026, 12)]) {
      final bytes = await monthReportPdf(db, db.monthReport(y, m));
      final text = latin1.decode(bytes);
      expect(RegExp(r'/Type\s*/Page[^s]').allMatches(text).length, 1, reason: '$y-$m');
      File('build/hf-report-$y-$m.pdf').writeAsBytesSync(bytes);
    }
    // πολλές εκκρεμότητες και κατηγορίες: πυκνά γράμματα και «και άλλοι»
    for (var i = 0; i < 40; i++) {
      db.addCat('expense', 'Δοκιμαστική κατηγορία με αρκετά μεγάλο όνομα $i', 'cT$i');
      db.transactions.add({'id': 'tT$i', 'type': 'expense', 'amount': 10 + i, 'categoryId': 'cT$i', 'date': '2026-11-0${1 + i % 9}', 'note': '', 'planned': i.isEven});
    }
    final r = db.monthReport(2026, 11);
    expect(r.layout.dense, isTrue);
    final bytes = await monthReportPdf(db, r);
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(bytes)).length, 1);
    File('build/hf-report-dense.pdf').writeAsBytesSync(bytes);
  });

  test('συνημμένα: όνομα αρχείου, εικονίδιο, σε τι ανήκουν', () {
    expect(attFileName('απόδειξη: 1/2?.pdf', 'ab12c'), endsWith('_ab12c_απόδειξη_ 1_2_.pdf'));
    expect(attIcon('a.PDF'), '📄');
    expect(attIcon('b.jpeg'), '🖼️');
    expect(attIcon('c.docx'), '📝');
    expect(attIcon('d.csv'), '📊');
    expect(attIcon('e.zip'), '📎');
    final t = db.tenants.first;
    expect(db.attOwner('tenant', t['id'] as String), same2(t));
    expect(db.attOwner('tx', db.transactions.first['id'] as String), same2(db.transactions.first));
    expect(db.attOwner('xyz', 'a'), isNull);
    expect(monthPdfName('2026-11'), 'HomeFlow 2026-11 Νοέμβριος.pdf');
  });
}

Matcher same2(Object o) => predicate((x) => identical(x, o), 'το ίδιο αντικείμενο');
