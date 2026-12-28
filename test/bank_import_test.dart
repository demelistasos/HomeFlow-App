// Πέρασμα κινήσεων από PDF τράπεζας. Όλα τα ονόματα, τα ποσά και ο λογαριασμός είναι φτιαχτά:
// το αποθετήριο είναι δημόσιο και δεν μπαίνει ποτέ πραγματική κίνηση λογαριασμού εδώ.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/bank_pdf.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/bank_import.dart';
import 'package:homeflow/data/bank_statement.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/phase4.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/data/tx.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/bank_dialog.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _iban = 'GR0001100000000000000001234';

/// (εγγραφή, αξία, κωδικός, αιτιολογία, ποσό· αρνητικό = χρέωση)
typedef _R = (String, String, String, String, double);
const _rows = <_R>[
  ('02/11/2026', '31/10/2026', '040', 'GALAXIAS', -30.10),
  ('03/11/2026', '03/11/2026', '020', 'ΑΝΑΛΗΨΗ ATM ΕΣΩΤΕΡΙΚΟΥ', -80),
  ('04/11/2026', '04/11/2026', '013', 'DOKIMIS PETROS', 9),
  ('05/11/2026', '05/11/2026', '013', 'PARADEIGMA ANNA', 7.5),
  ('06/11/2026', '06/11/2026', '022', 'ENTOLH 700XXAAAA11', -12),
  ('07/11/2026', '06/11/2026', '040', 'Spotify P00AA11BB2', -8.99),
  ('10/11/2026', '09/11/2026', '040', 'AGNOSTO MAGAZI', -21),
  ('12/11/2026', '12/11/2026', '064', 'ΔΟΚΙΜΑΣΤΙΚΟΣ ΝΙΚΟΣ ΙΩΑΝΝΗΣ', 1200),
  ('21/11/2026', '20/11/2026', '040', 'NOVA', -40),
];

List<String> _lines([List<_R> rows = _rows, double opening = 500]) {
  var bal = opening;
  return [
    'ΠΡΟΗΓΟΥΜΕΝΟ ΥΠΟΛΟΙΠΟ ${numFmt(opening)}',
    for (final (a, b, c, t, v) in rows) '$a $b $c $t ${numFmt(v.abs())} ${v < 0 ? 'Χ' : 'Π'} ${numFmt(bal = round2(bal + v))}',
    'ΝΕΟ ΥΠΟΛΟΙΠΟ ${numFmt(bal)}',
    'Κίνηση λογαριασμού ΝΟΕΜΒΡΙΟΣ 2026',
    'ΛΟΓΑΡΙΑΣΜΟΣ ΤΑΜΙΕΥΤΗΡΙΟΥ (ΕΥΡΩ)',
    'IBAN: $_iban',
    'Συνδικαιούχοι:',
    'ΝΙΚΟΣ ΔΟΚΙΜΑΣΤΙΚΟΣ',
    'ΟΔΟΣ 1',
    'Ημερομηνία Έκδοσης: 30/11/2026',
  ];
}

Db _db() {
  final db = Db(normalize(defaultData()));
  for (final (id, bank, kind) in [('eth', 'Εθνική Τράπεζα', 'current'), ('cash', '', 'cash'), ('alt', 'Άλλη', 'current')]) {
    db.accounts.add({'id': id, 'bank': bank, 'name': id, 'owner': '', 'currency': 'EUR', 'kind': kind, 'archived': false, 'order': 0, 'history': [<String, dynamic>{'date': '2026-10-01', 'balance': 500}], 'moves': <dynamic>[]});
  }
  return db;
}

String _cat(Db db, String name) => strOf(db.categories.firstWhere((c) => c['name'] == name)['id']);
J _tx(Db db, String id, String cat, double amount, String date, {String note = '', String type = 'expense', bool planned = false, String rec = ''}) {
  final t = <String, dynamic>{'id': id, 'date': date, 'dayKnown': true, 'type': type, 'amount': amount, 'categoryId': _cat(db, cat), 'note': note, 'person': '', 'method': '', 'planned': planned, 'tenantId': '', 'recurringId': rec};
  db.transactions.add(t);
  return t;
}
BankItem _item(BankImport b, String text) => b.items.firstWhere((i) => i.row.text.startsWith(text));
void _answerAll(BankImport b) { for (final i in b.open.toList()) { b.setCategory(i, _cat(b.db, i.row.income ? 'Άλλα έσοδα' : 'Διάφορα')); } }

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  group('διάβασμα', () {
    test('κινήσεις, υπόλοιπα, δικαιούχοι', () {
      final s = parseStatement(_lines());
      expect((s.bank, s.last4, s.label, s.date, s.opening, s.closing), ('Εθνική', '1234', 'Νοέμβριος 2026', '2026-11-30', 500, 1524.41));
      expect(s.rows.length, _rows.length);
      expect(s.holders, ['ΝΙΚΟΣ ΔΟΚΙΜΑΣΤΙΚΟΣ']);
      expect((s.rows.first.day, s.rows.first.booked, s.rows.first.income), ('2026-10-31', '2026-11-02', false));
    });

    test('αν λείπει ή διαβαστεί λάθος μία κίνηση, δεν περνάει τίποτα', () {
      expect(() => parseStatement(_lines()..removeAt(4)), throwsA(isA<BankPdfError>()));
      final l = _lines();
      l[1] = l[1].replaceFirst('30,10', '31,10');
      expect(() => parseStatement(l), throwsA(isA<BankPdfError>()));
      expect(() => parseStatement(_lines()..removeWhere((x) => x.startsWith('ΝΕΟ'))), throwsA(isA<BankPdfError>()));
    });

    test('σκαναρισμένο, άσχετο PDF, άλλη τράπεζα: καθαρό μήνυμα', () {
      String msg(List<String> l) { try { parseStatement(l); return ''; } on BankPdfError catch (e) { return e.message; } }
      expect(msg(['', ' ']), contains('σκαναρισμένο'));
      expect(msg(['Τιμολόγιο']), contains('IBAN'));
      expect(msg(['IBAN GR0001400000000000000001234']), contains('Alpha Bank'));
    });

    test('από πραγματικό αρχείο PDF, δύο σελίδες', () async {
      final font = pw.Font.ttf(ByteData.sublistView(File('assets/fonts/pdf/${Directory('assets/fonts/pdf').listSync().map((f) => f.uri.pathSegments.last).firstWhere((n) => n.endsWith('.ttf'))}').readAsBytesSync()));
      final doc = pw.Document(), all = _lines();
      for (final part in [all.sublist(0, 6), all.sublist(6)]) {
        doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [for (final l in part) pw.Text(l, style: pw.TextStyle(font: font, fontSize: 9))])));
      }
      final tmp = Directory.systemTemp.createTempSync('hf-pdf-');
      addTearDown(() { try { tmp.deleteSync(recursive: true); } catch (_) {} });
      final s = parseStatement((await pdfLines(await doc.save(), tmpPath: tmp.path))!);
      expect([for (final r in s.rows) r.text], [for (final r in _rows) r.$4]);
      await expectLater(pdfLines(Uint8List.fromList(utf8.encode('όχι pdf')), tmpPath: tmp.path), throwsA(isA<BankPdfError>()));
    });
  });

  group('κατηγορίες', () {
    test('σίγουρα μόνα τους, τα υπόλοιπα ρωτάνε', () {
      final db = _db(), b = BankImport(db, parseStatement(_lines()));
      expect(b.acc, 'eth');
      expect((_item(b, 'GALAXIAS').cat, _item(b, 'GALAXIAS').ask), (_cat(db, 'Σούπερ μάρκετ'), BankAsk.none));
      expect(_item(b, 'NOVA').cat, _cat(db, 'Τηλέφωνο & ίντερνετ'));
      expect(_item(b, 'AGNOSTO').ask, BankAsk.category);
      expect((_item(b, 'Spotify').ask, _item(b, 'Spotify').idea?.$1), (BankAsk.category, 'Συνδρομές'));
      expect((_item(b, 'ΑΝΑΛΗΨΗ').act, _item(b, 'ΑΝΑΛΗΨΗ').other), (BankAct.transfer, 'cash'));
      expect(_item(b, 'ΔΟΚΙΜΑΣΤΙΚΟΣ').ask, BankAsk.transfer);
      expect(b.similar(_item(b, 'DOKIMIS')), [_item(b, 'PARADEIGMA')]);
    });

    test('ίδιο επώνυμο με άλλο όνομα δεν είναι ο δικαιούχος', () {
      final b = BankImport(_db(), parseStatement(_lines([('12/11/2026', '12/11/2026', '064', 'ΔΟΚΙΜΑΣΤΙΚΟΣ ΠΕΤΡΟΣ ΝΙΚΟΣ', 24)])));
      expect(b.items.single.ask, BankAsk.category);
    });

    test('θυμάται την απάντηση τον επόμενο μήνα, όχι όμως για σκέτο αριθμό εντολής', () {
      final db = _db(), b = BankImport(db, parseStatement(_lines()));
      _answerAll(b);
      b.apply();
      final next = BankImport(db, parseStatement(_lines([('10/12/2026', '09/12/2026', '040', 'AGNOSTO MAGAZI', -33), ('11/12/2026', '11/12/2026', '022', 'ENTOLH 700XXBBBB22', -12)])));
      expect((_item(next, 'AGNOSTO').cat, _item(next, 'AGNOSTO').ask), (_cat(db, 'Διάφορα'), BankAsk.none));
      expect(_item(next, 'ENTOLH').ask, BankAsk.category);
    });

    test('μαθαίνει από τις σημειώσεις που έχει ήδη γράψει ο χρήστης', () {
      final db = _db();
      _tx(db, 't1', 'Έξοδοι', 15, '2026-08-01', note: 'Άγνωστο μαγαζί');
      expect(_item(BankImport(db, parseStatement(_lines())), 'AGNOSTO').cat, _cat(db, 'Έξοδοι'));
    });
  });

  group('διπλές κινήσεις', () {
    test('ίδιο ποσό σε κοντινή μέρα: ρωτάει· «ίδια» δεν μπαίνει, «διαφορετική» μπαίνει', () {
      for (final same in [true, false]) {
        final db = _db();
        _tx(db, 't1', 'Σούπερ μάρκετ', 30.10, '2026-10-30');
        final b = BankImport(db, parseStatement(_lines())), i = _item(b, 'GALAXIAS');
        expect((i.ask, i.existing!['id']), (BankAsk.duplicate, 't1'));
        same ? b.yes(i) : b.no(i);
        _answerAll(b);
        b.apply();
        expect(db.transactions.where((t) => t['amount'] == 30.10).length, same ? 1 : 2);
      }
    });

    test('άλλο ποσό, μακρινή μέρα ή άλλος λογαριασμός δεν ταιριάζουν', () {
      final db = _db();
      _tx(db, 'a', 'Σούπερ μάρκετ', 30.20, '2026-10-31');
      _tx(db, 'b', 'Σούπερ μάρκετ', 30.10, '2026-10-20');
      _tx(db, 'c', 'Σούπερ μάρκετ', 30.10, '2026-10-31')['accountId'] = 'alt';
      expect(_item(BankImport(db, parseStatement(_lines())), 'GALAXIAS').ask, BankAsk.none);
    });

    test('μία κίνηση της εφαρμογής ταιριάζει με μία μόνο της τράπεζας, την πιο κοντινή', () {
      final db = _db();
      _tx(db, 't1', 'Έξοδοι', 5, '2026-11-05');
      final b = BankImport(db, parseStatement(_lines([('03/11/2026', '03/11/2026', '040', 'ALFA', -5), ('05/11/2026', '05/11/2026', '040', 'VITA', -5)])));
      expect([for (final i in b.items) i.ask], [BankAsk.category, BankAsk.duplicate]);
    });

    test('το ίδιο PDF δεύτερη φορά: δεν ξαναμπαίνει τίποτα', () {
      final db = _db(), b = BankImport(db, parseStatement(_lines()));
      _answerAll(b);
      b.apply();
      final n = db.transactions.length, bal = db.accBalanceAt(db.accById('eth')!)!.balance;
      final again = BankImport(Db(normalize(jsonDecode(jsonEncode(db.data)) as Map)), parseStatement(_lines()));
      expect(again.items.every((i) => i.known), isTrue);
      expect(again.apply().count, 0);
      expect((again.db.transactions.length, again.db.accBalanceAt(again.db.accById('eth')!)!.balance), (n, bal));
    });
  });

  group('πάγια', () {
    Db withRec(double amount, {bool variable = false, String note = 'Nova'}) {
      final db = _db();
      db.recurring.add({'id': 'r1', 'type': 'expense', 'amount': amount, 'categoryId': _cat(db, 'Τηλέφωνο & ίντερνετ'), 'note': note, 'day': 15, 'every': 1, 'from': '2026-11', 'until': '', 'total': null, 'person': '', 'method': '', 'active': true, 'skip': <dynamic>[], 'variable': variable});
      db.generateRecurring();
      return db;
    }

    test('το προγραμματισμένο του μήνα γίνεται πληρωμένο, δεν μπαίνει δεύτερο', () {
      final db = withRec(40), b = BankImport(db, parseStatement(_lines())), i = _item(b, 'NOVA');
      expect((i.act, i.ask), (BankAct.planned, BankAsk.none));
      _answerAll(b);
      b.apply();
      final t = db.transactions.where((t) => t['recurringId'] == 'r1' && strOf(t['date']).startsWith('2026-11')).single;
      expect((t['planned'], t['date'], t['amount'], t['accountId']), (false, '2026-11-20', 40.0, 'eth'));
      expect(db.generateRecurring(), 0);
    });

    test('με άλλο ποσό ρωτάει, εκτός αν το πάγιο έχει μεταβλητό ποσό', () {
      expect(_item(BankImport(withRec(37), parseStatement(_lines())), 'NOVA').ask, BankAsk.planned);
      expect(_item(BankImport(withRec(37, variable: true), parseStatement(_lines())), 'NOVA').ask, BankAsk.none);
      final b = BankImport(withRec(37), parseStatement(_lines())), i = _item(b, 'NOVA');
      b.no(i);
      expect((i.act, i.ask, i.existing), (BankAct.add, BankAsk.none, null));
    });

    test('καινούργιο που έρχεται κάθε μήνα: προτείνει πάγιο και το φτιάχνει μόνο αν το πει ο χρήστης', () {
      for (final yes in [true, false]) {
        final db = _db(), b = BankImport(db, parseStatement(_lines()));
        expect((_item(b, 'NOVA').recHint, _item(b, 'GALAXIAS').recHint), (true, false));
        _item(b, 'NOVA').makeRec = yes;
        _answerAll(b);
        b.apply();
        expect(db.recurring.length, yes ? 1 : 0);
      }
    });

    test('ίδια πληρωμή και τον προηγούμενο μήνα: προτείνει πάγιο', () {
      final db = _db(), b = BankImport(db, parseStatement(_lines()));
      _answerAll(b);
      b.apply();
      expect(_item(BankImport(db, parseStatement(_lines([('10/12/2026', '09/12/2026', '040', 'AGNOSTO MAGAZI', -21)]))), 'AGNOSTO').recHint, isTrue);
    });
  });

  test('πέρασμα: υπόλοιπο όπως της τράπεζας, μετρητά, σύνολα χωρίς μεταφορές, και πλήρης αναίρεση', () {
    final db = _db(), b = BankImport(db, parseStatement(_lines()));
    final before = jsonEncode(db.data);
    b.setTransfer(_item(b, 'ΔΟΚΙΜΑΣΤΙΚΟΣ'), 'alt');
    _answerAll(b);
    b.setBalance = false; // το υπόλοιπο πρέπει να βγαίνει και μόνο από τις κινήσεις
    final r = b.apply();
    expect(r.count, _rows.length);
    double bal(String id) => db.accBalanceAt(db.accById(id)!)!.balance;
    expect((bal('eth'), bal('cash'), bal('alt')), (1524.41, 580.0, -700.0));
    expect(db.sum(db.transactions.where((t) => t['type'] == 'income')), 16.5);
    expect(db.sum(db.transactions.where((t) => t['type'] == 'expense')), 112.09);
    r.undo();
    expect(jsonEncode(db.data), before);
  });

  test('σούπερ μάρκετ: η κατηγορία μία, το κατάστημα στη σημείωση', () {
    final db = _db();
    const shops = {'GALAXIAS 12': 'Γαλαξίας', 'AB VASILOPOULOS': 'ΑΒ Βασιλόπουλος', 'ΑΒ ΒΑΣΙΛΟΠΟΥΛΟΣ': 'ΑΒ Βασιλόπουλος', 'AB 0123 ATHINA': 'ΑΒ Βασιλόπουλος', 'SKLAVENITIS': 'Σκλαβενίτης', 'ΣΚΛΑΒΕΝΙΤΗΣ': 'Σκλαβενίτης'};
    final b = BankImport(db, parseStatement(_lines([
      for (final s in shops.keys) ('04/12/2026', '04/12/2026', '040', s, -5),
      ('04/12/2026', '04/12/2026', '013', 'KRITIKOS NIKOLAOS', -7),
    ])));
    for (final MapEntry(:key, :value) in shops.entries) {
      final i = _item(b, key);
      expect((i.cat, i.ask, i.note), (_cat(db, 'Σούπερ μάρκετ'), BankAsk.none, value));
    }
    expect((_item(b, 'KRITIKOS').ask, _item(b, 'KRITIKOS').note), (BankAsk.category, 'KRITIKOS NIKOLAOS')); // άτομο, όχι κατάστημα
    b.apply();
    expect({for (final t in db.transactions) if (t['categoryId'] == _cat(db, 'Σούπερ μάρκετ')) t['note']}, {'Γαλαξίας', 'ΑΒ Βασιλόπουλος', 'Σκλαβενίτης'});
  });

  test('κάθε κατηγορία κρατά στη σημείωση το πού, χωρίς να πειράζει όσα έγραψε ο χρήστης', () {
    final db = _db();
    final empty = _tx(db, 'e', 'Έξοδοι', 20, '2026-12-04'), mine = _tx(db, 'm', 'Έξοδοι', 33, '2026-12-04', note: 'με τα παιδιά');
    final b = BankImport(db, parseStatement(_lines([
      ('04/12/2026', '04/12/2026', '040', 'TAVERNA DOKIMI', -20),
      ('04/12/2026', '04/12/2026', '040', 'KAFE DOKIMI', -33),
      ('05/12/2026', '05/12/2026', '040', 'SHELL 123', -45),
      ('05/12/2026', '05/12/2026', '040', 'AGNOSTO MAGAZI', -6),
    ])));
    for (final i in b.items) {
      if (i.ask == BankAsk.duplicate) { b.yes(i); } else if (i.ask == BankAsk.category) { b.setCategory(i, _cat(db, 'Έξοδοι')); }
    }
    b.apply();
    expect((empty['note'], mine['note']), ('TAVERNA DOKIMI', 'με τα παιδιά'));
    expect({for (final t in db.transactions) t['note']}, containsAll(['Shell', 'AGNOSTO MAGAZI']));
  });

  test('επιστροφή από φίλο: όχι έσοδο, το έξοδο μικραίνει, το υπόλοιπο μένει σωστό', () {
    final db = _db();
    final old = _tx(db, 'old', 'Έξοδοι', 50, '2026-10-25', note: 'ταβέρνα');
    var b = BankImport(db, parseStatement(_lines()));
    final p = _item(b, 'DOKIMIS'), a = _item(b, 'PARADEIGMA'), shop = _item(b, 'GALAXIAS');
    expect((b.canRefund(p), b.canRefund(shop)), (true, false));
    b..setRefund(p)..setRefund(a);
    p.target = b.refundTargets(p).firstWhere((x) => x.target == shop).target;
    a.target = b.refundTargets(a).firstWhere((x) => x.target == old).target;
    // δεν χωράει επιστροφή μεγαλύτερη από όσα μένουν
    expect(b.refundTargets(a).firstWhere((x) => x.target == shop).left, 21.10);
    _answerAll(b);
    b.setBalance = false;
    b.apply();
    final t = db.transactions.singleWhere((t) => t['bankKey'] == 'γαλαξιασ');
    expect((t['amount'], db.paidOf(t), old['amount'], db.paidOf(old)), (21.10, 30.10, 42.5, 50.0));
    expect(db.transactions.where((t) => t['type'] == 'income' && numOf(t['amount']) < 100), isEmpty);
    expect(db.accBalanceAt(db.accById('eth')!)!.balance, 1524.41);
    // αλλαγή του εξόδου από τη φόρμα: η επιστροφή δεν χάνεται
    db.saveTx(TxDraft.of(t, db.paidOf(t))..amountStr = '40');
    final edited = db.transactions.singleWhere((x) => x['id'] == t['id']);
    expect((edited['amount'], db.paidOf(edited)), (31.0, 40.0));
    // ίδιο PDF ξανά, και ο ίδιος φίλος τον επόμενο μήνα
    b = BankImport(db, parseStatement(_lines()));
    expect((_item(b, 'DOKIMIS').known, _item(b, 'PARADEIGMA').known), (true, true));
    b = BankImport(db, parseStatement(_lines([('04/12/2026', '04/12/2026', '013', 'DOKIMIS PETROS', 6)])));
    expect((b.items.single.act, b.items.single.ask), (BankAct.refund, BankAsk.none));
  });

  test('επιστροφή χωρίς λογαριασμό στην εφαρμογή: δεν αφαιρείται δεύτερη φορά', () {
    final db = _db(), st = parseStatement(_lines());
    for (var k = 0; k < 2; k++) {
      final b = BankImport(db, st, account: ''), p = _item(b, 'DOKIMIS');
      if (!p.known) { b.setRefund(p); p.target = _item(b, 'GALAXIAS'); }
      b.apply();
    }
    expect(db.transactions.singleWhere((t) => t['bankKey'] == 'γαλαξιασ')['amount'], 21.10);
  });

  test('ανάληψη χωρίς λογαριασμό μετρητών: φτιάχνεται, και το έξοδο με μετρητά τα μειώνει', () {
    final db = _db()..accounts.removeWhere((a) => a['kind'] == 'cash');
    final b = BankImport(db, parseStatement(_lines()));
    _answerAll(b);
    b.apply();
    final cash = db.cashAccounts().single;
    expect((db.accBalanceAt(cash)!.balance, db.accBalanceAt(db.accById('eth')!)!.balance), (80.0, 1524.41));
    db.saveTx(TxDraft(type: 'expense')..amountStr = '30'..categoryId = _cat(db, 'Διάφορα')..date = '2026-12-01'..accountId = strOf(cash['id']));
    expect(db.accBalanceAt(cash)!.balance, 50);
    // την επόμενη φορά μπαίνουν στα ίδια μετρητά
    BankImport(db, parseStatement(_lines([('05/12/2026', '05/12/2026', '020', 'ΑΤΜ XX000000', -20)]))).apply();
    expect(db.accBalanceAt(db.cashAccounts().single)!.balance, 70);
  });

  test('μετρητά που μετρήθηκαν μετά την ανάληψη: το υπόλοιπό τους δεν αλλάζει, και το λέει', () {
    final db = _db();
    (db.accById('cash')!['history'] as List).add(<String, dynamic>{'date': '2026-12-01', 'balance': 35});
    final b = BankImport(db, parseStatement(_lines()));
    expect(b.balanceSetAfter(_item(b, 'ΑΝΑΛΗΨΗ')), '2026-12-01');
    b.apply();
    expect(db.accBalanceAt(db.accById('cash')!)!.balance, 35);
  });

  test('η άλλη πλευρά της μεταφοράς αναγνωρίζεται στο PDF της άλλης τράπεζας', () {
    final db = _db(), b = BankImport(db, parseStatement(_lines()));
    b.setTransfer(_item(b, 'ΔΟΚΙΜΑΣΤΙΚΟΣ'), 'alt');
    _answerAll(b);
    b.apply();
    final other = parseStatement([for (final l in _lines([('12/11/2026', '12/11/2026', '022', 'ENTOLH 700XXCCCC33', -1200)], 2000)) l.replaceAll('1234', '9999')]);
    expect(BankImport(db, other, account: 'alt').items.single.ask, BankAsk.duplicate);
  });

  test('ό,τι δεν απαντήθηκε μένει έξω· νέος λογαριασμός ξεκινά με το αρχικό υπόλοιπο', () {
    final db = Db(normalize(defaultData())), b = BankImport(db, parseStatement(_lines()));
    expect(b.acc, '');
    b.setAcc(newBankAcc);
    final open = b.open.length;
    expect(b.apply().count, _rows.length - open);
    final a = db.accounts.singleWhere((a) => a['bank'] == 'Εθνική');
    expect(db.accBalanceAt(a)!.balance, 1524.41);
    expect(BankImport(db, parseStatement(_lines())).acc, a['id']);
  });

  test('ενοίκιο: αναγνωρίζει τον ενοικιαστή και μετράει μόνο το μερίδιό μας', () {
    final db = _db();
    db.tenants.add({'id': 'te', 'name': 'Πέτρος Δοκίμης', 'property': '', 'rents': [<String, dynamic>{'from': '2026-01', 'amount': 9}], 'opening': 0, 'start': '2026-01', 'end': '', 'dueDay': 1, 'note': '', 'active': true, 'share': 50});
    final b = BankImport(db, parseStatement(_lines()));
    expect((_item(b, 'DOKIMIS').tenantId, _item(b, 'DOKIMIS').ask), ('te', BankAsk.none));
    _answerAll(b);
    b.apply();
    expect(db.tenantMonthStatus(db.tenants.single, '2026-11').cls, 'ok');
    expect(db.transactions.singleWhere((t) => t['tenantId'] == 'te')['amount'], 4.5);
  });

  for (final (name, size) in [('κινητό', const Size(400, 860)), ('υπολογιστής', const Size(1280, 900))]) {
    testWidgets('οθόνη, $name: ερωτήσεις, απάντηση για όλες, πέρασμα, αναίρεση', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final dir = Directory.systemTemp.createTempSync('hf-bank-');
      addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
      final app = AppState(Storage.at(dir.path));
      await t.runAsync(() async { await app.init(timers: false); await app.replaceData(_db().data, 'δοκιμή'); });
      _tx(app.db!, 't1', 'Σούπερ μάρκετ', 30.10, '2026-10-30', note: 'ψώνια');
      app.go('list');
      await t.pumpWidget(HomeFlowApp(app: app));
      await t.pump(const Duration(seconds: 4));
      expect(find.textContaining('Από PDF τράπεζας'), findsOneWidget);

      final b = BankImport(app.db!, parseStatement(_lines()));
      showBankImport(app.navKey.currentContext!, app, b);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f.first);
        await t.pump();
        await t.tap(f.first);
        await t.pump(const Duration(milliseconds: 600));
      }
      await tap(find.text('Ναι, είναι η ίδια'));
      expect(_item(b, 'GALAXIAS').act, BankAct.same);
      await tap(find.descendant(of: find.byKey(ValueKey(_item(b, 'DOKIMIS').ref)), matching: find.textContaining('Μου τα επέστρεψαν')));
      await tap(find.text('Ναι, όλες'));
      expect((_item(b, 'PARADEIGMA').ask, _item(b, 'PARADEIGMA').act), (BankAsk.none, BankAct.refund));
      await tap(find.text('Για ποιο έξοδο ήταν;'));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.textContaining('Γαλαξίας').last);
      await t.pump(const Duration(seconds: 1));
      expect(_item(b, 'DOKIMIS').target, _item(b, 'GALAXIAS'));
      expect(find.textContaining('αφαιρείται από: Γαλαξίας'), findsOneWidget);
      final left = b.open.length;
      expect(find.text('Μένουν $left ερωτήσεις'), findsOneWidget);
      await t.tap(find.textContaining('Πέρασμα'));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Πέρασμα των υπολοίπων'));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1)); // να κλείσουν και τα δύο παράθυρα
      expect(find.byType(BankImportView), findsNothing);
      expect(app.db!.transactions.length, greaterThan(1));
      await t.tap(find.text('Αναίρεση'));
      await t.pump(const Duration(seconds: 1));
      expect(app.db!.transactions.map((x) => x['id']), ['t1']);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 10));
    });
  }
}
