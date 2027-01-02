// HomeFlow · Λογική δεδομένων: πάγια, ενοίκια, λογαριασμοί, ερωτήματα (αντίστοιχο του model.js)
import '../core/format.dart';
import 'db.dart';

/// Σταθερό id για την κίνηση ενός πάγιου σε έναν μήνα: κάθε συσκευή φτιάχνει την ίδια, όχι δεύτερη.
String recTxId(String recId, String ym) => 'g_${recId}_$ym';

extension Model on Db {
  // ======================= πάγια =======================
  bool recurringDue(J r, String s) {
    if (!truthy(r['active'])) return false;
    final d = monthsBetween(strOf(r['from']), s);
    final until = strOf(r['until']);
    if (d < 0 || (until.isNotEmpty && lt(until, s))) return false;
    final every = truthy(r['every']) ? numOf(r['every']).toInt() : 1;
    return d % every == 0;
  }

  String? nextDue(J r) {
    var s = lt(strOf(r['from']), curYM()) ? curYM() : strOf(r['from']);
    for (var i = 0; i < 36; i++, s = addMonths(s, 1)) { if (recurringDue(r, s)) return s; }
    return null;
  }

  /// «δόση 80 από 100». Η τελευταία δόση είναι ο μήνας «until».
  int? instNo(J r, String s) {
    if (!truthy(r['total']) || !truthy(r['until'])) return null;
    final every = truthy(r['every']) ? numOf(r['every']) : 1;
    final n = numOf(r['total']).toInt() - jsRound(monthsBetween(s, strOf(r['until'])) / every);
    return n >= 1 && n <= numOf(r['total']) ? n : null;
  }

  bool recEnded(J r) => truthy(r['until']) && lt(strOf(r['until']), curYM());

  /// Ο μήνας του πάγιου στον οποίο ανήκει η κίνηση. Όσες έφτιαξε η εφαρμογή τον έχουν στο id,
  /// ώστε να μένει ίδιος και αν αλλάξει η ημερομηνία· στις παλιότερες είναι ο μήνας της ημερομηνίας.
  String recMonth(J t) {
    final id = strOf(t['id']), pre = recTxId(strOf(t['recurringId']), '');
    return id.startsWith(pre) ? id.substring(pre.length) : strOf(t['date']).substring(0, 7);
  }

  /// Φτιάχνει τις «προγραμματισμένες» κινήσεις των παγίων ως τον επόμενο μήνα. Επιστρέφει πόσες έφτιαξε.
  int generateRecurring() {
    final horizon = addMonths(curYM(), 1);
    final have = {for (final t in transactions) if (truthy(t['recurringId'])) '${t['recurringId']}|${recMonth(t)}'};
    var added = 0;
    for (final r in recurring) {
      if (!truthy(r['active']) || isLocked(r)) continue;
      var s = strOf(r['from']);
      if (s.length < 7) continue;
      for (var g = 0; le(s, horizon) && g < 400; s = addMonths(s, 1), g++) {
        final skip = (r['skip'] as List?) ?? const [];
        if (!recurringDue(r, s) || skip.contains(s) || have.contains('${r['id']}|$s')) continue;
        final day = truthy(r['day']) ? numOf(r['day']).toInt() : 1;
        final n = instNo(r, s);
        final note = strOf(r['note']);
        transactions.add({
          'id': recTxId(strOf(r['id']), s), 'date': '$s-${pad(day < lastDay(s) ? day : lastDay(s))}', 'dayKnown': true, 'type': r['type'], 'amount': r['amount'],
          'categoryId': r['categoryId'], 'note': note + (n != null ? '${note.isNotEmpty ? ' ' : ''}(δόση $n/${r['total']})' : ''),
          'person': strOf(r['person']), 'method': strOf(r['method']), 'planned': true,
          'recurringId': r['id'], 'tenantId': '', 'source': 'recurring', 'created': DateTime.now().toUtc().toIso8601String(),
          if (truthy(r['accountId'])) 'accountId': r['accountId'],
        });
        have.add('${r['id']}|$s');
        added++;
      }
    }
    return added;
  }

  // ======================= ερωτήματα =======================
  /// Κάτι που μου άνοιξε ο admin να το βλέπω: δεν αλλάζω τα στοιχεία του, ούτε όσα πέρασαν άλλοι (το βάζει η βάση, limited_data)
  bool isLocked(J? x) => x?['limited'] == true;

  /// Οι κινήσεις που μετράνε στα δικά μου σύνολα: χωρίς τα ενοίκια που μόνο τα παρακολουθώ, γιατί δεν είναι δικά μου έσοδα
  Iterable<J> get countedTx {
    final watch = {for (final t in tenants) if (isLocked(t)) t['id']};
    return watch.isEmpty ? transactions : transactions.where((t) => !watch.contains(t['tenantId']));
  }

  List<J> txIn(int year, int? month, {String? type, bool? planned = false}) => countedTx
      .where((t) => yOf(t) == year && (month == null || mOf(t) == month) && (type == null || t['type'] == type) && (planned == null || (t['planned'] == true) == planned))
      .toList();

  double sum(Iterable<J> arr) => round2(arr.fold<double>(0, (a, t) => a + numOf(t['amount'])));

  /// Σύνολα της χρονιάς ανά κατηγορία και μήνα
  YearAgg yearAgg(int year) {
    final a = YearAgg();
    for (final t in countedTx) {
      if (yOf(t) != year) continue;
      final m = mOf(t) - 1;
      final pl = t['planned'] == true;
      final key = (t['type'] == 'expense' ? 'exp' : 'inc') + (pl ? 'Pl' : '');
      final v = numOf(t['amount']);
      (a.byCat[key]!.putIfAbsent(strOf(t['categoryId']), () => List.filled(12, 0.0)))[m] += v;
      if (pl) continue;
      if (t['type'] == 'expense') {
        a.mExp[m] += v;
        final c = catById(t['categoryId']);
        if (!(c != null && truthy(c['extra']))) a.mExpNoExtra[m] += v;
      } else {
        a.mInc[m] += v;
      }
    }
    return a;
  }

  /// Σύνολο κατηγορίας για άλλη χρονιά: από κινήσεις ή από το ιστορικό του Excel
  double? categoryYearTotal(String cid, int year) {
    final list = countedTx.where((t) => yOf(t) == year && t['categoryId'] == cid && t['planned'] != true);
    if (list.isNotEmpty) return sum(list);
    final h = history['$year'];
    if (h is Map && h['categories'] is Map && (h['categories'] as Map)[cid] != null) return numOf((h['categories'] as Map)[cid]);
    return null;
  }

  List<double>? monthlyExpensesFor(int year) {
    if (transactions.any((t) => yOf(t) == year && t['type'] == 'expense' && t['planned'] != true)) return yearAgg(year).mExp;
    final h = history['$year'];
    if (h is Map && h['monthlyExpenses'] is List) return (h['monthlyExpenses'] as List).map((x) => x == null ? 0.0 : numOf(x)).toList();
    return null;
  }

  double? catLastYearAvg(String cid, int year) { final t = categoryYearTotal(cid, year - 1); return (t == null || t == 0) ? null : t / 12; }

  // ======================= ενοίκια =======================
  J? tenantById(String? id) { for (final t in tenants) { if (t['id'] == id) return t; } return null; }

  String rentCatId() {
    final id = strOf(settings['rentCategoryId']);
    if (id.isNotEmpty && catById(id) != null) return id;
    J? c;
    for (final x in categories) { if (x['type'] == 'income' && RegExp('ενοίκ', caseSensitive: false).hasMatch(strOf(x['name']))) { c = x; break; } }
    if (c == null) {
      c = {'id': 'c${uid()}', 'name': 'Ενοίκια', 'icon': '🔑', 'type': 'income', 'color': '#65a30d', 'budget': null, 'extra': false, 'archived': false, 'order': 199};
      categories.add(c);
    }
    settings['rentCategoryId'] = c['id'];
    return strOf(c['id']);
  }

  double tenantRent(J t, String s) {
    final rents = listOf(t['rents'])..sort((a, b) => strOf(a['from']).compareTo(strOf(b['from'])));
    double amt = 0;
    for (final r in rents) { if (le(strOf(r['from']), s)) amt = numOf(r['amount']); }
    return amt;
  }

  bool tenantActiveIn(J t, String s) {
    final start = t['start'];
    if (start is! String) return false;
    final end = strOf(t['end']);
    return le(start, s) && (end.isEmpty || le(s, end));
  }

  List<J> tenantPayments(J t) => transactions.where((x) => x['tenantId'] == t['id'] && x['type'] == 'income' && x['planned'] != true).toList()
    ..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));

  /// Πόσα έδωσε ο ενοικιαστής (όλο το ποσό). Στα έσοδα μπαίνει μόνο το δικό μας μερίδιο.
  double paidOf(J x) => x['rentAmount'] != null ? numOf(x['rentAmount']) : numOf(x['amount']);

  /// Σε ποιον μήνα «πάει» κάθε πληρωμή
  Map<String, ({double paid, List<J> pays})> tenantAlloc(J t) {
    final m = <String, ({double paid, List<J> pays})>{};
    void put(String s, double v, J p) {
      final x = m[s] ?? (paid: 0.0, pays: <J>[]);
      if (!x.pays.contains(p)) x.pays.add(p);
      m[s] = (paid: round2(x.paid + v), pays: x.pays);
    }
    for (final p in tenantPayments(t)) {
      final v = paidOf(p);
      final covers = p['covers'];
      if (covers is List && covers.length > 1) {
        final cs = covers.map((e) => '$e').toList()..sort();
        var left = v;
        for (var i = 0; i < cs.length; i++) {
          final part = i == cs.length - 1 ? left : (left < tenantRent(t, cs[i]) ? left : tenantRent(t, cs[i]));
          put(cs[i], round2(part), p);
          left = round2(left - part);
        }
      } else {
        put(strOf(p['date']).substring(0, 7), v, p);
      }
    }
    return m;
  }

  /// Καρτέλα: για κάθε μήνα ενοίκιο, πληρωμές και τι χρωστάει
  ({List<LedgerRow> rows, double balance, List<J> later}) tenantLedger(J t) {
    final al = tenantAlloc(t);
    final start = t['start'] is String ? t['start'] as String : curYM();
    final end = strOf(t['end']);
    final upto = end.isNotEmpty && lt(end, curYM()) ? end : curYM();
    final rows = <LedgerRow>[];
    var bal = numOf(t['opening']);
    final ms = al.keys.toList()..sort();
    bal -= round2(ms.where((s) => lt(s, start)).fold<double>(0, (a, s) => a + al[s]!.paid));
    var s = start;
    for (var g = 0; le(s, upto) && g < 600; s = addMonths(s, 1), g++) {
      final due = tenantRent(t, s);
      final paid = al[s]?.paid ?? 0;
      bal = round2(bal + due - paid);
      rows.add(LedgerRow(s, due, paid, bal, al[s]?.pays ?? const []));
    }
    final laterMs = ms.where((x) => lt(upto, x)).toList();
    if (laterMs.isNotEmpty) bal = round2(bal - laterMs.fold<double>(0, (a, x) => a + al[x]!.paid));
    final later = <J>[];
    for (final x in laterMs) { for (final p in al[x]!.pays) { if (!later.contains(p)) later.add(p); } }
    return (rows: rows, balance: round2(bal), later: later);
  }

  TenantStatus tenantMonthStatus(J t, String s) {
    final due = tenantRent(t, s);
    final paid = tenantAlloc(t)[s]?.paid ?? 0;
    if (due == 0) return TenantStatus(due, paid, 'ok', 'Χωρίς ενοίκιο');
    if (paid >= due - 0.005) return TenantStatus(due, paid, 'ok', '✓ Εξοφλήθηκε');
    if (paid > 0) return TenantStatus(due, paid, 'part', 'Μερικώς: ${eur(paid)} από ${eur(due)}');
    final dueDay = truthy(t['dueDay']) ? numOf(t['dueDay']) : 1;
    final late = lt(s, curYM()) || (s == curYM() && now.day > dueDay + 5);
    return TenantStatus(due, paid, late ? 'late' : 'wait', late ? '✗ Ανεξόφλητο' : 'Εκκρεμεί');
  }

  // ======================= λογαριασμοί =======================
  /// Χρονολογική σειρά: γραμμένα υπόλοιπα και κινήσεις μαζί, με το υπόλοιπο μετά από κάθε γραμμή
  List<AccRow> accTimeline(J a) {
    final rows = <AccRow>[
      for (final h in listOf(a['history'])) AccRow(strOf(h['date']), strOf(h['at']), snap: h),
      for (final m in listOf(a['moves'])) AccRow(strOf(m['date']), strOf(m['created']), amount: numOf(m['amount']), text: strOf(m['text']), kind: strOf(m['kind']), move: m),
      for (final t in transactions)
        if (t['accountId'] == a['id'] && t['planned'] != true)
          AccRow(strOf(t['date']), strOf(t['created']), amount: t['type'] == 'expense' ? -paidOf(t) : paidOf(t),
              textOf: () => '${catName(t['categoryId'])}${truthy(t['note']) ? ' – ${t['note']}' : ''}', kind: strOf(t['type']), tx: t),
    ];
    // ίδια σειρά με το sort της JavaScript (σταθερό)
    final idx = {for (var i = 0; i < rows.length; i++) rows[i]: i};
    rows.sort((x, y) {
      final c = x.key.compareTo(y.key);
      if (c != 0) return c;
      final s = (x.snap != null ? -1 : 0) - (y.snap != null ? -1 : 0);
      return s != 0 ? s : idx[x]!.compareTo(idx[y]!);
    });
    double bal = 0;
    var started = false;
    for (final r in rows) {
      if (r.snap != null) {
        bal = numOf(r.snap!['balance']);
        started = true;
      } else {
        bal = round2(bal + r.amount);
      }
      r.bal = bal;
      r.started = started;
    }
    return rows;
  }

  /// Λογαριασμός που ο admin άνοιξε σε αυτό το μέλος: έρχονται μόνο όσα το αφορούν, άρα το υπόλοιπο δεν είναι γνωστό
  bool isLimited(J a) => isLocked(a);

  /// Το άθροισμα όσων βλέπει το μέλος σε τέτοιον λογαριασμό. Δεν είναι το υπόλοιπο.
  double seenSum(J a) => round2(accTimeline(a).fold<double>(0, (s, r) => s + r.amount));

  ({String date, double balance})? accBalanceAt(J a, [String? date]) {
    if (isLimited(a)) return null;
    return balanceIn(accTimeline(a), date);
  }

  // ======================= αυτοκίνητα, χωράφι, ασφάλειες =======================
  ({double next, double left})? carService(J c) {
    final km = listOf(c['km'])..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
    final cur = km.isEmpty ? null : km.last;
    final withNext = listOf(c['services']).where((s) => truthy(s['nextKm'])).toList()..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
    if (withNext.isEmpty || cur == null) return null;
    final next = numOf(withNext.last['nextKm']);
    return (next: next, left: next - numOf(cur['km']));
  }

  ({double hours, double paid}) fieldYear(int y) {
    final ws = listOf(field['waterings']).where((w) => int.parse(strOf(w['date']).substring(0, 4)) == y);
    final pays = listOf(field['payments']).where((p) => numOf(p['year']) == y);
    return (hours: round2(ws.fold<double>(0, (a, w) => a + numOf(w['hours']))), paid: round2(pays.fold<double>(0, (a, p) => a + numOf(p['amount']))));
  }

  double fieldRate() {
    final p = listOf(field['payments']).where((p) => truthy(p['amount']) && truthy(p['hours'])).toList()
      ..sort((a, b) => numOf(a['year']).compareTo(numOf(b['year'])));
    return p.isEmpty ? 0 : numOf(p.last['amount']) / numOf(p.last['hours']);
  }

  Iterable<({J t, J i, int k})> taxInst() sync* {
    for (final t in taxes) {
      final inst = listOf(t['installments']);
      for (var k = 0; k < inst.length; k++) { yield (t: t, i: inst[k], k: k); }
    }
  }
}

const polKinds = [('home', '🏠', 'Ασφάλεια σπιτιού'), ('car', '🚗', 'Ασφάλεια αυτοκινήτου'), ('fee', '🧾', 'Τέλη κυκλοφορίας'), ('health', '🩺', 'Ασφάλεια υγείας / ζωής'), ('other', '🛡️', 'Άλλο')];
String polIcon(J p) => polKinds.firstWhere((k) => k.$1 == p['kind'], orElse: () => polKinds[4]).$2;

class YearAgg {
  final byCat = <String, Map<String, List<double>>>{'exp': {}, 'inc': {}, 'expPl': {}, 'incPl': {}};
  final mExp = List.filled(12, 0.0), mInc = List.filled(12, 0.0), mExpNoExtra = List.filled(12, 0.0);
}

class LedgerRow {
  LedgerRow(this.s, this.due, this.paid, this.bal, [this.pays = const []]);
  final String s;
  final double due, paid, bal;
  final List<J> pays;
}

class TenantStatus {
  TenantStatus(this.due, this.paid, this.cls, this.text);
  final double due, paid;
  final String cls, text;
}

class AccRow {
  AccRow(this.date, this.created, {this.snap, this.amount = 0, String text = '', String Function()? textOf, this.kind = '', this.move, this.tx}) : _text = textOf ?? (() => text);
  final String date, created, kind;
  final String Function() _text;
  /// Φτιάχνεται μόνο όταν φαίνεται: τα υπόλοιπα περνούν όλες τις κινήσεις χωρίς να το χρειάζονται
  late final String text = _text();
  final J? snap, move, tx;
  final double amount;
  double bal = 0;
  bool started = false;
  late final String key = '$date|$created';
}

/// Το υπόλοιπο στο τέλος μιας μέρας (ή το τελευταίο), από έτοιμη χρονολογική σειρά
({String date, double balance})? balanceIn(List<AccRow> rows, [String? date]) {
  for (final r in rows.reversed) { if (date == null || le(r.date, date)) return (date: r.date, balance: r.bal); }
  return null;
}
