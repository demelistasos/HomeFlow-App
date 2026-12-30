// HomeFlow · Φάση 3: ενοίκια (rent.js, rent-extras.js), ΔΕΗ, οφειλές (people.js), αυτοκίνητα (cars.js),
// εφορία (tax.js), χωράφι (field.js) και τα παράθυρά τους (dialogs/more.js, dialogs/main.js).
// Ίδιοι υπολογισμοί με το παλιό HomeFlow· οι σελίδες είναι στο ui/pages.
import 'dart:math' as math;

import '../core/format.dart';
import 'db.dart';
import 'model.dart';
import 'tx.dart';

String amtStr(num n) => numFmt(n).replaceAll('.', '');
bool _isDay(String s) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s);
bool _isYm(String s) => RegExp(r'^\d{4}-\d{2}$').hasMatch(s);
bool _bad(double? v) => v == null || v.isNaN;

/// parseInt της JavaScript (ψηφία στην αρχή)
int? jsInt(String s) {
  final m = RegExp(r'^\s*([+-]?\d+)').firstMatch(s);
  return m == null ? null : int.parse(m.group(1)!);
}

/// Το intOf του παλιού: «58.000» → 58000
int? intOf(String? s) => jsInt((s ?? '').replaceAll(RegExp(r'[.\s]'), ''));

class SplitPaid {
  const SplitPaid(this.rent, this.extra);
  final double rent, extra;
}

SplitPaid splitPaid(double due, double paid) => SplitPaid(round2(math.min(paid, due)), round2(math.max(0, paid - due)));

class DeclRow {
  DeclRow(this.t, this.months, this.rents, this.contract, this.received, this.rentPaid, this.extra, this.share);
  final J t;
  final int months;
  final List<double> rents;
  final double contract, received, rentPaid, extra;
  final num share;
  double get ours => round2(contract * share / 100);
  double get oursRec => round2(received * share / 100);
}

class TenantDraft {
  String? id;
  String name = '', property = '', rentStr = '', shareStr = '100', start = curYM(), openingStr = '', note = '', end = '', leaseEnd = '', adjust = '';
  int dueDay = 1;
}

class PowerCalc {
  PowerCalc(this.kwh, this.energy, this.fees, this.total, this.sub, this.perKwh, this.mEnergy, this.mFees, this.metered, this.rest);
  final double kwh, energy, fees, total, sub, perKwh, mEnergy, mFees, metered, rest;
}

class PsetDraft {
  String name = '', totStr = '', m2Str = '', meteredTenantId = '', restTenantId = '', restName = '', gStr = '0', lastStr = '';
}

class PbillDraft {
  String? id;
  String from = '', to = todayStr(), kwhStr = '', energyStr = '', feesStr = '', r0Str = '', r1Str = '';
}

class ServiceDraft {
  String? sid;
  String work = '', date = todayStr(), kmStr = '', nextStr = '', amountStr = '';
  bool addExpense = true;
}

class CarDraft {
  String? id;
  String photo = '', name = '', brand = '', model = '', plate = '', year = '', color = '', type = '🚗', fuel = '', kteo = '', kmStr = '';
  bool sold = false;
}

class TaxDraft {
  String? id;
  String name = '', person = '', count = '1', amountStr = '', from = curYM();
  int year = now.year;
}

class TaxYear {
  TaxYear(this.list, this.paid, this.left, this.overdue, this.next, this.spent, this.obligations);
  final List<({J t, J i, int k})> list, overdue, next;
  final double paid, left, spent;
  final List<J> obligations;
}

class FieldYear {
  FieldYear(this.y, this.ws, this.hours, this.pays, this.paid);
  final int y;
  final List<J> ws, pays;
  final double hours, paid;
}

// Μάρκες (προτάσεις· μπορεί να γραφτεί και οποιαδήποτε άλλη)
const carBrands = ['Alfa Romeo', 'Audi', 'BMW', 'BYD', 'Chevrolet', 'Citroën', 'Cupra', 'Dacia', 'Daihatsu', 'DS', 'Fiat', 'Ford', 'Honda', 'Hyundai', 'Isuzu', 'Jaguar', 'Jeep', 'Kia', 'KGM (SsangYong)', 'Lancia', 'Land Rover', 'Lexus', 'Mazda', 'Mercedes-Benz', 'MG', 'Mini', 'Mitsubishi', 'Nissan', 'Opel', 'Peugeot', 'Polestar', 'Porsche', 'Renault', 'Seat', 'Skoda', 'Smart', 'Subaru', 'Suzuki', 'Tesla', 'Toyota', 'Volkswagen', 'Volvo',
  'Aprilia', 'Ducati', 'Harley-Davidson', 'Kawasaki', 'KTM', 'Kymco', 'Piaggio', 'SYM', 'Vespa', 'Yamaha', 'John Deere', 'Kubota', 'New Holland', 'Massey Ferguson', 'Lamborghini Trattori'];
const carColors = [('white', 'Λευκό', 0xFFF4F4F1), ('black', 'Μαύρο', 0xFF1D2023), ('silver', 'Ασημί', 0xFFC2C8CD), ('grey', 'Γκρι', 0xFF6E777E), ('red', 'Κόκκινο', 0xFFC8322C), ('bordeaux', 'Μπορντό', 0xFF6E1F2B),
  ('blue', 'Μπλε', 0xFF2457A6), ('lightblue', 'Γαλάζιο', 0xFF6FA8DC), ('green', 'Πράσινο', 0xFF2E7D4F), ('yellow', 'Κίτρινο', 0xFFF2C230), ('orange', 'Πορτοκαλί', 0xFFE8792B), ('brown', 'Καφέ', 0xFF6B4A32), ('beige', 'Μπεζ', 0xFFD9C7A3), ('gold', 'Χρυσό', 0xFFC8A24A)];
const carTypes = [('🚗', 'Επιβατικό'), ('🚙', 'SUV / τζιπ'), ('🚕', 'Ταξί'), ('🚐', 'Βαν'), ('🛻', 'Αγροτικό'), ('🚚', 'Φορτηγάκι'), ('🏎️', 'Σπορ'), ('🏍️', 'Μηχανή'), ('🛵', 'Σκούτερ'), ('🚜', 'Τρακτέρ'), ('🚲', 'Ποδήλατο')];
(String, String, int)? carColor(J c) { for (final x in carColors) { if (x.$1 == c['color']) return x; } return null; }

extension Phase3 on Db {
  // ======================= κοινά =======================
  J _expenseTx(String date, double amount, String categoryId, String note, {String person = '', String accountId = ''}) => {
        'id': uid(), 'date': date, 'dayKnown': true, 'type': 'expense', 'amount': amount, 'categoryId': categoryId, 'note': note, 'person': person, 'method': methodForAcc('', accountId, ''),
        'planned': false, 'tenantId': '', 'recurringId': '', 'source': 'app', 'created': DateTime.now().toUtc().toIso8601String(),
        if (accountId.isNotEmpty) 'accountId': accountId,
      };

  // ======================= ενοίκια =======================
  double currentRent(J t) { final s = strOf(t['start']); return tenantRent(t, lt(curYM(), s) ? s : curYM()); }

  ({double contract, double rent, double extra}) tenantYearSplit(J t, int year) {
    double contract = 0, rent = 0, extra = 0;
    for (final r in tenantLedger(t).rows) {
      if (int.parse(r.s.substring(0, 4)) == year) { final x = splitPaid(r.due, r.paid); contract += r.due; rent += x.rent; extra += x.extra; }
    }
    return (contract: round2(contract), rent: round2(rent), extra: round2(extra));
  }

  List<DeclRow> declRows(int year) {
    final out = <DeclRow>[];
    for (final t in tenants) {
      var months = 0;
      double contract = 0;
      final rents = <double>[];
      for (var m = 1; m <= 12; m++) {
        final s = ymOf(year, m);
        if (tenantActiveIn(t, s)) { final r = tenantRent(t, s); if (r != 0) { months++; contract += r; if (!rents.contains(r)) rents.add(r); } }
      }
      final received = round2(tenantPayments(t).where((p) => yOf(p) == year).fold<double>(0, (a, x) => a + paidOf(x)));
      if (months == 0 && received == 0) continue;
      final sp = tenantYearSplit(t, year);
      out.add(DeclRow(t, months, rents, round2(contract), received, sp.rent, sp.extra, shareOf(t)));
    }
    return out;
  }

  ({double expect, double got, double gotExtra, double owed}) rentSummary(String s) {
    double expect = 0, got = 0, owed = 0, gotExtra = 0;
    for (final t in rentActive(s)) {
      if (tenantActiveIn(t, s)) { final st = tenantMonthStatus(t, s); expect += st.due; got += st.paid; gotExtra += splitPaid(st.due, st.paid).extra; }
    }
    for (final t in tenants) { final b = tenantLedger(t).balance; if (b > 0) owed += b; }
    return (expect: expect, got: got, gotExtra: gotExtra, owed: owed);
  }

  List<J> rentActive(String s) => tenants.where((t) => !truthy(t['end']) || le(s, strOf(t['end']))).toList();
  List<J> rentGone(String s) => tenants.where((t) => truthy(t['end']) && lt(strOf(t['end']), s)).toList();
  List<J> rentUnpaid(String s) => rentActive(s).where((t) => tenantActiveIn(t, s) && tenantMonthStatus(t, s).cls != 'ok').toList();
  List<J> rentOwing() => tenants.where((t) => tenantLedger(t).balance > 0.005).toList();

  TenantDraft tenantDraft(J? t) {
    final d = TenantDraft();
    if (t == null) return d;
    final opening = numOf(t['opening']);
    return d
      ..id = strOf(t['id'])
      ..name = strOf(t['name'])
      ..property = strOf(t['property'])
      ..rentStr = amtStr(currentRent(t))
      ..shareStr = jsNum(shareOf(t))
      ..start = strOf(t['start'])
      ..openingStr = opening != 0 ? amtStr(opening) : ''
      ..dueDay = truthy(t['dueDay']) ? numOf(t['dueDay']).toInt() : 1
      ..note = strOf(t['note'])
      ..end = strOf(t['end'])
      ..leaseEnd = strOf(t['leaseEnd'])
      ..adjust = strOf(t['adjust']);
  }

  /// Αποθήκευση ενοικιαστή. Επιστρέφει μήνυμα λάθους ή null.
  String? saveTenant(TenantDraft d) {
    if (d.name.isEmpty) return 'Γράψτε το όνομα του ενοικιαστή.';
    final rent = parseAmount(d.rentStr);
    if (_bad(rent) || rent! < 0) return 'Γράψτε το ενοίκιο τον μήνα.';
    final op = d.openingStr.isNotEmpty ? parseAmount(d.openingStr) : 0.0;
    if (op != null && op.isNaN) return 'Η «Προηγούμενη οφειλή» δεν είναι σωστό ποσό.';
    final opening = op ?? 0;
    if (!_isYm(d.start)) return 'Διαλέξτε μήνα έναρξης.';
    if (d.end.isNotEmpty && lt(d.end, d.start)) return 'Ο μήνας αποχώρησης είναι πριν από την έναρξη.';
    final sv = double.tryParse(d.shareStr.trim().replaceFirst(',', '.')) ?? (d.shareStr.trim().isEmpty ? 0 : double.nan);
    if (sv.isNaN) return 'Το μερίδιό μας πρέπει να είναι από 1 ως 100%.';
    final share = jsRound(sv);
    if (!(share >= 1 && share <= 100)) return 'Το μερίδιό μας πρέπει να είναι από 1 ως 100%.';
    if (d.id != null) {
      final t = tenantById(d.id)!;
      final oldStart = strOf(t['start']);
      final oldShare = shareOf(t);
      t.addAll({'name': d.name, 'property': d.property, 'start': d.start, 'opening': opening, 'dueDay': d.dueDay, 'note': d.note, 'end': d.end, 'share': share, 'leaseEnd': d.leaseEnd, 'adjust': d.adjust});
      if (oldShare != share) {
        for (final x in transactions) {
          if (x['tenantId'] == t['id']) {
            final full = paidOf(x);
            x['amount'] = round2(full * share / 100);
            if (share == 100) { x.remove('rentAmount'); } else { x['rentAmount'] = full; }
          }
        }
      }
      if ((currentRent(t) - rent).abs() > 0.005 || oldStart != d.start) {
        final from = le(curYM(), d.start) ? d.start : curYM();
        final rents = listOf(t['rents']).where((r) => lt(strOf(r['from']), from) && le(d.start, strOf(r['from']))).toList();
        rents.add({'from': from, 'amount': rent});
        if (!rents.any((r) => le(strOf(r['from']), d.start))) rents[0]['from'] = d.start;
        t['rents'] = rents;
      }
    } else {
      tenants.add({'id': 't${uid()}', 'name': d.name, 'property': d.property, 'rents': [{'from': d.start, 'amount': rent}], 'start': d.start, 'end': '', 'opening': opening, 'dueDay': d.dueDay,
        'note': d.note, 'active': true, 'share': share, 'leaseEnd': d.leaseEnd, 'adjust': d.adjust});
      rentCatId();
    }
    return null;
  }

  /// «Ξενοικιάστηκε»: τελευταίος μήνας που χρεώνεται
  String? checkLeave(J t, String end) {
    if (!_isYm(end)) return 'Διαλέξτε μήνα.';
    if (lt(end, strOf(t['start']))) return 'Ο μήνας είναι πριν από την αρχή (${ymLabel(strOf(t['start']))}).';
    return null;
  }

  double leaveBalance(J t, String end) => tenantLedger({...t, 'end': end.isNotEmpty ? end : strOf(t['end'])}).balance;

  /// Σβήνει τον ενοικιαστή· οι πληρωμές του μένουν στα έσοδα χωρίς όνομα
  void deleteTenant(J t) {
    tenants.removeWhere((x) => x['id'] == t['id']);
    for (final x in transactions) { if (x['tenantId'] == t['id']) x['tenantId'] = ''; }
  }

  /// «💶 Πλήρωσε»: η φόρμα εσόδου με το ποσό που λείπει
  TxDraft tenantPayDraft(J t) {
    final st = tenantMonthStatus(t, curYM());
    final suggest = st.due > st.paid ? round2(st.due - st.paid) : currentRent(t);
    return TxDraft(type: 'income')
      ..categoryId = rentCatId()
      ..tenantId = strOf(t['id'])
      ..amountStr = suggest != 0 ? amtStr(suggest) : ''
      ..date = todayStr()
      ..accountId = suggestAcc(rentCatId())
      ..method = methodForAcc('', suggestAcc(rentCatId()), '');
  }

  // ======================= ΔΕΗ: μοίρασμα λογαριασμού με υπομετρητή =======================
  J newPowerCfg([String? name]) => {'id': 'pw${uid()}', 'name': name ?? 'ΔΕΗ', 'totalM2': 0, 'meteredM2': 0, 'meteredTenantId': '', 'meteredName': 'Με υπομετρητή', 'restTenantId': '', 'restName': 'Το υπόλοιπο', 'georgeShare': 0, 'lastReading': null, 'bills': <dynamic>[]};

  /// Το μοίρασμα με αυτό το id (ή το πρώτο). Αν δεν υπάρχει κανένα, φτιάχνεται ένα.
  J powerCfg([String? id]) {
    if (powers.isEmpty) powers.add({...newPowerCfg('ΔΕΗ ισογείου'), 'meteredName': 'Πίσω (με υπομετρητή)', 'restName': 'Διαμέρισμα'});
    for (final p in powers) { if (p['id'] == id) return p; }
    return powers.first;
  }

  List<J> billsOf(J c) => listOf(c['bills']);
  J _part(J b, String k) => (b[k] as Map).cast<String, dynamic>();

  int powerOwedCount() => powers.fold(0, (n, c) => n + billsOf(c).where((b) => (truthy(_part(b, 'metered')['who']) && !truthy(_part(b, 'metered')['paid'])) || (truthy(_part(b, 'rest')['tenant']) && !truthy(_part(b, 'rest')['paid']))).length);

  double powerOwed(J c) => billsOf(c).fold<double>(0, (a, b) {
        final m = _part(b, 'metered'), r = _part(b, 'rest');
        return a + (truthy(m['who']) && !truthy(m['paid']) ? numOf(m['amount']) : 0) + (truthy(r['tenant']) && !truthy(r['paid']) ? numOf(r['amount']) : 0);
      });

  String pwWho(dynamic tid, String fallback) { final t = truthy(tid) ? tenantById(strOf(tid)) : null; return t != null ? strOf(t['name']) : fallback; }

  PowerCalc powerCalc(J c, {required double kwh, required double energy, required double fees, double? r0, double? r1}) {
    final sub = r1 != null && r0 != null ? round2(r1 - r0) : 0.0;
    final total = round2(energy + fees);
    final perKwh = kwh != 0 ? energy / kwh : 0.0;
    final mEnergy = round2(sub * perKwh), mFees = round2(numOf(c['totalM2']) != 0 ? fees * numOf(c['meteredM2']) / numOf(c['totalM2']) : 0);
    final metered = round2(mEnergy + mFees);
    return PowerCalc(kwh, energy, fees, total, sub, perKwh, mEnergy, mFees, metered, round2(total - metered));
  }

  PsetDraft psetDraft(J c) {
    String f(dynamic n) => n == null ? '' : amtStr(numOf(n)).replaceFirst(RegExp(r',00$'), '');
    return PsetDraft()
      ..name = strOf(c['name'])
      ..totStr = f(c['totalM2'])
      ..m2Str = f(c['meteredM2'])
      ..meteredTenantId = strOf(c['meteredTenantId'])
      ..restTenantId = strOf(c['restTenantId'])
      ..restName = strOf(c['restName'])
      ..gStr = jsNum(c['georgeShare'] ?? 0)
      ..lastStr = f(c['lastReading']);
  }

  String? savePset(J c, PsetDraft d) {
    final tot = parseAmount(d.totStr), m2 = parseAmount(d.m2Str);
    final g = jsInt(d.gStr.isEmpty ? '0' : d.gStr);
    if (_bad(tot) || tot == 0 || _bad(m2) || m2 == 0 || m2! > tot!) return 'Ελέγξτε τα τετραγωνικά.';
    final last = d.lastStr.isNotEmpty ? parseAmount(d.lastStr) : null;
    c.addAll({'name': d.name.isEmpty ? 'ΔΕΗ' : d.name, 'totalM2': tot, 'meteredM2': m2, 'meteredTenantId': d.meteredTenantId, 'restTenantId': d.restTenantId,
      'georgeShare': g == null ? 0 : g.clamp(0, 100), 'lastReading': _bad(last) ? null : last});
    return null;
  }

  PbillDraft pbillNew(J c) {
    final bs = billsOf(c)..sort((a, b) => strOf(a['to']).compareTo(strOf(b['to'])));
    final last = bs.isEmpty ? null : bs.last;
    final r0 = last != null ? last['r1'] : c['lastReading'];
    return PbillDraft()
      ..from = last != null ? shiftDay(strOf(last['to']), 1) : ''
      ..r0Str = r0 == null ? '' : jsNum(r0).replaceFirst('.', ',');
  }

  PbillDraft pbillOf(J b) {
    String f(dynamic n) => jsNum(n).replaceFirst('.', ',');
    return PbillDraft()
      ..id = strOf(b['id'])
      ..from = strOf(b['from'])
      ..to = strOf(b['to'])
      ..kwhStr = f(b['kwh'])
      ..energyStr = f(b['energy'])
      ..feesStr = f(b['fees'])
      ..r0Str = f(b['r0'])
      ..r1Str = f(b['r1']);
  }

  /// Προεπισκόπηση του μοιράσματος (null αν λείπουν νούμερα)
  PowerCalc? pbillPreview(J c, PbillDraft d) {
    final v = [d.kwhStr, d.energyStr, d.feesStr, d.r0Str, d.r1Str].map(parseAmount).toList();
    if (v.any(_bad)) return null;
    return powerCalc(c, kwh: v[0]!, energy: v[1]!, fees: v[2]!, r0: v[3], r1: v[4]);
  }

  /// Επιστρέφει (λάθος, μήνυμα)
  ({String? error, String msg}) savePbill(J c, PbillDraft d) {
    if (!_isDay(d.from) || !_isDay(d.to) || lt(d.to, d.from)) return (error: 'Ελέγξτε τις ημερομηνίες της περιόδου.', msg: '');
    final v = [d.kwhStr, d.energyStr, d.feesStr, d.r0Str, d.r1Str].map(parseAmount).toList();
    if (v.any(_bad)) return (error: 'Συμπληρώστε όλα τα πεδία.', msg: '');
    final kwh = v[0]!, energy = v[1]!, fees = v[2]!, r0 = v[3]!, r1 = v[4]!;
    if (r1 < r0) return (error: 'Η ένδειξη στο τέλος είναι μικρότερη από την αρχή.', msg: '');
    final k = powerCalc(c, kwh: kwh, energy: energy, fees: fees, r0: r0, r1: r1);
    final bills = billsOf(c);
    final old = d.id != null ? bills.where((b) => b['id'] == d.id).firstOrNull : null;
    final mt = truthy(c['meteredTenantId']) ? tenantById(strOf(c['meteredTenantId'])) : null;
    final rt = truthy(c['restTenantId']) ? tenantById(strOf(c['restTenantId'])) : null;
    final om = old != null ? _part(old, 'metered') : null, orr = old != null ? _part(old, 'rest') : null;
    final rec = <String, dynamic>{
      'from': d.from, 'to': d.to, 'kwh': kwh, 'energy': energy, 'fees': fees, 'r0': r0, 'r1': r1, 'sub': k.sub, 'total': k.total,
      'metered': {'who': om != null ? om['who'] : (mt != null ? mt['name'] : c['meteredName']), 'amount': k.metered, 'paid': om != null ? om['paid'] : false},
      'rest': {'who': orr != null ? orr['who'] : (rt != null ? rt['name'] : c['restName']), 'tenant': orr != null ? orr['tenant'] : rt != null, 'amount': k.rest, 'paid': orr != null ? orr['paid'] : false},
    };
    if (old != null) { old.addAll(rec); } else { bills.add({'id': 'b${uid()}', ...rec}); }
    c['bills'] = bills;
    if (c['lastReading'] == null || r1 > numOf(c['lastReading'])) c['lastReading'] = r1;
    return (error: null, msg: 'ΔΕΗ: ${(rec['metered'] as Map)['who']} ${eur(k.metered)} · ${(rec['rest'] as Map)['who']} ${eur(k.rest)}');
  }

  void pbPaid(J c, String billId, String part, bool paid) {
    final b = billsOf(c).firstWhere((x) => x['id'] == billId);
    final p = _part(b, part);
    p['paid'] = paid;
    if (paid) p['paidDate'] = todayStr();
    b[part] = p;
  }

  // ======================= οφειλές με άλλους =======================
  J? personById(String? id) { for (final p in people) { if (p['id'] == id) return p; } return null; }
  double personBalance(J p) => round2(listOf(p['entries']).fold<double>(0, (a, e) => a + (e['dir'] == 'out' ? numOf(e['amount']) : -numOf(e['amount']))));

  String? savePerson(String? id, String name, String note) {
    if (name.isEmpty) return 'Γράψτε όνομα.';
    if (id != null) { personById(id)!.addAll({'name': name, 'note': note}); } else { people.add({'id': 'p${uid()}', 'name': name, 'note': note, 'entries': <dynamic>[]}); }
    return null;
  }

  String? savePentry(J p, String? eid, String dir, String amountStr, String text, String date) {
    final amt = parseAmount(amountStr);
    if (_bad(amt) || amt! <= 0) return 'Γράψτε το ποσό.';
    final es = listOf(p['entries']);
    if (eid != null) { es.firstWhere((e) => e['id'] == eid).addAll({'amount': amt, 'dir': dir, 'text': text, 'date': date}); } else { es.add({'id': 'e${uid()}', 'date': date, 'text': text, 'amount': amt, 'dir': dir}); }
    p['entries'] = es;
    return null;
  }

  void deletePentry(J p, String eid) => p['entries'] = listOf(p['entries'])..removeWhere((e) => e['id'] == eid);
  void deletePerson(J p) => people.removeWhere((x) => x['id'] == p['id']);

  // ======================= αυτοκίνητα =======================
  J? carById(String? id) { for (final c in cars) { if (c['id'] == id) return c; } return null; }
  J? carKm(J c) { final km = listOf(c['km'])..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date']))); return km.isEmpty ? null : km.last; }

  ({double next, double left, J last})? carServiceInfo(J c) {
    final cur = carKm(c);
    final withNext = listOf(c['services']).where((s) => truthy(s['nextKm'])).toList()..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
    if (withNext.isEmpty || cur == null) return null;
    final next = numOf(withNext.last['nextKm']);
    return (next: next, left: next - numOf(cur['km']), last: withNext.last);
  }

  double carYearKm(J c, int year) {
    final log = listOf(c['km'])..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
    final inYear = log.where((x) => strOf(x['date']).substring(0, 4) == '$year').toList();
    final beforeL = log.where((x) => lt(strOf(x['date']), '$year-01-01')).toList();
    final before = beforeL.isNotEmpty ? beforeL.last : (inYear.isNotEmpty ? inYear.first : null);
    final after = inYear.isNotEmpty ? inYear.last : null;
    return before != null && after != null ? numOf(after['km']) - numOf(before['km']) : 0;
  }

  double carFuel(J c, int year) => truthy(c['fuelCategoryId'])
      ? round2(transactions.where((t) => t['categoryId'] == c['fuelCategoryId'] && yOf(t) == year && t['planned'] != true).fold<double>(0, (a, t) => a + numOf(t['amount'])))
      : 0;

  String carSub(J c) => [
        [strOf(c['brand']), strOf(c['model'])].where((x) => x.isNotEmpty).join(' '),
        strOf(c['year']),
        carColor(c)?.$2 ?? '',
      ].where((x) => x.isNotEmpty).join(' · ');

  /// Προειδοποίηση αν τα χιλιόμετρα είναι λιγότερα από τα προηγούμενα
  String? kmWarning(J c, int km, String date) {
    final cur = carKm(c);
    if (cur != null && km < numOf(cur['km']) && le(strOf(cur['date']), date)) return 'Τα ${int0(km)} km είναι λιγότερα από τα προηγούμενα (${int0(numOf(cur['km']))}). Σωστό;';
    return null;
  }

  void saveKm(J c, int km, String date) => c['km'] = listOf(c['km'])..removeWhere((x) => x['date'] == date)..add({'date': date, 'km': km});
  void deleteKm(J c, String date) => c['km'] = listOf(c['km'])..removeWhere((x) => x['date'] == date);

  ServiceDraft serviceDraft(J c, [J? s]) {
    if (s == null) { final cur = carKm(c); return ServiceDraft()..kmStr = cur != null ? jsNum(cur['km']) : ''; }
    return ServiceDraft()
      ..sid = strOf(s['id'])
      ..work = strOf(s['work'])
      ..date = strOf(s['date'])
      ..kmStr = truthy(s['km']) ? jsNum(s['km']) : ''
      ..nextStr = truthy(s['nextKm']) ? jsNum(s['nextKm']) : '';
  }

  String? saveService(J c, ServiceDraft d) {
    if (d.work.isEmpty) return 'Γράψτε τις εργασίες.';
    final km = intOf(d.kmStr), nx = intOf(d.nextStr);
    final rec = <String, dynamic>{'date': d.date, 'km': (km == null || km == 0) ? 0 : km, 'work': d.work, 'nextKm': nx != null && nx != 0 && (km == null || km == 0 || nx > km) ? nx : null};
    final svs = listOf(c['services']);
    if (d.sid != null) {
      svs.firstWhere((s) => s['id'] == d.sid).addAll(rec);
    } else {
      final cost = d.amountStr.isNotEmpty ? parseAmount(d.amountStr) : null;
      if (cost != null && cost.isNaN) return 'Το κόστος δεν είναι σωστό.';
      svs.add({'id': 's${uid()}', ...rec, 'cost': cost == null || cost == 0 ? null : cost});
      final kms = listOf(c['km']);
      if (km != null && km != 0 && !kms.any((x) => x['date'] == d.date)) { kms.add({'date': d.date, 'km': km}); c['km'] = kms; }
      if (cost != null && cost != 0 && d.addExpense) {
        J? cat;
        for (final x in categories) { if (x['type'] == 'expense' && RegExp('αυτοκίν', caseSensitive: false).hasMatch(strOf(x['name']))) { cat = x; break; } }
        cat ??= catById(c['fuelCategoryId']);
        // χωρίς κατάλληλη κατηγορία το έξοδο θα χανόταν
        if (cat == null) {
          cat = {'id': 'c${uid()}', 'name': 'Αυτοκίνητο', 'icon': '🚗', 'type': 'expense', 'color': '#475569', 'budget': null, 'extra': false, 'archived': false, 'order': 96};
          categories.add(cat);
        }
        transactions.add(_expenseTx(d.date, cost, strOf(cat['id']), '${c['name']}: ${d.work}'));
      }
    }
    c['services'] = svs;
    return null;
  }

  void deleteService(J c, String sid) => c['services'] = listOf(c['services'])..removeWhere((x) => x['id'] == sid);

  CarDraft carDraft(J? c) {
    if (c == null) return CarDraft();
    return CarDraft()
      ..id = strOf(c['id'])
      ..photo = strOf(c['photo'])
      ..name = strOf(c['name'])
      ..brand = strOf(c['brand'])
      ..model = strOf(c['model'])
      ..plate = strOf(c['plate'])
      ..year = strOf(c['year'])
      ..color = strOf(c['color'])
      ..type = strOf(c['type']).isEmpty ? '🚗' : strOf(c['type'])
      ..fuel = strOf(c['fuelCategoryId'])
      ..kteo = strOf(c['kteo'])
      ..sold = truthy(c['sold']);
  }

  String? saveCar(CarDraft d) {
    final brand = d.brand.trim(), model = d.model.trim();
    final name = d.name.trim().isNotEmpty ? d.name.trim() : [brand, model].where((x) => x.isNotEmpty).join(' ');
    if (name.isEmpty) return 'Γράψτε μάρκα και μοντέλο ή ένα όνομα.';
    final info = <String, dynamic>{'name': name, 'brand': brand, 'model': model, 'plate': d.plate.trim().toUpperCase(), 'year': d.year.trim(), 'color': d.color, 'type': d.type.isEmpty ? '🚗' : d.type,
      'photo': d.photo, 'fuelCategoryId': d.fuel, 'kteo': d.kteo};
    if (d.id != null) {
      final c = carById(d.id)!;
      final sold = d.sold ? (truthy(c['sold']) ? c['sold'] : todayStr()) : '';
      c.addAll(info);
      c['sold'] = sold;
    } else {
      final km = intOf(d.kmStr);
      cars.add({'id': 'c${uid()}', ...info, 'since': todayStr(), 'sold': '', 'km': km != null && km != 0 ? [{'date': todayStr(), 'km': km}] : <dynamic>[], 'services': <dynamic>[]});
    }
    return null;
  }

  void deleteCar(J c) => cars.removeWhere((x) => x['id'] == c['id']);

  // ======================= εφορία =======================
  String taxCatId() {
    final id = strOf(settings['taxCategoryId']);
    if (id.isNotEmpty && catById(id) != null) return id;
    J? c;
    for (final x in categories) { if (x['type'] == 'expense' && RegExp('εφορ', caseSensitive: false).hasMatch(strOf(x['name']))) { c = x; break; } }
    if (c == null) {
      c = {'id': 'c${uid()}', 'name': 'Εφορία', 'icon': '🏛️', 'type': 'expense', 'color': '#b91c1c', 'budget': null, 'extra': false, 'archived': false, 'order': 98};
      categories.add(c);
    }
    settings['taxCategoryId'] = c['id'];
    return strOf(c['id']);
  }

  J? taxById(String? id) { for (final t in taxes) { if (t['id'] == id) return t; } return null; }
  List<J> instOf(J t) => listOf(t['installments']);
  int _dueY(J i) => int.parse(strOf(i['due']).substring(0, 4));

  TaxYear taxYear(int year) {
    final td = todayStr();
    final list = taxInst().where((x) => _dueY(x.i) == year).toList();
    final paid = round2(list.where((x) => truthy(x.i['paid'])).fold<double>(0, (a, x) => a + numOf(x.i['amount'])));
    final left = round2(list.where((x) => !truthy(x.i['paid'])).fold<double>(0, (a, x) => a + numOf(x.i['amount'])));
    final overdue = list.where((x) => !truthy(x.i['paid']) && lt(strOf(x.i['due']), td)).toList();
    final next = (list.where((x) => !truthy(x.i['paid'])).toList()..sort((a, b) => strOf(a.i['due']).compareTo(strOf(b.i['due'])))).take(6).toList();
    final cat = taxCatId();
    final spent = round2(transactions.where((t) => t['type'] == 'expense' && t['planned'] != true && yOf(t) == year && t['categoryId'] == cat).fold<double>(0, (a, t) => a + numOf(t['amount'])));
    final obligations = taxes.where((t) => instOf(t).any((i) => _dueY(i) == year)).toList();
    return TaxYear(list, paid, left, overdue, next, spent, obligations);
  }

  /// «✓ Πλήρωσα» μία δόση
  String? taxPay(J t, int k, {required String amountStr, required String date, required bool addExpense, String accountId = ''}) {
    final inst = instOf(t);
    final i = inst[k];
    final amt = parseAmount(amountStr);
    if (_bad(amt) || amt == 0) return 'Γράψτε το ποσό.';
    i..addAll({'paid': true, 'paidDate': date, 'amount': amt})..remove('limited'); // την πλήρωσα εγώ: μπορώ και να το πάρω πίσω
    if (addExpense) {
      final tx = _expenseTx(date, amt!, taxCatId(), '${t['name']} (δόση ${k + 1}/${inst.length})', person: strOf(t['person']), accountId: accountId);
      transactions.add(tx);
      i['txId'] = tx['id'];
    }
    t['installments'] = inst;
    return null;
  }

  void taxUnpay(J t, int k) {
    final inst = instOf(t);
    final i = inst[k];
    if (truthy(i['txId'])) transactions.removeWhere((x) => x['id'] == i['txId']);
    i.addAll({'paid': false, 'paidDate': '', 'txId': '', if (isLocked(t)) 'limited': true});
    t['installments'] = inst;
  }

  List<({J t, J i, int k})> taxOverdue() { final td = todayStr(); return taxInst().where((x) => !truthy(x.i['paid']) && lt(strOf(x.i['due']), td)).toList(); }

  /// «Πλήρωσα όλες τις ληξιπρόθεσμες»: μπαίνουν και στα έξοδα με σημερινή ημερομηνία
  int taxPayOverdue() {
    final list = taxOverdue();
    for (final x in list) {
      final n = instOf(x.t).length;
      final tx = _expenseTx(todayStr(), numOf(x.i['amount']).toDouble(), taxCatId(), '${x.t['name']} (δόση ${x.k + 1}/$n)', person: strOf(x.t['person']));
      transactions.add(tx);
      x.i..addAll({'paid': true, 'paidDate': todayStr(), 'txId': tx['id']})..remove('limited');
    }
    return list.length;
  }

  String? saveTax(TaxDraft d) {
    if (d.name.isEmpty) return 'Γράψτε το είδος της οφειλής (π.χ. ΕΝΦΙΑ).';
    if (d.id != null) { taxById(d.id)!.addAll({'name': d.name, 'person': d.person}); return null; }
    final n = intOf(d.count), amt = parseAmount(d.amountStr);
    if (n == null || n < 1) return 'Γράψτε τον αριθμό των δόσεων.';
    if (_bad(amt) || amt == 0) return 'Γράψτε το ποσό κάθε δόσης.';
    if (!_isYm(d.from)) return 'Διαλέξτε τον μήνα της πρώτης δόσης.';
    final inst = <J>[];
    var s = d.from;
    for (var k = 0; k < n; k++, s = addMonths(s, 1)) { inst.add({'due': '$s-${pad(lastDay(s))}', 'amount': amt, 'paid': false, 'paidDate': '', 'txId': ''}); }
    taxes.add({'id': 'x${uid()}', 'name': d.name, 'person': d.person, 'kind': 'other', 'year': int.parse(d.from.substring(0, 4)), 'installments': inst});
    return null;
  }

  void deleteTax(J t) => taxes.removeWhere((x) => x['id'] == t['id']);

  // ======================= χωράφι =======================
  String fieldCatId() {
    final f = field;
    if (truthy(f['categoryId']) && catById(f['categoryId']) != null) return strOf(f['categoryId']);
    J? c;
    for (final x in categories) { if (x['type'] == 'expense' && RegExp('χωράφ', caseSensitive: false).hasMatch(strOf(x['name']))) { c = x; break; } }
    if (c == null) {
      c = {'id': 'c${uid()}', 'name': 'Χωράφι – πότισμα', 'icon': '🌳', 'type': 'expense', 'color': '#65a30d', 'budget': null, 'extra': false, 'archived': false, 'order': 97};
      categories.add(c);
    }
    if (!isLocked(f)) f['categoryId'] = c['id'];
    return strOf(c['id']);
  }

  FieldYear fieldYearInfo(int y) {
    final ws = listOf(field['waterings']).where((w) => int.parse(strOf(w['date']).substring(0, 4)) == y).toList()..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
    final hours = round2(ws.fold<double>(0, (a, w) => a + numOf(w['hours'])));
    final pays = listOf(field['payments']).where((p) => numOf(p['year']) == y).toList();
    final paid = round2(pays.fold<double>(0, (a, p) => a + numOf(p['amount'])));
    return FieldYear(y, ws, hours, pays, paid);
  }

  List<int> fieldYears() => {
        ...listOf(field['waterings']).map((w) => int.parse(strOf(w['date']).substring(0, 4))),
        ...listOf(field['payments']).map((p) => numOf(p['year']).toInt()),
      }.toList()
        ..sort((a, b) => b - a);

  /// Η χρονιά που προτείνει το «Πλήρωσα το πότισμα»: η περσινή αν έμεινε απλήρωτη
  int fieldPayYear() { final y0 = now.year; final prev = fieldYearInfo(y0 - 1); return prev.hours != 0 && prev.paid == 0 ? y0 - 1 : y0; }

  String fieldSuggest(int year) { final r = fieldYearInfo(year); final rate = fieldRate(); return r.hours != 0 && rate != 0 ? amtStr(jsRound(r.hours * rate)) : ''; }

  String? saveWater(String hoursStr, String date) {
    final h = parseAmount(hoursStr);
    if (_bad(h) || h! <= 0) return 'Γράψτε τις ώρες.';
    if (!_isDay(date)) return 'Η ημερομηνία δεν είναι σωστή.';
    field['waterings'] = listOf(field['waterings'])..add({'id': 'w${uid()}', 'date': date, 'hours': h});
    return null;
  }

  void deleteWater(String id) => field['waterings'] = listOf(field['waterings'])..removeWhere((w) => w['id'] == id);

  String? fieldPay(int year, {required String amountStr, required String date, required bool addExpense, String accountId = ''}) {
    final amt = parseAmount(amountStr);
    if (_bad(amt) || amt! <= 0) return 'Γράψτε το ποσό.';
    final r = fieldYearInfo(year);
    final pay = <String, dynamic>{'id': 'f${uid()}', 'year': year, 'date': date, 'amount': amt, 'hours': r.hours, 'txId': ''};
    if (addExpense) {
      final tx = _expenseTx(date, amt, fieldCatId(), 'Πότισμα $year (${hrs(r.hours)} ώρες)', accountId: accountId);
      transactions.add(tx);
      pay['txId'] = tx['id'];
    }
    field['payments'] = listOf(field['payments'])..add(pay);
    return null;
  }
}
