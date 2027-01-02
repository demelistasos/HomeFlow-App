// Φάση 4: χρήματα και λογαριασμοί, η χρονιά, ιστορικό, κλείσιμο μήνα, ασφάλειες.
// Σύγκριση με το παλιό HomeFlow (expected.json από node tool/parity/oracle.js): ίδιοι υπολογισμοί,
// και οι ίδιες ενέργειες (σενάριο) αφήνουν τα ίδια δεδομένα. Μόνο ψεύτικα δεδομένα δοκιμής.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/currency.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/phase3.dart';
import 'package:homeflow/data/phase4.dart';
import 'package:homeflow/data/tx.dart';

import 'phase3_test.dart' show canon;

import 'parity/wording.dart';

/// Αριθμοί με ανοχή στο τελευταίο ψηφίο (πράξεις με δολάρια)
void near(dynamic a, dynamic b, [String reason = '']) {
  if (a is num && b is num) {
    expect((a - b).abs() < 1e-6, isTrue, reason: '$reason: $a ≠ $b');
  } else {
    expect(a, b, reason: reason);
  }
}

/// Οι μεταφορές έχουν τυχαίο «pair»: γίνεται P1, P2… με τη σειρά που εμφανίζονται
dynamic pairs(dynamic x) {
  final map = <String, String>{};
  dynamic w(dynamic v) => v is List
      ? v.map(w).toList()
      : v is Map
          ? {for (final e in v.entries) e.key: e.key == "pair" && e.value is String ? map.putIfAbsent(e.value as String, () => "P${map.length + 1}") : w(e.value)}
          : v;
  return w(x);
}

void main() {
  final fixtureText = File('test/parity/fixture.json').readAsStringSync();
  final exp = reword(jsonDecode(File('test/parity/expected.json').readAsStringSync())) as Map<String, dynamic>;
  final p4 = exp['p4'] as Map<String, dynamic>;
  late Db db;
  const y = 2026;

  setUpAll(() => clock = () => DateTime(2026, 12, 12, 12));
  setUp(() {
    db = Db(normalize(jsonDecode(fixtureText) as Map));
    db.generateRecurring();
  });

  group('ίδια με το παλιό', () {
    test('χρήματα: σύνολα, γράφημα, ανά τράπεζα, ομάδες, πίτα', () {
      final dates = <String?>[null, '$y-01-01', '2026-06-30', '2025-12-31'];
      for (var i = 0; i < dates.length; i++) {
        final t = db.moneyTotals(dates[i]), w = p4['totals'][i];
        near(t.eur, w['EUR'], 'EUR $i');
        near(t.usd, w['USD'], 'USD $i');
        near(t.all, w['all'], 'all $i');
      }
      final ch = db.moneyChartPts(), wch = p4['chart'] as List;
      expect(ch.length, wch.length);
      for (var i = 0; i < ch.length; i++) {
        expect(ch[i].s, wch[i]['s']);
        near(ch[i].v, wch[i]['v'], ch[i].s);
      }
      final bb = db.byBank(), wbb = p4['byBank'] as List;
      expect([for (final e in bb) e.key], [for (final e in wbb) e[0]]);
      for (var i = 0; i < bb.length; i++) { near(bb[i].value, wbb[i][1], bb[i].key); }
      for (final w in p4['diff'] as List) {
        final d = db.accDiff(db.accById(w[0] as String)!);
        near(d.diff, w[1], '${w[0]}');
        expect(d.prev?['date'], w[2]);
      }
      for (final w in p4['groups'] as List) { expect([for (final a in db.accountsOfKind(w[0] as String)) a['id']], w[1], reason: '${w[0]}'); }
      final pie = db.assetPie();
      expect([for (final p in pie.parts) p.k], [for (final p in p4['pie']['parts'] as List) p['k']]);
      for (var i = 0; i < pie.parts.length; i++) { near(pie.parts[i].v, p4['pie']['parts'][i]['v']); }
      near(pie.foreign['USD'] ?? 0, p4['pie']['usd']);
      expect([for (final a in db.zeroAccounts()) a['id']], p4['zero']);
      expect([for (final a in db.cashAccounts()) a['id']], p4['cash']);
    });

    test('λογαριασμός: επένδυσα/κέρδος, πορεία, διαφορά υπολοίπου', () {
      for (final w in p4['invest'] as List) {
        final st = db.accInvestStats(db.accById(w[0] as String)!), ws = w[1];
        if (ws == null) { expect(st, isNull); continue; }
        expect(st!.from, ws['from']);
        near(st.put, ws['put']);
        near(st.now, ws['now']);
        near(st.gain, ws['gain']);
        near(st.pct, ws['pct']);
      }
      for (final w in p4['accChart'] as List) {
        final pts = db.accChartPts(db.accById(w[0] as String)!);
        expect([for (final p in pts) {'d': p.d, 'v': p.v}], w[1], reason: '${w[0]}');
      }
      // «Αύξηση 99,50 € (+1,60%) από την προηγούμενη φορά.»
      final a1 = db.accById('a1')!;
      String hint(String v) {
        final r = db.balDiff(a1, parseAmount(v));
        if (r == null) return '';
        if (r.d.abs() < 0.005) return 'Ίδιο με πριν.';
        final pct = r.pct != null ? ' (${r.d > 0 ? '+' : '−'}${numFmt(r.pct!.abs())}%)' : '';
        return '${r.d > 0 ? 'Αύξηση' : 'Μείωση'} ${money(r.d.abs(), 'EUR')}$pct από την προηγούμενη φορά.';
      }
      expect([for (final v in ['6200.5', '6300', '6000', 'x']) hint(v)], p4['balDiff']);
    });

    test('ασφάλειες: σύνολο, κατηγορία, επόμενη πληρωμή', () {
      expect(db.polYearly(), p4['pol']['yearly']);
      expect([for (final k in polKinds) [k.$1, db.polDefaultCat(k.$1)]], p4['pol']['cats']);
      final cases = [('2026-01-31', 1), ('2026-01-31', 12), ('2024-02-29', 12), ('2026-08-31', 6), ('2026-11-30', 3), ('', 12), ('2026-12-15', 0)];
      expect([for (final c in cases) db.nextPolDate({'next': c.$1, 'every': c.$2})], p4['pol']['next']);
    });

    test('η χρονιά: ανά άτομο, ανασκόπηση, προβλέψεις', () {
      for (var k = 0; k < 2; k++) {
        final rows = db.personYearRows(y - 1 + k), w = p4['people'][k] as List;
        expect(rows.length, w.length);
        for (var i = 0; i < rows.length; i++) {
          expect(rows[i].who, w[i]['who']);
          near(rows[i].inc, w[i]['inc']);
          near(rows[i].exp, w[i]['exp']);
          expect([for (final e in rows[i].top) e.key], [for (final e in w[i]['top'] as List) e[0]]);
          for (var j = 0; j < rows[i].top.length; j++) { near(rows[i].top[j].value, w[i]['top'][j][1]); }
        }
        final r = db.yearReview(y - 1 + k), wr = p4['review'][k];
        for (final (a, b, n) in [(r.tI, wr['tI'], 'tI'), (r.tE, wr['tE'], 'tE'), (r.lastE, wr['lastE'], 'lastE'), (r.rentC, wr['rentC'], 'rentC'), (r.rentX, wr['rentX'], 'rentX'), (r.m0, wr['m0'], 'm0'), (r.m1, wr['m1'], 'm1')]) {
          near(a, b, '$n ${y - 1 + k}');
        }
        expect(r.upto, wr['upto']);
        expect(r.monthsN, wr['n']);
        expect(r.maxM == null ? null : {'i': r.maxM!.i, 'v': r.maxM!.v}, wr['maxM']);
        expect(r.minM == null ? null : {'i': r.minM!.i, 'v': r.minM!.v}, wr['minM']);
        expect([for (final c in r.top) {'id': c.id, 'v': c.v}], wr['top']);
        expect([for (final t in r.big) t['id']], wr['big']);
        expect([for (final s in db.budgetSuggestions(y - 1 + k)) [s.c['id'], s.v, jsRound(s.v / 10) * 10]], p4['budget'][k]);
      }
    });

    test('ιστορικό και κλείσιμο μήνα', () {
      expect([for (final r in db.historyRows()) {'y': r.y, 'e': r.e, 'i': r.i, 'src': r.src}], p4['history']);
      final ms = ['2026-11', '2026-10', '2026-03', '2025-12'];
      for (var i = 0; i < ms.length; i++) {
        final x = db.closeSummary(ms[i]), w = p4['close'][i];
        expect({'tI': x.tI, 'tE': x.tE, 'bal': x.bal, 'pE': x.pE, 'top': [for (final t in x.top) {'id': t.id, 'v': t.v}], 'unpaid': [for (final u in x.unpaid) [u.t['id'], u.st.due, u.st.paid]]}, w, reason: ms[i]);
      }
      expect([for (final s in ['2024-12', '2025-01', '2026-11']) db.hasDataUpTo(s)], p4['hasData']);
      for (final w in p4['rate'] as List) {
        final d = Db(normalize(jsonDecode(fixtureText) as Map));
        final err = d.setRate(w[0] as String);
        expect(err == null ? d.settings['usdPerEur'] : null, w[1], reason: '${w[0]}');
      }
    });

    test('σενάριο: ίδιες ενέργειες, ίδια δεδομένα', () {
      final errs = <String>[];
      void e(String? x) => errs.add(x ?? '');
      final a1 = db.accById('a1')!, a3 = db.accById('a3')!;
      e(db.saveBal(a1, 'xx', '2026-12-10').error);
      e(db.saveBal(a1, '6.350,25', '2026-12-10').error);
      e(db.saveBal(a1, '6400', '2026-11-01').error);
      e(db.saveBal(a3, '250', '2026-13-01').error);
      AccDraft acc(String bank, String name, String owner, String cur, String kind, String amt, String mat, [String? id]) => AccDraft()
        ..id = id
        ..bank = bank
        ..name = name
        ..owner = owner
        ..currency = cur
        ..kind = kind
        ..amountStr = amt
        ..maturity = mat;
      e(db.saveAcc(acc('', '', '', 'EUR', 'current', '', '')));
      e(db.saveAcc(acc('Τράπεζα Δ', 'Μισθοδοσία', 'Μητέρα', 'EUR', 'current', '1500,50', '')));
      e(db.saveAcc(acc('Τράπεζα Δ', 'Κουμπαράς', '', 'EUR', 'deposit', '', '2027-03-01')));
      e(db.saveAcc(acc('', 'Χ', '', 'USD', 'stocks', 'abc', '')));
      e(db.saveAcc(acc('Τράπεζα Β', r'Προθεσμιακή $', 'Μητέρα', 'USD', 'funds', '', '2027-01-01', 'a2')));
      String mv(String id, String k, String amt, String date, String text, String to) => db.saveAccMove(AccMoveDraft(id, k)
            ..amountStr = amt
            ..date = date
            ..text = text
            ..to = to).error ?? '';
      e(mv('a1', 'in', '0', '2026-12-05', '', ''));
      e(mv('a1', 'in', '200', '2026-12-05', 'κατάθεση μετρητών', ''));
      e(mv('a1', 'out', '50+20', '2026-12-06', '', ''));
      e(mv('a1', 'transfer', '100', '2026-12-07', '', ''));
      e(mv('a1', 'transfer', '100', '2026-12-07', 'ATM', 'a3'));
      e(mv('a1', 'transfer', '30', '2026-12-08', '', 'a3'));
      e(mv('a3', 'out', '15', 'bad', '', ''));
      db.deleteAccMove(listOf(a1['moves']).firstWhere((m) => numOf(m['amount']) == -30));
      db.deleteAccMove(listOf(a1['moves']).firstWhere((m) => numOf(m['amount']) == -70));
      db.deleteAccHist(a1, 0);
      db.newCashAccount();
      e(db.saveAcc(acc('Τράπεζα Ε', 'Άδειος', '', 'EUR', 'current', '0', '')));
      db.closeZeroAccounts();
      // ασφάλειες
      PolDraft pol(String pk, int every, String name, String what, String co, String num, String amt, String next, String cat, [String? id]) => PolDraft()
        ..id = id
        ..pk = pk
        ..every = every
        ..name = name
        ..what = what
        ..company = co
        ..number = num
        ..amountStr = amt
        ..next = next
        ..cat = cat;
      e(db.savePol(pol('home', 12, '', '', '', '', '', '', '')));
      e(db.savePol(pol('home', 12, 'Ασφάλεια σπιτιού', 'Σπίτι', '', '', 'abc', '', '')));
      e(db.savePol(pol('home', 6, 'Ασφάλεια σπιτιού', 'Σπίτι', 'Εταιρεία', '77', '180,40', '2027-01-31', '')));
      e(db.savePol(pol('fee', 12, 'Τέλη κυκλοφορίας', '', '', '', '', '', 'x_car')));
      e(db.savePol(pol('car', 12, 'Ασφάλεια αυτοκινήτου', 'Αυτοκίνητο Α', 'Άλλη', '123', '310', '2027-01-01', 'x_ins', 'pl1')));
      final pl1 = db.polById('pl1')!;
      e(db.payPol(pl1, amountStr: '', date: '2026-12-12', addExpense: true));
      e(db.payPol(pl1, amountStr: '315', date: '2026-12-12', addExpense: true));
      final home = db.policies.firstWhere((p) => p['name'] == 'Ασφάλεια σπιτιού');
      e(db.payPol(home, amountStr: '180,40', date: '2026-12-11', addExpense: true));
      e(db.payPol(home, amountStr: '180,40', date: '2026-12-11', addExpense: false));
      db.deletePol(db.policies.firstWhere((p) => p['name'] == 'Τέλη κυκλοφορίας'));
      db.applyBudgets(db.budgetSuggestions(y - 1));

      expect(errs, p4['errs']);
      final ids0 = {for (final x in exp['p3']['ids0'] as List) '$x'};
      final after = jsonDecode(jsonEncode({'accounts': db.accounts, 'policies': db.policies, 'transactions': db.transactions, 'categories': db.categories}));
      final a = canon(pairs(after), ids0) as Map, b = canon(pairs(p4['after']), ids0) as Map;
      for (final k in b.keys) { expect(a[k], b[k], reason: k as String); }
    });
  });

  test('κλείσιμο μήνα: μία φορά τον μήνα, και όχι αν είναι κλειστό', () {
    db.settings['closedMonth'] = '2026-09';
    final r = db.monthClose();
    expect(r.sum?.s, '2026-11');
    expect(r.more, 1); // ο Οκτώβριος είχε μείνει πίσω
    expect(db.settings['closedMonth'], '2026-11');
    expect(db.monthClose().sum, isNull);
    expect(db.monthClose(force: true).sum?.s, '2026-11');
    db.settings['monthClose'] = false;
    db.settings['closedMonth'] = '2026-01';
    expect(db.monthClose().sum, isNull);
  });

  test('νέο υπόλοιπο με ποσοστό', () {
    final a1 = db.accById('a1')!;
    final lb = db.lastBal(a1)!.balance;
    expect(db.balFromPct(a1, '3,5'), amtStr(round2(lb * 1.035)));
    expect(db.balFromPct(a1, 'x'), isNull);
  });

  test('αλλαγή είδους ασφάλειας: όνομα και κατηγορία', () {
    final d = db.polDraft(null);
    expect(d.cat, 'x_car');
    db.polKindChange(d, 'home');
    expect((d.name, d.cat), ('Ασφάλεια σπιτιού', 'x_ins'));
    d.name = 'Δική μου';
    d.every = 6;
    db.polKindChange(d, 'fee');
    expect((d.name, d.cat, d.every), ('Δική μου', 'x_car', 12));
  });
}
