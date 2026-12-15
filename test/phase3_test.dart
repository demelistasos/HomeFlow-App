// Φάση 3: ενοίκια, ΔΕΗ, οφειλές, αυτοκίνητα, εφορία, χωράφι.
// Σύγκριση με το παλιό HomeFlow (expected.json από node tool/parity/oracle.js): ίδιοι υπολογισμοί,
// και οι ίδιες ενέργειες (σενάριο) αφήνουν τα ίδια δεδομένα. Μόνο ψεύτικα δεδομένα δοκιμής.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/phase3.dart';

import 'parity/wording.dart';

/// Τα καινούρια id είναι τυχαία: γίνονται NEW1, NEW2… με τη σειρά που εμφανίζονται
dynamic canon(dynamic x, Set<String> ids0) {
  final map = <String, String>{};
  var n = 0;
  List<String> keys(Map v) => v.keys.map((k) => '$k').toList()..sort();
  void w1(dynamic v) {
    if (v is List) {
      for (final e in v) { w1(e); }
    } else if (v is Map) {
      for (final k in keys(v)) {
        final val = v[k];
        if (k == 'id' && val is String && !ids0.contains(val) && !map.containsKey(val)) map[val] = 'NEW${++n}';
        w1(val);
      }
    }
  }
  dynamic w2(dynamic v) => v is List
      ? v.map(w2).toList()
      : v is Map
          ? {for (final k in keys(v)) if (!const ['created', 'at', 'savedAt'].contains(k)) k: w2(v[k])}
          : v is String && map.containsKey(v) ? map[v] : v;
  w1(x);
  return w2(x);
}

void main() {
  final fixtureText = File('test/parity/fixture.json').readAsStringSync();
  final exp = reword(jsonDecode(File('test/parity/expected.json').readAsStringSync())) as Map<String, dynamic>;
  final p3 = exp['p3'] as Map<String, dynamic>;
  late Db db;
  const y = 2026;

  setUpAll(() => clock = () => DateTime(2026, 12, 12, 12));
  setUp(() {
    db = Db(normalize(jsonDecode(fixtureText) as Map));
    db.generateRecurring();
  });

  group('ίδια με το παλιό', () {
    test('ενοίκια: τρέχον ενοίκιο, χρονιά, δήλωση, καρτέλες', () {
      for (final t in db.tenants) {
        final id = t['id'];
        expect(db.currentRent(t), p3['currentRent'][id], reason: '$id');
        final sp = [for (final yy in [y - 1, y]) db.tenantYearSplit(t, yy)].map((s) => {'contract': s.contract, 'rent': s.rent, 'extra': s.extra}).toList();
        expect(sp, p3['split'][id], reason: '$id');
        expect(db.tenantLedger(t).later.length, p3['later'][id]);
      }
      final decl = [for (final yy in [y - 1, y]) db.declRows(yy).map((r) => {'id': r.t['id'], 'months': r.months, 'rents': r.rents, 'contract': r.contract, 'received': r.received, 'rentPaid': r.rentPaid, 'extra': r.extra, 'share': r.share, 'ours': r.ours, 'oursRec': r.oursRec}).toList()];
      expect(decl, p3['decl']);
      final s = curYM();
      List ids(List<J> l) => l.map((t) => t['id']).toList();
      expect({'active': ids(db.rentActive(s)), 'gone': ids(db.rentGone(s)), 'unpaid': ids(db.rentUnpaid(s)), 'owing': ids(db.rentOwing())}, p3['rentTabs']);
      final rs = db.rentSummary(s);
      expect({'expect': rs.expect, 'got': rs.got, 'gotExtra': rs.gotExtra, 'owed': rs.owed}, p3['rentSum']);
      expect([for (final t in db.tenants) [t['id'], [for (final e in ['2026-06', '2026-11', '']) db.leaveBalance(t, e)]]], p3['leaveBal']);
      expect([for (final t in db.tenants) [t['id'], db.tenantPayDraft(t).amountStr]], p3['pay']);
    });

    test('ΔΕΗ: μοίρασμα και οφειλές', () {
      final got = [
        for (final c in db.powers)
          {
            'owed': db.powerOwed(c),
            'calc': [
              for (final b in db.billsOf(c))
                (() {
                  final k = db.powerCalc(c, kwh: numOf(b['kwh']).toDouble(), energy: numOf(b['energy']).toDouble(), fees: numOf(b['fees']).toDouble(), r0: numOf(b['r0']).toDouble(), r1: numOf(b['r1']).toDouble());
                  return {'kwh': k.kwh, 'energy': k.energy, 'fees': k.fees, 'total': k.total, 'sub': k.sub, 'perKwh': k.perKwh, 'mEnergy': k.mEnergy, 'mFees': k.mFees, 'metered': k.metered, 'rest': k.rest};
                })(),
            ],
          },
      ];
      expect(got, p3['power']);
      expect(db.powerOwedCount(), p3['powerOwedCount']);
    });

    test('οφειλές και αυτοκίνητα', () {
      expect([for (final p in db.people) [p['id'], db.personBalance(p)]], p3['people']);
      final cars = [
        for (final c in db.cars)
          {
            'id': c['id'],
            'km': db.carKm(c),
            'service': (() { final s = db.carServiceInfo(c); return s == null ? null : {'next': s.next, 'left': s.left}; })(),
            'ykm': [db.carYearKm(c, y - 1), db.carYearKm(c, y)],
            'fuel': db.carFuel(c, y),
            'sub': db.carSub(c),
          },
      ];
      expect(cars, p3['cars']);
    });

    test('εφορία και χωράφι', () {
      final tax = [
        for (final yy in [y - 1, y])
          (() {
            final t = db.taxYear(yy);
            String k(({J t, J i, int k}) x) => '${x.t['id']}#${x.k}';
            return {'paid': t.paid, 'left': t.left, 'overdue': t.overdue.map(k).toList(), 'next': t.next.map(k).toList(), 'spent': t.spent, 'obligations': t.obligations.map((o) => o['id']).toList()};
          })(),
      ];
      expect(tax, p3['tax']);
      final f = {
        'years': [for (final yy in db.fieldYears()) (() { final r = db.fieldYearInfo(yy); return {'y': yy, 'ws': r.ws.map((w) => w['id']).toList(), 'hours': r.hours, 'paid': r.paid}; })()],
        'rate': db.fieldRate(),
        'cat': db.fieldCatId(),
        'payYear': db.fieldPayYear(),
        'suggest': [db.fieldSuggest(y - 1), db.fieldSuggest(y)],
      };
      expect(f, p3['field']);
    });

    test('σενάριο: ίδιες ενέργειες, ίδια δεδομένα', () {
      final errs = <String>[];
      void e(String? x) => errs.add(x ?? '');
      // ενοίκια
      e(db.saveTenant(TenantDraft()..start = '2026-12'));
      e(db.saveTenant(TenantDraft()
        ..name = 'Νέος Ε'
        ..property = 'Αποθήκη'
        ..rentStr = '350'
        ..start = '2026-10'
        ..openingStr = '50'
        ..dueDay = 3
        ..note = 'σημ'
        ..leaseEnd = '2027-09-30'));
      final da = db.tenantDraft(db.tenantById('ten_a'));
      final want = p3['tenantDraft'] as Map;
      expect({'id': da.id, 'name': da.name, 'property': da.property, 'rentStr': da.rentStr, 'shareStr': da.shareStr, 'start': da.start, 'openingStr': da.openingStr, 'dueDay': da.dueDay, 'note': da.note, 'end': da.end, 'leaseEnd': da.leaseEnd, 'adjust': da.adjust},
          {for (final k in want.keys) if (k != 'kind' && k != 'error') k: want[k]});
      e(db.saveTenant(da
        ..rentStr = '550'
        ..shareStr = '50'));
      e(db.saveTenant(db.tenantDraft(db.tenantById('ten_b'))..start = '2026-02'));
      void leave(String id, String end) {
        final t = db.tenantById(id)!;
        final err = db.checkLeave(t, end);
        if (err == null) t['end'] = end;
        e(err);
      }
      leave('ten_a', '2025-01');
      leave('ten_b', '2026-11');
      // εφορία
      e(db.saveTax(TaxDraft()..from = '2026-12'));
      e(db.saveTax(TaxDraft()
        ..name = 'Φόρος εισοδήματος 2027'
        ..person = 'Μητέρα'
        ..count = '3'
        ..amountStr = '100,50'
        ..from = '2026-07'));
      final tx1 = db.taxById('tx1')!;
      e(db.taxPay(tx1, 4, amountStr: '120,50', date: '2026-12-10', addExpense: true, accountId: 'a1'));
      e(db.taxPay(tx1, 5, amountStr: '121', date: '2026-12-11', addExpense: false));
      db.taxUnpay(tx1, 4);
      db.taxPayOverdue();
      e(db.saveTax(TaxDraft()
        ..id = 'tx2'
        ..name = 'Φόρος εισοδ. 2026'
        ..person = 'Πατέρας'));
      // οφειλές
      e(db.savePerson(null, '', ''));
      e(db.savePerson(null, 'Φίλος Ζ', 'δανεικά'));
      final p1 = db.personById('p1')!;
      e(db.savePentry(p1, null, 'out', '80', 'ΔΕΗ', '2026-12-01'));
      e(db.savePentry(p1, 'e2', 'in', '175', 'μας έστειλαν', '2026-03-11'));
      e(db.savePentry(p1, null, 'in', '0', '', '2026-12-01'));
      // αυτοκίνητα
      final c1 = db.carById('c1')!;
      expect(db.kmWarning(c1, intOf('59.000')!, '2026-12-12'), isNull);
      db.saveKm(c1, intOf('59.000')!, '2026-12-12');
      e(null);
      e(db.saveService(c1, ServiceDraft()
        ..work = 'Τακάκια'
        ..date = '2026-12-12'
        ..kmStr = '59000'
        ..amountStr = '90'));
      e(db.saveService(c1, ServiceDraft()
        ..work = 'Λάδια και φίλτρα'
        ..date = '2026-12-05'
        ..kmStr = '58800'
        ..nextStr = '73800'));
      e(db.saveService(c1, ServiceDraft()
        ..sid = 's1'
        ..work = 'Λάδια'
        ..date = '2026-01-05'
        ..kmStr = '50000'
        ..nextStr = '49000'));
      e(db.saveService(c1, ServiceDraft()..date = '2026-12-05'));
      e(db.saveCar(CarDraft()
        ..brand = 'Toyota'
        ..model = 'Yaris'
        ..plate = 'xyz 999'
        ..year = '2020'
        ..color = 'white'
        ..type = '🚙'
        ..fuel = 'x_fuel'
        ..kmStr = '12.345'));
      e(db.saveCar(db.carDraft(db.carById('c2'))..sold = false));
      e(db.saveCar(db.carDraft(db.carById('c1'))..sold = true));
      e(db.saveCar(CarDraft()));
      // χωράφι
      e(db.saveWater('2,5', '2026-12-12'));
      e(db.saveWater('0', '2026-12-12'));
      e(db.fieldPay(2026, amountStr: '60', date: '2026-12-12', addExpense: true, accountId: 'a3'));
      // νέο (15/12/2026): πληρωμή από λογαριασμό μετρητών γράφει και τον τρόπο «Μετρητά»· το παλιό τον άφηνε κενό
      expect(db.transactions.last['method'], 'Μετρητά');
      db.transactions.last['method'] = '';
      // ΔΕΗ
      final pc = db.powerCfg();
      e(db.savePset(pc, PsetDraft()
        ..name = 'ΔΕΗ ισογείου'
        ..totStr = '180'
        ..m2Str = '70'
        ..meteredTenantId = 'ten_b'
        ..restTenantId = 'ten_a'
        ..restName = 'Διαμέρισμα'
        ..gStr = '50'
        ..lastStr = '1000'));
      e(db.savePset(pc, PsetDraft()
        ..name = 'ΔΕΗ'
        ..totStr = '50'
        ..m2Str = '70'));
      e(db.savePbill(pc, PbillDraft()
        ..from = '2026-02-02'
        ..to = '2026-04-01'
        ..kwhStr = '400'
        ..energyStr = '120,40'
        ..feesStr = '55'
        ..r0Str = '1000'
        ..r1Str = '1130').error);
      e(db.savePbill(pc, db.pbillOf(db.billsOf(pc).firstWhere((b) => b['id'] == 'b1'))..energyStr = '95').error);
      e(db.savePbill(pc, PbillDraft()
        ..from = '2026-04-02'
        ..to = '2026-06-01'
        ..kwhStr = '1'
        ..energyStr = '1'
        ..feesStr = '1'
        ..r0Str = '1130'
        ..r1Str = '1000').error);
      db.pbPaid(pc, 'b1', 'metered', true);
      db.deleteTenant(db.tenantById('ten_c')!);

      expect(errs, p3['errs']);
      final ids0 = {for (final x in p3['ids0'] as List) '$x'};
      final after = jsonDecode(jsonEncode({
        'tenants': db.tenants, 'taxes': db.taxes, 'people': db.people, 'cars': db.cars, 'field': db.field, 'powers': db.powers, 'transactions': db.transactions,
        'categories': db.categories, 'taxCategoryId': strOf(db.settings['taxCategoryId']), 'rentCategoryId': strOf(db.settings['rentCategoryId']),
      }));
      final a = canon(after, ids0) as Map, b = canon(p3['after'], ids0) as Map;
      for (final k in b.keys) { expect(a[k], b[k], reason: k as String); }
    });
  });

  test('ο ενοικιαστής που φεύγει: προεπισκόπηση οφειλής', () {
    final t = db.tenantById('ten_b')!;
    expect(db.checkLeave(t, 'abc'), 'Διαλέξτε μήνα.');
    expect(db.leaveBalance(t, '2026-06') <= db.leaveBalance(t, '2026-11'), isTrue);
  });

  test('ΔΕΗ: πολλά μοιράσματα και διαγραφή', () {
    final n = db.powers.length;
    final c = db.newPowerCfg('ΔΕΗ 2');
    db.powers.add(c);
    expect(db.powerCfg(strOf(c['id'])), same(c));
    expect(db.powerCfg('δεν υπάρχει'), same(db.powers.first));
    expect(db.powers.length, n + 1);
  });
}
