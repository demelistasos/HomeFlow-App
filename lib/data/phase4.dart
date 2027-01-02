// HomeFlow · Φάση 4: χρήματα και λογαριασμοί (money.js, accounts.js, extras.js), η χρονιά (year.js),
// ιστορικό (history.js), κλείσιμο μήνα (monthclose.js), ασφάλειες και τέλη (policies.js).
// Ίδιοι υπολογισμοί με το παλιό HomeFlow· οι σελίδες είναι στο ui/pages, τα παράθυρα στο ui/forms4.dart.
import 'dart:math' as math;

import '../core/format.dart';
import 'currency.dart';
import 'db.dart';
import 'model.dart';
import 'phase3.dart';
import 'tx.dart';

// ======================= βοηθητικά =======================
bool _isDay(String s) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s);
bool _bad(double? v) => v == null || v.isNaN;

/// Ταξινόμηση που κρατάει τη σειρά στα ίσα (όπως το sort της JavaScript)
List<T> stableSorted<T>(Iterable<T> list, int Function(T a, T b) cmp) {
  final l = list.toList();
  final idx = <int>[for (var i = 0; i < l.length; i++) i];
  idx.sort((a, b) { final c = cmp(l[a], l[b]); return c != 0 ? c : a - b; });
  return [for (final i in idx) l[i]];
}

String _fold(String s) {
  const from = 'άέήίόύώϊϋΐΰς', to = 'αεηιουωιυιυσ';
  final low = s.toLowerCase();
  final b = StringBuffer();
  for (final ch in low.split('')) { final i = from.indexOf(ch); b.write(i >= 0 ? to[i] : ch); }
  return b.toString();
}

/// Σύγκριση κειμένων όπως το localeCompare(…, 'el')
int elCompare(String a, String b) { final c = _fold(a).compareTo(_fold(b)); return c != 0 ? c : a.compareTo(b); }

/// parseFloat της JavaScript (αριθμός στην αρχή)
double? jsFloat(String s) {
  final m = RegExp(r'^\s*([+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?)').firstMatch(s);
  return m == null ? null : double.parse(m.group(1)!);
}

// ======================= είδη λογαριασμών =======================
const accKinds = [
  ('current', 'Τρεχούμενοι λογαριασμοί', '🏦'), ('deposit', 'Προθεσμιακές', '🔒'), ('abroad', 'Λογαριασμοί στο εξωτερικό', '🌍'),
  ('funds', 'Αμοιβαία κεφάλαια', '📊'), ('stocks', 'Μετοχές', '📈'), ('cash', 'Μετρητά', '💵'), ('other', 'Άλλα', '📦'),
];
(String, String, String) kindLabel(String? k) => accKinds.firstWhere((x) => x.$1 == k, orElse: () => accKinds.last);
String shortKind(String label) => label.replaceAll('Τρεχούμενοι λογαριασμοί', 'Τρεχούμενοι').replaceAll('Λογαριασμοί στο εξωτερικό', 'Εξωτερικό').replaceAll('Αμοιβαία κεφάλαια', 'Αμοιβαία');
/// Ποσοστό με δύο δεκαδικά, όπως το numFmt του παλιού
String pctStr(num n) => numFmt(n);

const pieColors = [0xFF6366F1, 0xFF10B981, 0xFFF59E0B, 0xFFEC4899, 0xFF0EA5E9, 0xFF8B5CF6, 0xFF94A3B8];

class MoneyTot {
  MoneyTot(this.by, this.all);
  /// Το ποσό κάθε νομίσματος, στο ίδιο το νόμισμα
  final Map<String, double> by;
  /// Όλα μαζί σε ευρώ
  final double all;
  double get eur => by['EUR'] ?? 0;
  double get usd => by['USD'] ?? 0;
}

class AccDiff {
  AccDiff(this.lb, this.prev, this.diff);
  final ({String date, double balance})? lb;
  final J? prev;
  final double diff;
}

class PiePart {
  PiePart(this.k, this.label, this.icon, this.v, this.color);
  final String k, label, icon;
  final double v;
  final int color;
}

class InvestStats {
  InvestStats(this.from, this.put, this.now, this.gain, this.pct);
  final String from;
  final double put, now, gain, pct;
}

class AccMoveDraft {
  AccMoveDraft(this.id, this.k);
  final String id;
  String k, amountStr = '', date = todayStr(), text = '', to = '';
  /// Σε ποιο μέλος πάνε τα λεφτά: μόνο τότε τα βλέπει, αν έχει περιορισμένη πρόσβαση στον λογαριασμό
  String person = '';
}

class AccDraft {
  String? id;
  String bank = '', name = '', owner = '', currency = 'EUR', kind = 'current', amountStr = '', maturity = '';
  bool archived = false;
}

class PolDraft {
  String? id;
  String pk = 'car', name = 'Ασφάλεια αυτοκινήτου', what = '', company = '', number = '', amountStr = '', next = '', cat = '';
  int every = 12;
}

class PersonYear {
  PersonYear(this.who, this.inc, this.exp, this.top);
  final String who;
  final double inc, exp;
  final List<MapEntry<String, double>> top;
}

class HistRow {
  HistRow(this.y, this.e, this.i, this.src);
  final int y;
  final double? e, i;
  final String src;
}

class YearReview {
  YearReview({required this.year, required this.tI, required this.tE, required this.lastE, required this.upto, required this.maxM, required this.minM, required this.monthsN,
      required this.top, required this.big, required this.rentC, required this.rentX, required this.m0, required this.m1, required this.isCur, required this.agg, required this.lastY});
  final int year, upto, monthsN;
  final double tI, tE, lastE, rentC, rentX, m0, m1;
  final ({int i, double v})? maxM, minM;
  final List<({String id, double v})> top;
  final List<J> big;
  final bool isCur;
  final YearAgg agg;
  final List<double>? lastY;
  double get bal => round2(tI - tE);
}

class CloseSummary {
  CloseSummary(this.s, this.y, this.m, this.tI, this.tE, this.pE, this.top, this.unpaid);
  final String s;
  final int y, m;
  final double tI, tE, pE;
  final List<({String id, double v})> top;
  final List<({J t, TenantStatus st})> unpaid;
  double get bal => round2(tI - tE);
}

extension Phase4 on Db {
  // ======================= λογαριασμοί και σύνολα =======================
  double get usdPerEur => truthy(settings['usdPerEur']) ? numOf(settings['usdPerEur']) : 1.16;
  /// Πόσα από αυτό το νόμισμα κάνουν 1 €. null: δεν έχει οριστεί ισοτιμία.
  double? rateOf(String? c) {
    if (c == null || c.isEmpty || c == 'EUR') return 1;
    if (c == 'USD') return usdPerEur;
    final m = settings['rates'];
    final r = m is Map ? numOf(m[c]) : 0.0;
    return r > 0 ? r : null;
  }

  /// Χωρίς ισοτιμία δεν μετράει στα σύνολα (η σελίδα το λέει), αντί να μετρήσει σαν να ήταν ευρώ.
  double toEur(num n, String? c) { final r = rateOf(c); return r == null ? 0 : n / r; }
  String accCur(J a) => truthy(a['currency']) ? strOf(a['currency']) : 'EUR';

  /// Τα νομίσματα που έχουν ανοιχτό λογαριασμό (όχι όσοι φαίνονται μόνο εν μέρει: αυτοί δεν έχουν υπόλοιπο), πρώτο το ευρώ
  List<String> usedCurrencies() {
    final used = {for (final a in openAccounts) if (!isLimited(a)) accCur(a)};
    return [for (final c in currencies) if (used.remove(c.code)) c.code, ...used];
  }
  ({String date, double balance})? lastBal(J a) => accBalanceAt(a);
  double? balAt(J a, String date) => accBalanceAt(a, date)?.balance;

  List<J> get openAccounts => accounts.where((a) => a['archived'] != true).toList();
  List<J> get closedAccounts => accounts.where((a) => a['archived'] == true).toList();
  List<J> cashAccounts() => accounts.where((a) => a['archived'] != true && a['kind'] == 'cash' && a['currency'] == 'EUR').toList();
  List<J> zeroAccounts() => accounts.where((a) => a['archived'] != true && !isLimited(a) && (lastBal(a)?.balance ?? 0).abs() < 0.005).toList();

  /// [lines]: οι έτοιμες σειρές των λογαριασμών, όταν ζητιούνται πολλές ημερομηνίες μαζί
  MoneyTot moneyTotals([String? date, Map<J, List<AccRow>>? lines]) {
    final by = <String, double>{};
    for (final a in accounts) {
      if (a['archived'] == true) continue;
      final b = lines != null ? balanceIn(lines[a] ?? const [], date)?.balance : date != null ? balAt(a, date) : lastBal(a)?.balance;
      if (b == null) continue;
      by[accCur(a)] = (by[accCur(a)] ?? 0) + b;
    }
    return MoneyTot(by, by.entries.fold<double>(0, (s, e) => s + toEur(e.value, e.key)));
  }

  /// Σύνολο σε € στο τέλος κάθε μήνα (οι τελευταίοι 12 μήνες με στοιχεία)
  List<({String s, double v})> moneyChartPts() {
    final dates = [for (final a in accounts) ...[for (final h in listOf(a['history'])) strOf(h['date']), for (final m in listOf(a['moves'])) strOf(m['date'])]]..sort();
    if (dates.isEmpty) return [];
    // μόνο οι μήνες που φαίνονται, και κάθε λογαριασμός διαβάζεται μία φορά
    final end = curYM(), first = dates.first.substring(0, 7), from = addMonths(end, -11);
    final lines = Map<J, List<AccRow>>.identity()..addAll({for (final a in openAccounts) if (!isLimited(a)) a: accTimeline(a)});
    final pts = <({String s, double v})>[
      for (var s = lt(first, from) ? from : first; le(s, end); s = addMonths(s, 1)) (s: s, v: moneyTotals('$s-${pad(lastDay(s))}', lines).all),
    ];
    return pts.length < 2 ? [] : pts;
  }

  /// Ανά τράπεζα (σε €), από το μεγαλύτερο
  List<MapEntry<String, double>> byBank() {
    final m = <String, double>{};
    for (final a in openAccounts) {
      final b = lastBal(a)?.balance ?? 0;
      final k = truthy(a['bank']) ? strOf(a['bank']) : kindLabel(a['kind'] as String?).$2;
      m[k] = (m[k] ?? 0) + toEur(b, a['currency'] as String?);
    }
    return stableSorted(m.entries, (a, b) => b.value.compareTo(a.value));
  }

  /// «από πριν»: από το τελευταίο γραμμένο υπόλοιπο (αν κινήθηκε μετά), αλλιώς από το προηγούμενο γραμμένο
  AccDiff accDiff(J a) {
    final lb = lastBal(a);
    final hs = listOf(a['history']);
    final last = hs.isEmpty ? null : hs.last;
    final moved = lb != null && last != null && (lb.balance - numOf(last['balance'])).abs() > 0.005;
    final prev = moved ? last : (hs.length > 1 ? hs[hs.length - 2] : null);
    return AccDiff(lb, prev, lb != null && prev != null ? lb.balance - numOf(prev['balance']) : 0);
  }

  /// Οι λογαριασμοί ενός είδους, με τη σειρά του παλιού (τράπεζα, μετά σειρά)
  List<J> accountsOfKind(String k) => stableSorted(openAccounts.where((a) => a['kind'] == k), (x, y) {
        final c = elCompare(strOf(x['bank']), strOf(y['bank']));
        return c != 0 ? c : numOf(x['order']).compareTo(numOf(y['order']));
      });

  /// Το σύνολο ενός είδους, χωριστά για κάθε νόμισμα
  Map<String, double> kindSubtotal(String k) {
    final by = <String, double>{};
    for (final a in accountsOfKind(k)) { by[accCur(a)] = (by[accCur(a)] ?? 0) + (lastBal(a)?.balance ?? 0); }
    return by;
  }

  /// Η πίτα «Πού είναι τα χρήματα»
  ({List<PiePart> parts, Map<String, double> foreign, double total}) assetPie() {
    final parts = <PiePart>[];
    for (var i = 0; i < accKinds.length; i++) {
      final (k, label, icon) = accKinds[i];
      double v = 0;
      for (final a in accounts) {
        if (a['archived'] == true || a['kind'] != k) continue;
        final b = lastBal(a);
        if (b != null) v += toEur(b.balance, a['currency'] as String?);
      }
      final p = PiePart(k, label, icon, math.max(0, v), pieColors[i % pieColors.length]);
      if (p.v > 0.5) parts.add(p);
    }
    // από αυτά, πόσα (σε ευρώ) είναι σε κάθε ξένο νόμισμα
    final foreign = <String, double>{};
    for (final a in openAccounts) {
      final cur = accCur(a);
      if (cur != 'EUR') foreign[cur] = (foreign[cur] ?? 0) + math.max(0, toEur(lastBal(a)?.balance ?? 0, cur));
    }
    return (parts: parts, foreign: foreign, total: parts.fold<double>(0, (s, p) => s + p.v));
  }

  /// «Επένδυσα» = πρώτο γραμμένο υπόλοιπο + ό,τι μπήκε/βγήκε μετά. «Κέρδος» = αξία τώρα − επένδυσα.
  InvestStats? accInvestStats(J a) {
    final tl = accTimeline(a);
    final first = tl.where((r) => r.snap != null).firstOrNull;
    if (first == null || tl.isEmpty) return null;
    var put = numOf(first.snap!['balance']);
    for (final r in tl) { if (r.snap == null && r.key.compareTo(first.key) > 0) put += r.amount; }
    final nowV = tl.last.bal;
    final gain = round2(nowV - put);
    return InvestStats(first.date, round2(put), nowV, gain, put != 0 ? gain / put * 100 : 0);
  }

  /// Η πορεία του λογαριασμού: μία τιμή τη μέρα (η τελευταία), οι τελευταίες 40
  List<({String d, double v})> accChartPts(J a) {
    final by = <String, double>{};
    for (final r in accTimeline(a)) { if (r.started) by[r.date] = r.bal; }
    var ds = by.keys.toList()..sort();
    if (ds.length > 40) ds = ds.sublist(ds.length - 40);
    return ds.length < 2 ? [] : [for (final d in ds) (d: d, v: by[d]!)];
  }

  /// «Αύξηση 50 € (+1,2%) από την προηγούμενη φορά»
  ({double d, double? pct})? balDiff(J a, double? amt) {
    final lb = lastBal(a);
    if (lb == null || _bad(amt)) return null;
    final d = amt! - lb.balance;
    return (d: d, pct: lb.balance != 0 ? d / lb.balance * 100 : null);
  }

  /// Το ποσό από ποσοστό: +3,5 % στο τελευταίο υπόλοιπο
  String? balFromPct(J a, String pctStr) {
    final lb = lastBal(a), p = parseAmount(pctStr);
    if (lb == null || _bad(p)) return null;
    return amtStr(round2(lb.balance * (1 + p! / 100)));
  }

  /// «Νέο υπόλοιπο». Επιστρέφει λάθος, ή null και το πριν (για αναίρεση).
  ({String? error, List<dynamic>? before}) saveBal(J a, String amountStr, String date) {
    final amt = parseAmount(amountStr);
    if (_bad(amt)) return (error: 'Γράψτε το υπόλοιπο.', before: null);
    if (!_isDay(date)) return (error: 'Η ημερομηνία δεν είναι σωστή.', before: null);
    final before = List<dynamic>.of((a['history'] as List?) ?? const []);
    final h = [for (final x in before) if ((x as Map)['date'] != date) x];
    h.add(<String, dynamic>{'date': date, 'balance': amt, 'at': DateTime.now().toUtc().toIso8601String()});
    h.sort((x, y) => strOf(x['date']).compareTo(strOf(y['date'])));
    a['history'] = h;
    return (error: null, before: before);
  }

  List<dynamic> _moves(J a) { if (a['moves'] is! List) a['moves'] = <dynamic>[]; return a['moves'] as List; }

  /// Κατάθεση, ανάληψη, μεταφορά. Επιστρέφει λάθος, ή τις κινήσεις που μπήκαν (για αναίρεση).
  ({String? error, List<(J, J)> added}) saveAccMove(AccMoveDraft d) {
    final a = accById(d.id)!;
    final amt = parseAmount(d.amountStr);
    if (_bad(amt) || amt! <= 0) return (error: 'Γράψτε ένα ποσό μεγαλύτερο από 0.', added: const []);
    if (!_isDay(d.date)) return (error: 'Η ημερομηνία δεν είναι σωστή.', added: const []);
    final created = DateTime.now().toUtc().toIso8601String();
    J mk(double amount, String text, {String? pair, String person = ''}) => {'id': 'm${uid()}', 'date': d.date, 'amount': amount, 'text': text, 'kind': d.k, 'created': created, 'pair': ?pair, if (person.isNotEmpty) 'person': person};
    final added = <(J, J)>[];
    if (d.k == 'transfer') {
      final b = accounts.where((x) => x['id'] == d.to).firstOrNull;
      if (b == null) return (error: 'Διαλέξτε λογαριασμό προορισμού.', added: const []);
      final pair = 'p${uid()}';
      final t = d.text.isNotEmpty ? ' – ${d.text}' : '';
      final m1 = mk(-amt, 'Προς ${accLabel(b)}$t', pair: pair), m2 = mk(amt, 'Από ${accLabel(a)}$t', pair: pair, person: d.person);
      _moves(a).add(m1);
      _moves(b).add(m2);
      added..add((a, m1))..add((b, m2));
    } else {
      final m = mk(d.k == 'in' ? amt : -amt, d.text, person: d.k == 'in' ? d.person : '');
      _moves(a).add(m);
      added.add((a, m));
    }
    return (error: null, added: added);
  }

  void undoAccMoves(List<(J, J)> added) { for (final (x, m) in added) { _moves(x).removeWhere((y) => (y as Map)['id'] == m['id']); } }

  /// Διαγραφή κίνησης (και της άλλης μισής, αν είναι μεταφορά)
  void deleteAccMove(J m) {
    for (final x in accounts) {
      if (x['moves'] is! List) continue;
      (x['moves'] as List).removeWhere((y) => (y as Map)['id'] == m['id'] || (truthy(m['pair']) && y['pair'] == m['pair']));
    }
  }

  AccDraft accDraft(J? a) {
    final d = AccDraft();
    if (a == null) return d;
    return d
      ..id = strOf(a['id'])
      ..bank = strOf(a['bank'])
      ..name = strOf(a['name'])
      ..owner = strOf(a['owner'])
      ..currency = strOf(a['currency'])
      ..kind = strOf(a['kind'])
      ..archived = a['archived'] == true
      ..maturity = strOf(a['maturity']);
  }

  /// Νέος λογαριασμός ή αλλαγή στοιχείων
  String? saveAcc(AccDraft d) {
    // Μετρητά: χωρίς τράπεζα· αν δεν γράψατε όνομα, λέγεται «Μετρητά»
    if (d.kind == 'cash') { d.bank = ''; if (d.name.isEmpty) d.name = 'Μετρητά'; }
    if (d.name.isEmpty && d.bank.isEmpty) return 'Γράψτε τράπεζα ή όνομα λογαριασμού.';
    final mat = d.kind == 'deposit' ? d.maturity : '';
    if (d.id != null) {
      final a = accById(d.id)!;
      a..['bank'] = d.bank..['name'] = d.name..['owner'] = d.owner..['currency'] = d.currency..['kind'] = d.kind..['archived'] = d.archived..['maturity'] = mat;
      return null;
    }
    final amt = d.amountStr.isNotEmpty ? parseAmount(d.amountStr) : 0.0;
    if (amt != null && amt.isNaN) return 'Το υπόλοιπο δεν είναι σωστό ποσό.';
    accounts.add({
      'id': 'a${uid()}', 'bank': d.bank, 'name': d.name, 'owner': d.owner, 'currency': d.currency, 'kind': d.kind, 'archived': false, 'maturity': mat,
      'order': accounts.length, 'history': [<String, dynamic>{'date': todayStr(), 'balance': (amt == null || amt == 0) ? 0 : amt}],
    });
    return null;
  }

  List<String> knownBanks() => stableSorted({for (final a in accounts) if (truthy(a['bank'])) strOf(a['bank'])}, elCompare);
  List<String> knownOwners() => {for (final a in accounts) if (truthy(a['owner'])) strOf(a['owner']), for (final p in (settings['persons'] as List?) ?? const []) if (truthy(p)) strOf(p)}.toList();

  void deleteAccHist(J a, int i) { final h = a['history'] as List; if (i >= 0 && i < h.length) h.removeAt(i); }

  /// Κλείνουν όλοι μαζί οι λογαριασμοί με 0 € (πάνε στους «Κλειστούς»)
  List<J> closeZeroAccounts() { final z = zeroAccounts(); for (final a in z) { a['archived'] = true; } return z; }

  /// Λογαριασμός «Μετρητά (πορτοφόλι)»
  J newCashAccount() {
    final a = <String, dynamic>{
      'id': 'a${uid()}', 'bank': '', 'name': 'Μετρητά (πορτοφόλι)', 'owner': '', 'currency': 'EUR', 'kind': 'cash', 'archived': false, 'order': accounts.length,
      'history': [<String, dynamic>{'date': todayStr(), 'balance': 0, 'at': DateTime.now().toUtc().toIso8601String()}], 'moves': <dynamic>[],
    };
    accounts.add(a);
    return a;
  }

  /// Ισοτιμία: 1 € = πόσα από το νόμισμα
  String? setRate(String r, [String c = 'USD']) {
    if (c == 'USD') {
      final v = jsFloat(r.replaceFirst(',', '.'));
      if (v == null || !(v > 0.3 && v < 3)) return 'Η ισοτιμία δεν φαίνεται σωστή.';
      settings['usdPerEur'] = v;
      return null;
    }
    final v = parseRate(r, c);
    if (v == null) return r.trim().isEmpty ? 'Γράψτε την ισοτιμία.' : 'Η ισοτιμία δεν φαίνεται σωστή.';
    final m = settings['rates'];
    settings['rates'] = <String, dynamic>{if (m is Map) ...m.cast<String, dynamic>(), c: v};
    return null;
  }

  // ======================= ασφάλειες και τέλη =======================
  List<J> policiesSorted() => stableSorted(policies, (a, b) => (truthy(a['next']) ? strOf(a['next']) : '9').compareTo(truthy(b['next']) ? strOf(b['next']) : '9'));
  double polYearly() => round2(policies.fold<double>(0, (s, p) => s + numOf(p['amount']) * 12 / (truthy(p['every']) ? numOf(p['every']) : 12)));
  J? polById(String? id) => policies.where((p) => p['id'] == id).firstOrNull;

  String polDefaultCat(String kind) {
    String? find(RegExp re) => categories.where((c) => c['type'] == 'expense' && c['archived'] != true && re.hasMatch(strOf(c['name']))).firstOrNull?['id'] as String?;
    RegExp r(String s) => RegExp(s, caseSensitive: false);
    if (kind == 'car' || kind == 'fee') return find(r(r'αυτοκίν.*(σέρβις|τέλη)|τέλη')) ?? find(r('αυτοκίν')) ?? '';
    return find(r('ασφάλει')) ?? '';
  }

  /// Η επόμενη ημερομηνία πληρωμής (ίδια μέρα, «every» μήνες μετά)
  String nextPolDate(J p) {
    final next = strOf(p['next']);
    if (next.isEmpty) return '';
    final d = parseDay(next);
    final every = truthy(p['every']) ? numOf(p['every']).toInt() : 12;
    final m0 = DateTime(d.year, d.month + every, 1, 12);
    final last = DateTime(m0.year, m0.month + 1, 0).day;
    return dayStr(DateTime(m0.year, m0.month, math.min(d.day, last), 12));
  }

  PolDraft polDraft(J? p) {
    if (p == null) return PolDraft()..cat = polDefaultCat('car');
    return PolDraft()
      ..id = strOf(p['id'])
      ..pk = strOf(p['kind'])
      ..name = strOf(p['name'])
      ..what = strOf(p['what'])
      ..company = strOf(p['company'])
      ..number = strOf(p['number'])
      ..amountStr = truthy(p['amount']) ? amtStr(numOf(p['amount'])) : ''
      ..next = strOf(p['next'])
      ..every = truthy(p['every']) ? numOf(p['every']).toInt() : 12
      ..cat = strOf(p['categoryId']);
  }

  /// Αλλαγή είδους στο παράθυρο: αλλάζει και το όνομα (αν δεν το έγραψε ο χρήστης) και η κατηγορία
  void polKindChange(PolDraft d, String k) {
    final old = polKinds.where((x) => x.$1 == d.pk).firstOrNull;
    if (d.name.isEmpty || (old != null && d.name == old.$3)) d.name = polKinds.where((x) => x.$1 == k).firstOrNull?.$3 ?? '';
    d.pk = k;
    final c = polDefaultCat(k);
    if (c.isNotEmpty) d.cat = c;
    if (k == 'fee') d.every = 12;
  }

  String? savePol(PolDraft d) {
    if (d.name.isEmpty) return 'Γράψτε όνομα (π.χ. «Ασφάλεια αυτοκινήτου»).';
    final amt = d.amountStr.isNotEmpty ? parseAmount(d.amountStr) : null;
    if (d.amountStr.isNotEmpty && _bad(amt)) return 'Το ποσό δεν είναι σωστό.';
    final rec = <String, dynamic>{'kind': d.pk, 'name': d.name, 'what': d.what, 'company': d.company, 'number': d.number, 'amount': (amt == null || amt == 0) ? 0 : amt, 'every': d.every, 'next': d.next, 'categoryId': d.cat};
    if (d.id != null) {
      polById(d.id)!.addAll(rec);
    } else {
      policies.add({'id': 'pl${uid()}', 'attachments': <dynamic>[], ...rec});
    }
    return null;
  }

  /// «✓ Πληρώθηκε»: μπαίνει στα έξοδα (αν θέλει) και η ημερομηνία πάει στην επόμενη φορά
  String? payPol(J p, {required String amountStr, required String date, required bool addExpense}) {
    final amt = parseAmount(amountStr);
    if (_bad(amt) || amt == 0) return 'Γράψτε το ποσό.';
    if (addExpense) {
      if (!truthy(p['categoryId'])) return 'Η ασφάλεια δεν έχει κατηγορία εξόδων. Πατήστε «✎ Αλλαγή» και διαλέξτε κατηγορία, ή αποεπιλέξτε την «Καταχώρηση και στα έξοδα».';
      transactions.add({
        'id': uid(), 'date': date, 'dayKnown': true, 'type': 'expense', 'amount': amt, 'categoryId': p['categoryId'],
        'note': '${p['name']}${truthy(p['what']) ? ' – ${p['what']}' : ''}', 'person': '', 'method': '', 'planned': false, 'tenantId': '', 'recurringId': '',
        'source': 'app', 'created': DateTime.now().toUtc().toIso8601String(),
      });
    }
    if (p['history'] is! List) p['history'] = <dynamic>[];
    (p['history'] as List).add(<String, dynamic>{'date': date, 'amount': amt});
    p['amount'] = amt;
    if (truthy(p['next'])) p['next'] = nextPolDate(p);
    return null;
  }

  void deletePol(J p) => policies.removeWhere((x) => x['id'] == p['id']);

  // ======================= η χρονιά =======================
  List<PersonYear> personYearRows(int year) {
    final by = <String, ({double inc, double exp, Map<String, double> cats})>{};
    for (final t in transactions) {
      if (yOf(t) != year || t['planned'] == true) continue;
      final k = strOf(t['person']);
      final x = by[k] ?? (inc: 0.0, exp: 0.0, cats: <String, double>{});
      final v = numOf(t['amount']);
      if (t['type'] == 'income') {
        by[k] = (inc: x.inc + v, exp: x.exp, cats: x.cats);
      } else {
        final c = strOf(t['categoryId']);
        x.cats[c] = (x.cats[c] ?? 0) + v;
        by[k] = (inc: x.inc, exp: x.exp + v, cats: x.cats);
      }
    }
    final persons = [for (final p in (settings['persons'] as List?) ?? const []) strOf(p)];
    final order = [...persons, ...by.keys.where((k) => k.isNotEmpty && !persons.contains(k)), ''];
    return [
      for (final k in order)
        if (by[k] != null) PersonYear(k, by[k]!.inc, by[k]!.exp, stableSorted(by[k]!.cats.entries, (a, b) => b.value.compareTo(a.value)).take(3).toList()),
    ];
  }

  /// Πρόταση προβλέψεων: όσα ξοδέψαμε πέρσι σε κάθε κατηγορία
  List<({J c, double v})> budgetSuggestions(int y) => [
        for (final c in categories)
          if (c['type'] == 'expense' && c['archived'] != true && !truthy(c['extra']))
            if ((categoryYearTotal(strOf(c['id']), y) ?? 0) > 0) (c: c, v: categoryYearTotal(strOf(c['id']), y)!),
      ];

  /// Βάζει τις προβλέψεις (στρογγυλεμένες στα 10 €). Επιστρέφει τις παλιές (για αναίρεση).
  List<(J, dynamic)> applyBudgets(List<({J c, double v})> sug) {
    final before = [for (final c in categories) (c, c['budget'])];
    for (final s in sug) { s.c['budget'] = jsRound(s.v / 10) * 10; }
    return before;
  }

  YearReview yearReview(int year) {
    final a = yearAgg(year);
    double sumA(Iterable<double> l) => round2(l.fold<double>(0, (x, y) => x + y));
    final tI = sumA(a.mInc), tE = sumA(a.mExp);
    final lastY = monthlyExpensesFor(year - 1);
    final upto = year == now.year ? now.month : 12;
    final lastE = lastY != null ? sumA(lastY.take(upto)) : 0.0;
    final months = [for (var i = 0; i < 12; i++) if (a.mExp[i] > 0) (i: i, v: a.mExp[i])];
    final maxM = months.isEmpty ? null : stableSorted(months, (x, y) => y.v.compareTo(x.v)).first;
    final minM = months.isEmpty ? null : stableSorted(months, (x, y) => x.v.compareTo(y.v)).first;
    final cats = stableSorted([for (final e in a.byCat['exp']!.entries) (id: e.key, v: sumA(e.value))].where((c) => c.v > 0), (x, y) => y.v.compareTo(x.v));
    final big = stableSorted(transactions.where((t) => yOf(t) == year && t['type'] == 'expense' && t['planned'] != true), (x, y) => numOf(y['amount']).compareTo(numOf(x['amount']))).take(5).toList();
    final dr = declRows(year);
    final isCur = year == now.year;
    return YearReview(
      year: year, tI: tI, tE: tE, lastE: lastE, upto: upto, maxM: maxM, minM: minM, monthsN: months.length, top: cats.take(6).toList(), big: big,
      rentC: round2(dr.fold<double>(0, (s, r) => s + r.ours)), rentX: round2(dr.fold<double>(0, (s, r) => s + r.extra)),
      m0: moneyTotals('$year-01-01').all, m1: moneyTotals(isCur ? todayStr() : '$year-12-31').all, isCur: isCur, agg: a, lastY: lastY,
    );
  }

  // ======================= ιστορικό =======================
  List<HistRow> historyRows() {
    final ys = {for (final k in history.keys) if (int.tryParse(k) != null) int.parse(k), ...yearsWithTx()}.toList()..sort();
    return [
      for (final y in ys)
        () {
          final tx = countedTx.where((t) => yOf(t) == y && t['planned'] != true).toList();
          final h = history['$y'] is Map ? history['$y'] as Map : const {};
          final ex = tx.where((t) => t['type'] == 'expense'), inc = tx.where((t) => t['type'] == 'income');
          final e = ex.isNotEmpty ? sum(ex) : (h['expenses'] != null ? numOf(h['expenses']) : null);
          final i = inc.isNotEmpty ? sum(inc) : (h['income'] != null ? numOf(h['income']) : null);
          return HistRow(y, e, i, ex.isNotEmpty || inc.isNotEmpty ? 'HomeFlow' : 'Excel');
        }(),
    ];
  }

  // ======================= κλείσιμο μήνα =======================
  bool hasDataUpTo(String s) => transactions.any((t) => t['planned'] != true && le(strOf(t['date']).substring(0, 7), s));

  CloseSummary closeSummary(String s) {
    final y = int.parse(s.substring(0, 4)), m = int.parse(s.substring(5, 7));
    final tI = sum(txIn(y, m, type: 'income')), tE = sum(txIn(y, m, type: 'expense'));
    final p = addMonths(s, -1);
    final pE = sum(txIn(int.parse(p.substring(0, 4)), int.parse(p.substring(5, 7)), type: 'expense'));
    final by = <String, double>{};
    for (final t in txIn(y, m, type: 'expense')) { final c = strOf(t['categoryId']); by[c] = (by[c] ?? 0) + numOf(t['amount']); }
    final top = [for (final e in stableSorted(by.entries, (a, b) => b.value.compareTo(a.value)).take(3)) (id: e.key, v: round2(e.value))];
    final unpaid = [
      for (final t in tenants)
        if (tenantActiveIn(t, s) && tenantRent(t, s) != 0) (t: t, st: tenantMonthStatus(t, s)),
    ].where((x) => x.st.paid < x.st.due - 0.005).toList();
    return CloseSummary(s, y, m, tI, tE, pE, top, unpaid);
  }

  /// Έλεγχος «κλεισίματος μήνα». Επιστρέφει τη σύνοψη για να φανεί (και πόσοι μήνες ακόμα είχαν μείνει πίσω),
  /// ή null. [changed] = άλλαξαν οι ρυθμίσεις (να αποθηκευτούν).
  ({CloseSummary? sum, int more, bool changed}) monthClose({bool force = false}) {
    if (!force && settings['monthClose'] == false) return (sum: null, more: 0, changed: false);
    final prev = addMonths(curYM(), -1);
    final last = strOf(settings['closedMonth']);
    if (!force && le(prev, last)) return (sum: null, more: 0, changed: false);
    if (!hasDataUpTo(prev)) {
      if (!force) { settings['closedMonth'] = prev; return (sum: null, more: 0, changed: true); }
      return (sum: null, more: 0, changed: false);
    }
    var n = 0;
    for (var s = last.isNotEmpty && !force ? addMonths(last, 1) : prev, g = 0; le(s, prev) && g < 12; s = addMonths(s, 1), g++) { n++; }
    settings['closedMonth'] = prev;
    return (sum: closeSummary(prev), more: n == 0 ? 0 : n - 1, changed: true);
  }
}
