// Φάση 2: κινήσεις, φίλτρα, αναζήτηση, πάγια, υπενθυμίσεις.
// Σύγκριση με το παλιό HomeFlow (expected.json από node tool/parity/oracle.js) και έλεγχοι της φόρμας.
// Μόνο ψεύτικα δεδομένα δοκιμής.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/tx.dart';

import 'parity/wording.dart';

void main() {
  final fixtureText = File('test/parity/fixture.json').readAsStringSync();
  final exp = reword(jsonDecode(File('test/parity/expected.json').readAsStringSync())) as Map<String, dynamic>;
  late Db db;
  final y = 2026;

  setUpAll(() => clock = () => DateTime(2026, 12, 12, 12));
  setUp(() {
    db = Db(normalize(jsonDecode(fixtureText) as Map));
    db.generateRecurring();
  });

  group('ίδια με το παλιό', () {
    test('φίλτρα της σελίδας «Κινήσεις»', () {
      final fs = [
        ListFilter()..year = y, ListFilter()..year = y..month = 12..type = 'expense', ListFilter()..year = 0..q = 'λαϊκή',
        ListFilter()..year = 0..type = 'income', ListFilter()..year = y - 1..q = '50', ListFilter()..year = 0..cat = 'x_rent',
      ];
      for (var i = 0; i < fs.length; i++) {
        final ids = db.filteredList(fs[i]).map((t) => t['id']).toList();
        // οι κινήσεις των παγίων έχουν τυχαία id: συγκρίνουμε μόνο πλήθος και σειρά των υπόλοιπων
        final expIds = (exp['lists'][i] as List);
        expect(ids.length, expIds.length, reason: 'φίλτρο $i');
        expect(ids.where((x) => !'$x'.startsWith('m')).where((x) => expIds.contains(x)).toList(), expIds.where((x) => ids.contains(x)).toList(), reason: 'φίλτρο $i');
      }
    });

    test('αναζήτηση (κινήσεις, ενοικιαστές, κατηγορίες…)', () {
      const skipG = ['Σελίδες και ενέργειες', 'Βοήθεια', 'Γρήγορα'];
      for (final e in exp['search'] as List) {
        final got = db.searchAll(e[0] as String).where((r) => !skipG.contains(r.group)).map((r) => '${r.group} | ${r.title}').toList();
        expect(got, e[1], reason: 'αναζήτηση «${e[0]}»');
      }
    });

    test('συχνές κατηγορίες και σημειώσεις', () {
      expect(db.usageCount('expense'), exp['usage']['expense']);
      expect(db.usageCount('income'), exp['usage']['income']);
      expect(db.formCats('expense', '').map((c) => c['id']).toList(), exp['catOrder'][0]);
      expect(db.formCats('income', '').map((c) => c['id']).toList(), exp['catOrder'][1]);
      for (final c in db.categories) { expect(db.frequentNotes(strOf(c['id'])), exp['notes'][c['id']], reason: '${c['name']}'); }
    });

    test('ενοίκιο για πολλούς μήνες', () {
      for (final e in exp['covers'] as List) {
        final f = TxDraft(type: 'income')..tenantId = e[0] as String..categoryId = db.rentCatId()..date = e[2] as String;
        final got = db.coverOptions(f, numOf(e[1]))?.map((o) => {'k': o.k, 'label': o.label}).toList();
        expect(got, e[3], reason: '$e');
      }
    });

    test('πάγια: συχνότητα, επόμενο, σύνολα', () {
      for (final e in exp['rec'] as List) {
        final r = db.recurring.firstWhere((x) => x['id'] == e['id']);
        expect(db.freqText(r), e['freq']);
        expect(db.nextDue(r), e['next']);
        expect(db.recEnded(r), e['ended']);
      }
      expect([db.recMonthly('expense'), db.recMonthly('income')], exp['recMonthly']);
      expect(db.payAccounts().map((a) => a['id']).toList(), exp['payAccounts']);
    });

    test('αναζήτηση χωρίς τόνους και ελληνικά ↔ λατινικά', () {
      for (final e in exp['norm'] as List) {
        expect(normS(e[0]), e[1]);
        expect(skel(e[0]), e[2]);
      }
    });
  });

  group('φόρμα κίνησης', () {
    test('νέο έξοδο, με αναίρεση', () {
      final n = db.transactions.length;
      final f = TxDraft(type: 'expense')..amountStr = '50+12,5'..categoryId = db.activeCats('expense').first['id'] as String..note = 'δοκιμή';
      expect(db.checkTx(f), isNull);
      final s = db.saveTx(f);
      expect(db.transactions.length, n + 1);
      expect(s.rec['amount'], 62.5);
      expect(s.rec['date'], '2026-12-12');
      expect(s.rec['planned'], false);
      db.undoNewTx(s);
      expect(db.transactions.length, n);
    });

    test('λάθη: ποσό, κατηγορία, ημερομηνία', () {
      expect(db.checkTx(TxDraft(type: 'expense')), contains('ποσό'));
      expect(db.checkTx(TxDraft(type: 'expense')..amountStr = 'abc'), contains('ποσό'));
      expect(db.checkTx(TxDraft(type: 'expense')..amountStr = '5'), contains('κατηγορία'));
      expect(db.checkTx(TxDraft(type: 'expense')..amountStr = '5'..categoryId = 'x'..date = '2026-1'), contains('ημερομηνία'));
    });

    test('αλλαγή κίνησης κρατάει id, created και συνημμένα', () {
      final t = db.transactions.firstWhere((x) => x['planned'] != true && x['type'] == 'expense');
      final before = Map<String, dynamic>.of(t);
      t['attachments'] = [{'name': 'a.pdf'}];
      final f = TxDraft.of(t, db.paidOf(t))..amountStr = '99';
      final s = db.saveTx(f);
      final now2 = db.transactions.firstWhere((x) => x['id'] == before['id']);
      expect(now2['amount'], 99);
      expect(now2['created'], before['created']);
      expect(now2['attachments'], isNotEmpty);
      db.undoEditTx(s);
      expect(db.transactions.firstWhere((x) => x['id'] == before['id'])['amount'], t['amount']);
    });

    test('ενοίκιο με συνιδιοκτησία 50%: στα έσοδα μπαίνει το μισό', () {
      final f = TxDraft(type: 'income')..amountStr = '400'..categoryId = db.rentCatId()..tenantId = 'ten_b';
      final s = db.saveTx(f);
      expect(s.rec['amount'], 200);
      expect(s.rec['rentAmount'], 400);
      expect(s.rec['tenantId'], 'ten_b');
    });

    test('«κάθε μήνα» φτιάχνει πάγιο και τις προγραμματισμένες του', () {
      final r0 = db.recurring.length;
      final f = TxDraft(type: 'expense')..amountStr = '30'..categoryId = db.activeCats('expense').first['id'] as String..makeRecurring = true;
      final s = db.saveTx(f);
      expect(db.recurring.length, r0 + 1);
      expect(s.rec['recurringId'], s.newRec!['id']);
      expect(db.transactions.where((t) => t['recurringId'] == s.newRec!['id'] && t['planned'] == true), isNotEmpty); // ο επόμενος μήνας
      db.undoNewTx(s);
      expect(db.recurring.length, r0);
      expect(db.transactions.where((t) => t['recurringId'] == s.newRec!['id']), isEmpty);
    });

    test('διαγραφή κίνησης πάγιου: να μην ξαναφτιαχτεί αυτόν τον μήνα', () {
      final t = db.transactions.firstWhere((x) => truthy(x['recurringId']) && x['planned'] == true);
      final r = db.recurring.firstWhere((x) => x['id'] == t['recurringId']);
      final d = db.deleteTx(strOf(t['id']))!;
      expect(r['skip'], contains(strOf(t['date']).substring(0, 7)));
      expect(db.generateRecurring(), 0);
      db.undoDelete(d);
      expect(r['skip'], isNot(contains(strOf(t['date']).substring(0, 7))));
    });

    test('ο λογαριασμός της κατηγορίας προτείνεται την επόμενη φορά', () {
      final cat = db.activeCats('expense').first['id'] as String;
      db.saveTx(TxDraft(type: 'expense')..amountStr = '5'..categoryId = cat..accountId = 'a3');
      expect(db.suggestAcc(cat), 'a3');
    });
  });

  group('πάγια και υπενθυμίσεις', () {
    test('νέο πάγιο με δόσεις, σταμάτημα, συνέχεια', () {
      final cat = db.activeCats('expense').first['id'] as String;
      final d = RecDraft(type: 'expense')..amountStr = '100'..categoryId = cat..from = '2026-11'..until = '2027-02'..totalStr = '4';
      expect(db.checkRec(d), isNull);
      final r = db.saveRec(d);
      expect(db.instNo(r, '2026-12'), 2);
      expect(db.recPending(r), greaterThan(0));
      db.stopRec(r);
      expect(db.recPending(r), 0);
      db.resumeRec(r);
      expect(r['from'], '2026-12');
      expect(db.recPending(r), greaterThan(0));
    });

    test('λάθη πάγιου', () {
      final cat = db.activeCats('expense').first['id'] as String;
      expect(db.checkRec(RecDraft(type: 'expense')..categoryId = cat), contains('ποσό'));
      expect(db.checkRec(RecDraft(type: 'expense')..amountStr = '5'..categoryId = cat..until = '2020-01'), contains('πριν'));
      expect(db.checkRec(RecDraft(type: 'expense')..amountStr = '5'..categoryId = cat..totalStr = '10'), contains('τελευταίας δόσης'));
    });

    test('δική μου υπενθύμιση: νέα, αλλαγή', () {
      expect(db.checkNote('', '2026-12-20', ''), isNotNull);
      expect(db.checkNote('Λογιστής', '2026-12-20', 'x'), contains('ποσό'));
      final n = db.saveNote(null, 'Λογιστής', '2026-12-20', '45,5');
      expect(n['amount'], 45.5);
      db.saveNote(strOf(n['id']), 'Λογιστής 2', '2026-12-21', '');
      final m = db.notes.firstWhere((x) => x['id'] == n['id']);
      expect(m['text'], 'Λογιστής 2');
      expect(m['amount'], isNull);
    });

    test('CSV για Excel', () {
      final csv = db.txCsv(db.filteredList(ListFilter()..year = y..month = 12));
      expect(csv.startsWith('﻿Ημερομηνία;Τύπος'), isTrue);
      expect(csv.split('\r\n').length, greaterThan(2));
    });
  });
}
