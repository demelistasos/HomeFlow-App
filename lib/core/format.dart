// HomeFlow · Σταθερές και βοηθητικά (αντίστοιχο του core.js)
import 'dart:math' as math;

const months = ['Ιανουάριος', 'Φεβρουάριος', 'Μάρτιος', 'Απρίλιος', 'Μάιος', 'Ιούνιος', 'Ιούλιος', 'Αύγουστος', 'Σεπτέμβριος', 'Οκτώβριος', 'Νοέμβριος', 'Δεκέμβριος'];
const monthsGen = ['Ιανουαρίου', 'Φεβρουαρίου', 'Μαρτίου', 'Απριλίου', 'Μαΐου', 'Ιουνίου', 'Ιουλίου', 'Αυγούστου', 'Σεπτεμβρίου', 'Οκτωβρίου', 'Νοεμβρίου', 'Δεκεμβρίου'];
const monthsShort = ['Ιαν', 'Φεβ', 'Μάρ', 'Απρ', 'Μάι', 'Ιούν', 'Ιούλ', 'Αύγ', 'Σεπ', 'Οκτ', 'Νοέ', 'Δεκ'];
// Κυριακή πρώτη, όπως το getDay() της JavaScript
const weekdays = ['Κυριακή', 'Δευτέρα', 'Τρίτη', 'Τετάρτη', 'Πέμπτη', 'Παρασκευή', 'Σάββατο'];
const fontScales = [(1.0, 'Κανονικά'), (1.15, 'Μεγάλα'), (1.3, 'Πολύ μεγάλα')];

/// Οι βασικές κατηγορίες ενός νέου αρχείου. Όσα αρχεία υπάρχουν ήδη κρατούν τις δικές τους.
const defaultCategories = [
  ('Σούπερ μάρκετ', '🛒', 'expense'), ('Ρεύμα', '💡', 'expense'), ('Νερό', '💧', 'expense'),
  ('Τηλέφωνο & ίντερνετ', '📞', 'expense'), ('Καύσιμα', '⛽', 'expense'), ('Γιατροί & φάρμακα', '💊', 'expense'),
  ('Έξοδοι', '🍽️', 'expense'), ('Διάφορα', '📦', 'expense'),
  ('Μισθός', '💼', 'income'), ('Άλλα έσοδα', '💶', 'income'),
];
/// Έτοιμες προτάσεις στο παράθυρο «Νέα κατηγορία».
const suggestedCategories = [
  ('Λαϊκή', '🥬', 'expense'), ('Ενοίκιο σπιτιού', '🏠', 'expense'), ('Κοινόχρηστα', '🏢', 'expense'), ('Αυτοκίνητο', '🚗', 'expense'),
  ('Συγκοινωνίες', '🚌', 'expense'), ('Ρούχα', '👕', 'expense'), ('Παιδιά', '🧸', 'expense'), ('Σχολείο & μαθήματα', '📚', 'expense'),
  ('Γυμναστήριο', '🏋️', 'expense'), ('Συνδρομές', '📺', 'expense'), ('Ταξίδια', '✈️', 'expense'), ('Κατοικίδια', '🐾', 'expense'),
  ('Δώρα', '🎁', 'expense'), ('Δάνειο', '🏦', 'expense'), ('Εφορία', '🏛️', 'expense'), ('Ασφάλειες', '🛡️', 'expense'),
  ('Σύνταξη', '👴', 'income'), ('Ενοίκια', '🔑', 'income'), ('Επιδόματα', '📄', 'income'), ('Δεύτερη δουλειά', '🧰', 'income'), ('Τόκοι', '📈', 'income'),
];
const palette = ['#0f766e', '#ca8a04', '#2563eb', '#16a34a', '#db2777', '#7c3aed', '#ea580c', '#b91c1c', '#0891b2', '#65a30d', '#9333ea', '#475569'];

/// Όπως το Math.round της JavaScript: το .5 πάει πάντα προς τα πάνω (και στα αρνητικά).
int jsRound(num n) => (n + 0.5).floor();
double round2(num n) => jsRound((n + 2.220446049250313e-16) * 100) / 100;

const _nbsp = ' ';
String _group(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Αριθμός με ελληνική μορφή, όπως το Intl.NumberFormat('el-GR') της JavaScript: 1.234,56
/// Στρογγυλεύει τη δεκαδική μορφή του αριθμού (π.χ. 1,005 → 1,01), όπως η Intl.
String numFmt(num n, {int decimals = 2, int? minDecimals}) {
  final minD = minDecimals ?? decimals;
  final neg = n < 0;
  var s = n.abs().toDouble().toString();
  if (s.contains('e')) s = n.abs().toDouble().toStringAsFixed(decimals + 8);
  final parts = s.split('.');
  var ipDigits = parts[0], frac = parts.length > 1 ? parts[1] : '';
  // στρογγύλευση «μισό προς τα πάνω» στο ψηφίο decimals
  var digits = (ipDigits + frac.padRight(decimals + 1, '0').substring(0, decimals)).split('').map(int.parse).toList();
  final next = frac.length > decimals ? int.parse(frac[decimals]) : 0;
  if (next >= 5) {
    var k = digits.length - 1;
    while (k >= 0) { if (digits[k] == 9) { digits[k] = 0; k--; } else { digits[k]++; break; } }
    if (k < 0) digits.insert(0, 1);
  }
  final all = digits.join();
  final ipStr = all.substring(0, all.length - decimals);
  var dpStr = all.substring(all.length - decimals);
  while (dpStr.length > minD && dpStr.endsWith('0')) { dpStr = dpStr.substring(0, dpStr.length - 1); }
  final body = _group(int.parse(ipStr.isEmpty ? '0' : ipStr)) + (dpStr.isNotEmpty ? ',$dpStr' : '');
  return (neg ? '-' : '') + body;
}

String eur(num? n) => '${numFmt(n ?? 0)}$_nbsp€';
String eur0(num? n) => '${numFmt(n ?? 0, decimals: 0)}$_nbsp€';
String usd(num? n) => '${numFmt(n ?? 0)}$_nbsp\$';
String int0(num? n) => numFmt(n ?? 0, decimals: 0);
String hrs(num? n) => numFmt(n ?? 0, decimals: 2, minDecimals: 0);

String pad(int n) => n.toString().padLeft(2, '0');

/// Η «τωρινή» ώρα. Στις δοκιμές την ορίζουμε σταθερή.
DateTime Function() clock = DateTime.now;
DateTime get now => clock();

String todayStr() { final d = now; return '${d.year}-${pad(d.month)}-${pad(d.day)}'; }
DateTime parseDay(String s) => DateTime(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), s.length >= 10 ? int.parse(s.substring(8, 10)) : 1, 12);
String dayStr(DateTime d) => '${d.year}-${pad(d.month)}-${pad(d.day)}';
String shiftDay(String s, int days) { final d = parseDay(s); return dayStr(DateTime(d.year, d.month, d.day + days, 12)); }
int jsWeekday(DateTime d) => d.weekday % 7; // 0 = Κυριακή

int yOf(Map t) => int.parse((t['date'] as String).substring(0, 4));
int mOf(Map t) => int.parse((t['date'] as String).substring(5, 7));

String dateLabel(Map t) {
  final y = yOf(t), m = mOf(t);
  if (t['dayKnown'] == false) return '${months[m - 1]} $y';
  final d = parseDay(t['date']);
  return '${weekdays[jsWeekday(d)].substring(0, 3)} ${d.day} ${monthsShort[m - 1]} $y';
}

String shortDate(String d) { final x = parseDay(d); return '${x.day} ${monthsShort[x.month - 1]} ${x.year}'; }

/// Ποσό: δέχεται «45,50», «1.234,56» και αθροίσματα όπως «50+39+12,5».
/// null αν είναι κενό, NaN αν δεν είναι σωστό.
double? parseAmount(String? raw) {
  var s = (raw ?? '').replaceAll('€', '').replaceAll(RegExp(r'\s+'), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) { if (s.contains('.')) s = s.replaceAll('.', ''); s = s.replaceAll(',', '.'); }
  if (!RegExp(r'^[0-9+\-*/().]+$').hasMatch(s)) return double.nan;
  final toks = RegExp(r'\d+(?:\.\d+)?|\.\d+|[-+*/()]').allMatches(s).map((m) => m.group(0)!).toList();
  if (toks.join() != s) return double.nan;
  var i = 0;
  String? peek() => i < toks.length ? toks[i] : null;
  late double Function() expr, term, factor;
  factor = () {
    if (i >= toks.length) throw const FormatException('end');
    final t = toks[i++];
    if (t == '-') return -factor();
    if (t == '+') return factor();
    if (t == '(') { final v = expr(); if (i >= toks.length || toks[i++] != ')') throw const FormatException(')'); return v; }
    final n = double.tryParse(t.startsWith('.') ? '0$t' : t);
    if (n == null) throw const FormatException('num');
    return n;
  };
  term = () { var v = factor(); while (peek() == '*' || peek() == '/') { final op = toks[i++]; final f = factor(); v = op == '*' ? v * f : v / f; } return v; };
  expr = () { var v = term(); while (peek() == '+' || peek() == '-') { final op = toks[i++]; final t = term(); v = op == '+' ? v + t : v - t; } return v; };
  try {
    final v = expr();
    if (i != toks.length || !v.isFinite) return double.nan;
    return round2(v);
  } catch (_) {
    return double.nan;
  }
}

bool isFormula(String? raw) => RegExp(r'[-+*/]').hasMatch((raw ?? '').replaceFirst(RegExp(r'^\s*-'), ''));

final _rnd = math.Random.secure();
String uid() => DateTime.now().millisecondsSinceEpoch.toRadixString(36) + List.generate(6, (_) => _rnd.nextInt(36).toRadixString(36)).join();
