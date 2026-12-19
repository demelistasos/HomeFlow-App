// Σύγκριση με το παλιό HomeFlow, πάνω στα ψεύτικα δεδομένα δοκιμής.
// Τα αναμενόμενα (test/parity/expected.json) τα βγάζει ο παλιός κώδικας: node tool/parity/oracle.js
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/reminders.dart';

import 'parity/wording.dart';

String strip(String s) => s.replaceAll(RegExp(r'<[^>]+>'), '');

void main() {
  final fixtureText = File('test/parity/fixture.json').readAsStringSync();
  final exp = reword(jsonDecode(File('test/parity/expected.json').readAsStringSync())) as Map<String, dynamic>;
  late Db db;

  setUpAll(() {
    clock = () => DateTime(2026, 12, 12, 12);
  });
  setUp(() {
    db = Db(normalize(jsonDecode(fixtureText) as Map));
  });

  test('ίδια ημερομηνία με το παλιό', () => expect(todayStr(), exp['today']));

  test('normalize: ίδια δεδομένα (εκτός από τα τυχαία id)', () {
    final a = jsonDecode(jsonEncode(db.data));
    expect(_noIds(a), _noIds(exp['normalized']));
  });

  test('πάγια: ίδιες προγραμματισμένες κινήσεις', () {
    final n = db.generateRecurring();
    expect(n, exp['added']);
    final gen = db.transactions.where((t) => t['source'] == 'recurring' && t['planned'] == true).map((t) => {
          'date': t['date'], 'type': t['type'], 'amount': t['amount'], 'categoryId': t['categoryId'], 'note': t['note'], 'recurringId': t['recurringId']}).toList();
    expect(jsonDecode(jsonEncode(gen)), exp['generated']);
  });

  group('με τα πάγια', () {
    setUp(() => db.generateRecurring());

    test('μήνες: έξοδα, έσοδα, προγραμματισμένα, ημερολόγιο, ενοίκια', () {
      final months = exp['months'] as Map<String, dynamic>;
      for (final entry in months.entries) {
        final y = int.parse(entry.key.substring(0, 4)), m = int.parse(entry.key.substring(5));
        final e = entry.value as Map<String, dynamic>;
        expect(db.sum(db.txIn(y, m, type: 'expense')), closeTo(_n(e['exp']), 0.001), reason: '${entry.key} έξοδα');
        expect(db.sum(db.txIn(y, m, type: 'income')), closeTo(_n(e['inc']), 0.001), reason: '${entry.key} έσοδα');
        expect(db.txIn(y, m, planned: true).length, e['planned'], reason: '${entry.key} προγραμματισμένα');
        final cal = db.calEvents(y, m).map((d, l) => MapEntry('$d', l.map((x) => {'icon': x.icon, 'text': x.text, 'amt': x.amt, 'cls': x.cls}).toList()));
        expect(_nums(cal), _nums(e['cal']), reason: '${entry.key} ημερολόγιο');
        final rent = {
          for (final t in db.tenants.where((t) => db.tenantActiveIn(t, entry.key)))
            t['id']: () { final st = db.tenantMonthStatus(t, entry.key); return {'due': st.due, 'paid': st.paid, 'cls': st.cls, 'text': st.text}; }()
        };
        expect(_nums(rent), _nums(e['rent']), reason: '${entry.key} ενοίκια');
      }
    });

    test('υπενθυμίσεις', () {
      final r = db.reminders().map((x) => {'sort': x.sort, 'cls': x.cls, 'icon': x.icon, 'text': strip(x.text), 'sub': strip(x.sub)}).toList();
      expect(_nums(r), _nums(exp['reminders']));
    });

    test('καρτέλες ενοικιαστών', () {
      for (final t in db.tenants) {
        final l = db.tenantLedger(t);
        final e = (exp['tenants'] as Map)[t['id']] as Map;
        expect(l.balance, closeTo(_n(e['balance']), 0.001), reason: '${t['id']} υπόλοιπο');
        expect(_nums(l.rows.map((r) => {'s': r.s, 'due': r.due, 'paid': r.paid, 'bal': r.bal}).toList()), _nums(e['rows']), reason: '${t['id']} γραμμές');
      }
    });

    test('υπόλοιπα λογαριασμών', () {
      for (final a in db.accounts) {
        final b = db.accBalanceAt(a);
        expect(b == null ? null : _nums({'date': b.date, 'balance': b.balance}), _nums((exp['accounts'] as Map)[a['id']]), reason: '${a['id']}');
      }
    });

    test('χρονιές και σύγκριση με πέρσι', () {
      for (final e in (exp['years'] as Map).entries) {
        final y = int.parse(e.key);
        final a = db.yearAgg(y);
        final v = e.value as Map;
        expect(_nums(a.mExp.map(round2).toList()), _nums(v['mExp']));
        expect(_nums(a.mInc.map(round2).toList()), _nums(v['mInc']));
        expect(_nums(a.mExpNoExtra.map(round2).toList()), _nums(v['mExpNoExtra']));
        expect(_nums(db.monthlyExpensesFor(y)), _nums(v['monthly']), reason: 'monthlyExpensesFor $y');
      }
      for (final e in (exp['categoryYear'] as Map).entries) {
        final v = e.value as Map;
        expect(_nums(db.categoryYearTotal(e.key, 2025)), _nums(v['last']), reason: e.key);
        expect(_nums(db.catLastYearAvg(e.key, 2026)), _nums(v['avg']), reason: e.key);
      }
    });
  });

  test('μορφή ποσών', () {
    for (final r in exp['format'] as List) {
      final n = r[0] as num;
      expect([eur(n), eur0(n), hrs(n)], [r[1], r[2], r[3]], reason: '$n');
    }
  });

  test('ανάγνωση ποσών', () {
    for (final r in exp['parse'] as List) {
      final v = parseAmount(r[0] as String);
      expect(v == null || v.isNaN ? null : v, r[1] == null ? null : (r[1] as num).toDouble(), reason: '«${r[0]}»');
    }
  });
}

double _n(dynamic v) => (v as num).toDouble();

/// Για σύγκριση: όλοι οι αριθμοί ως double με 6 δεκαδικά (το 5 και το 5.0 είναι ίδια)
dynamic _nums(dynamic v) {
  // το αόρατο σημάδι των εικονιδίων κατηγοριών (keepEmoji) δεν υπάρχει στο παλιό
  if (v is String) return v.replaceAll('\u2060', '');
  if (v is num) return double.parse(v.toDouble().toStringAsFixed(6));
  if (v is Map) return {for (final e in v.entries) '${e.key}': _nums(e.value)};
  if (v is List) return v.map(_nums).toList();
  return v;
}

/// Τα id που φτιάχνονται τυχαία (π.χ. κατηγορία «Ενοίκια») δεν συγκρίνονται
dynamic _noIds(dynamic v) {
  if (v is Map) return {for (final e in v.entries) if (!(e.key == 'id' && '${e.value}'.startsWith('c') && '${e.value}'.length > 10)) '${e.key}': _noIds(e.value)};
  if (v is List) return v.map(_noIds).toList();
  if (v is num) return double.parse(v.toDouble().toStringAsFixed(6));
  return v;
}
