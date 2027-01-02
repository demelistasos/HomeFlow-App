// NIKOnomy · Βρίσκει τα έσοδα και τα έξοδα μέσα σε ένα Excel, όπως κι αν είναι στημένο:
//   · πίνακας με μήνες: μία γραμμή για κάθε κατηγορία και μία στήλη για κάθε μήνα (ή ανάποδα)
//   · λίστα: μία γραμμή για κάθε κίνηση, με ημερομηνία, ποσό, περιγραφή, κατηγορία
// Στη λίστα, αν οι στήλες δεν βρέθηκαν σωστά, τις διορθώνει ο χρήστης ([XlSpec]).
import '../core/format.dart';
import 'db.dart';
import 'excel_read.dart';
import 'tx.dart';

/// Ένα ποσό του Excel
class XlCell {
  XlCell(this.date, this.amount, {this.dayKnown = false, this.note = '', this.person = '', this.asText = false});
  /// «2026-03-12»· χωρίς [dayKnown] ξέρουμε μόνο τον μήνα
  final String date;
  final bool dayKnown;
  final double amount;
  final String note, person;
  /// Γραμμένο ως κείμενο (π.χ. «10+20» χωρίς «=»): το Excel δεν το μετράει στο σύνολο
  final bool asText;
  String get ym => date.substring(0, 7);
  int get month => int.parse(date.substring(5, 7));
}

/// Όσα πάνε μαζί σε μία κατηγορία
class XlRow {
  XlRow(this.label, this.income, this.cells);
  final String label;
  final bool income;
  final List<XlCell> cells;
  String get type => income ? 'income' : 'expense';
}

/// Τι δείχνει κάθε στήλη μιας λίστας
enum XlRole {
  date('Ημερομηνία ή μήνας'), amount('Ποσό'), income('Έσοδα'), expense('Έξοδα'), type('Έσοδο ή έξοδο'), category('Κατηγορία'), note('Περιγραφή'), person('Πρόσωπο');
  const XlRole(this.label);
  final String label;
}

/// Τι είναι τα ποσά, όταν δεν το λέει κάποια στήλη
enum XlKind { expense, income, signed }

class XlSpec {
  const XlSpec(this.first, this.cols, {this.kind = XlKind.expense, required this.ym});
  /// Η πρώτη γραμμή με κινήσεις (από το 0)
  final int first;
  final Map<XlRole, int> cols;
  final XlKind kind;
  /// Ο μήνας όλων, όταν δεν υπάρχει στήλη ημερομηνίας
  final String ym;

  XlSpec copy({Map<XlRole, int>? cols, XlKind? kind, String? ym}) => XlSpec(first, cols ?? this.cols, kind: kind ?? this.kind, ym: ym ?? this.ym);
  bool get hasAmount => cols.containsKey(XlRole.amount) || cols.containsKey(XlRole.income) || cols.containsKey(XlRole.expense);
  bool get needsKind => cols.containsKey(XlRole.amount) && !cols.containsKey(XlRole.type);
}

class XlTable {
  XlTable(this.sheet, this.year, this.rows, {this.totals = const {}, this.spec, this.skipped = 0});
  final XlSheet sheet;
  final int year;
  final List<XlRow> rows;
  /// Το σύνολο εξόδων που γράφει το ίδιο το Excel, ανά μήνα
  final Map<int, double> totals;
  /// Μόνο σε λίστα
  final XlSpec? spec;
  /// Γραμμές με ποσό που δεν έχουν ημερομηνία
  final int skipped;

  double sum(int month) => round2(rows.where((r) => !r.income).expand((r) => r.cells).where((c) => c.month == month).fold<double>(0, (a, c) => a + c.amount));

  /// Μήνες όπου το σύνολο του Excel δεν βγαίνει από τις γραμμές του: (μήνας, σύνολο, άθροισμα γραμμών)
  List<(int, double, double)> get mismatches => [
        for (final e in totals.entries) if ((e.value - sum(e.key)).abs() > .01) (e.key, e.value, sum(e.key)),
      ];
}

// ======================= κείμενα, μήνες, ημερομηνίες, ποσά =======================
/// Τα λατινικά γράμματα που μοιάζουν με ελληνικά γίνονται ελληνικά («MAI» → «ΜΑΙ»)
String foldGreek(String s) {
  const lat = 'ABEZHIKMNOPTYX', gr = 'ΑΒΕΖΗΙΚΜΝΟΡΤΥΧ';
  final up = normS(s).toUpperCase();
  return up.split('').map((c) { final i = lat.indexOf(c); return i < 0 ? c : gr[i]; }).join().replaceAll(RegExp(r'\s+'), ' ').trim();
}

final _stems = [for (final m in monthsShort) foldGreek(m).substring(0, 3)];
final _latin = [for (final m in ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec']) foldGreek(m)];

/// Ο μήνας που λέει ένα κείμενο (0-11), ή null
int? monthIn(String s) {
  final t = foldGreek(s);
  if (t.length < 3 || t.length > 20 || !RegExp(r'^[^\d]+[\s.\-/]*(\d{2}|\d{4})?$').hasMatch(t)) return null;
  if (t.startsWith('ΙΟΥΝ')) return 5;
  if (t.startsWith('ΙΟΥΛ')) return 6;
  final i = _stems.indexWhere(t.startsWith);
  return i >= 0 && i != 5 && i != 6 ? i : _latin.indexWhere(t.startsWith) >= 0 ? _latin.indexWhere(t.startsWith) : null;
}

int? _yearIn(String s) => int.tryParse(RegExp(r'(?<!\d)20\d\d(?!\d)').firstMatch(s)?[0] ?? '');

/// Ημερομηνία κελιού: («2026-03-12», ξέρουμε τη μέρα)
(String, bool)? dateIn(Object? v, {required int year, bool d1904 = false}) {
  (String, bool)? ok(int y, int m, [int? d]) {
    if (y < 100) y += 2000;
    if (y < 1990 || y > 2100 || m < 1 || m > 12 || (d != null && (d < 1 || d > lastDay(ymOf(y, m))))) return null;
    return ('${ymOf(y, m)}-${pad(d ?? 1)}', d != null);
  }
  if (v is double) {
    if (v < 30000 || v > 75000) return null;
    final d = DateTime(1899, 12, 30 + v.floor() + (d1904 ? 1462 : 0), 12);
    return ok(d.year, d.month, d.day);
  }
  final s = strOf(v).trim();
  var m = RegExp(r'^(\d{4})[-/.](\d{1,2})(?:[-/.](\d{1,2}))?(?:[T ].*)?$').firstMatch(s);
  if (m != null) return ok(int.parse(m[1]!), int.parse(m[2]!), int.tryParse(m[3] ?? ''));
  m = RegExp(r'^(\d{1,2})\s*[-/.]\s*(\d{1,2})\s*[-/.]\s*(\d{4}|\d{2})(?: .*)?$').firstMatch(s);
  if (m != null) return ok(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
  m = RegExp(r'^(\d{1,2})[-/.](\d{4})$').firstMatch(s);
  if (m != null) return ok(int.parse(m[2]!), int.parse(m[1]!));
  // «12 Μαρτίου 2026», «Μάρ 2026», «Μάρτιος»
  m = RegExp(r'^(?:(\d{1,2})[\s\-/.]+)?([^\d\s\-/.]+)[\s\-/.]*(\d{4}|\d{2})?$').firstMatch(s);
  final i = m == null ? null : monthIn(m[2]!);
  return i == null ? null : ok(int.tryParse(m![3] ?? '') ?? year, i + 1, int.tryParse(m[1] ?? ''));
}

/// Ποσό κελιού: αριθμός, ή κείμενο όπως «17,30 €», «1.234,56», «1,234.56», «10+20»
double? amountIn(Object? v) {
  if (v is double) return round2(v);
  if (v is! String) return null;
  var s = v.replaceAll(RegExp(r'[€\s]|EUR|ευρώ|ευρω', caseSensitive: false), '').replaceAll('−', '-').replaceFirst(RegExp(r'^=?\+?'), '');
  if (s.endsWith('-') && s.length > 1) s = '-${s.substring(0, s.length - 1)}';
  if (RegExp(r'^-?\d{1,3}(,\d{3})+\.\d+$').hasMatch(s)) s = s.replaceAll(',', '');
  if (RegExp(r'^-?\d{1,3}(\.\d{3})+$').hasMatch(s)) s = s.replaceAll('.', '');
  final x = parseAmount(s);
  return x == null || x.isNaN ? null : x;
}

/// Το σχόλιο σε μία γραμμή, χωρίς το όνομα που βάζει μόνο του το Excel στην αρχή
String cleanNote(String? s) {
  final lines = [for (final l in (s ?? '').split(RegExp(r'[\r\n]+'))) l.replaceAll(RegExp(r'\s+'), ' ').trim()]..removeWhere((l) => l.isEmpty);
  if (lines.isNotEmpty && lines.first.endsWith(':')) lines.removeAt(0);
  return lines.join(' · ');
}

// ======================= εύρεση =======================
/// Ό,τι μοιάζει με έσοδα και έξοδα, πρώτα το πιο πιθανό.
/// Αν δεν βρεθεί τίποτα, δίνει το πρώτο φύλλο με ποσά χωρίς στήλες, για να τις δείξει ο χρήστης.
List<XlTable> findTables(List<XlSheet> sheets) {
  final out = <(int, int, XlTable)>[];
  void add(int score, XlTable t) {
    final name = foldGreek(t.sheet.name);
    out.add((score + (name.contains('ΕΞΟΔΑ') || name.contains('ΕΣΟΔΑ') ? 4 : 0), t.rows.fold(0, (a, r) => a + r.cells.length), t));
  }
  for (final s in sheets) {
    final grids = _grids(s);
    if (grids.isNotEmpty) {
      for (final t in grids) { add(4 + (t.totals.isNotEmpty ? 2 : 0) + (t.rows.any((x) => x.income) ? 1 : 0), t); }
      continue;
    }
    final head = _specByHeader(s), list = head == null ? null : readList(s, head);
    if (list != null && list.rows.isNotEmpty) { add(head!.cols.containsKey(XlRole.date) ? 4 : 3, list); continue; }
    final flipped = _grids(s.flipped());
    if (flipped.isNotEmpty) { for (final t in flipped) { add(4, t); } continue; }
    final plain = _specByContent(s), t = plain == null ? null : readList(s, plain);
    if (t != null && t.rows.isNotEmpty) add(plain!.cols.containsKey(XlRole.date) ? 2 : 1, t);
  }
  if (out.isEmpty) {
    final s = sheets.where((s) => s.cells.values.any((v) => amountIn(v) != null)).firstOrNull;
    return [if (s != null) XlTable(s, now.year, const [], spec: XlSpec(0, const {}, ym: _sheetMonth(s)))];
  }
  final idx = {for (final (i, x) in out.indexed) x: i};
  out.sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : a.$2 != b.$2 ? b.$2 - a.$2 : idx[a]! - idx[b]!);
  return [for (final (_, _, t) in out) t];
}

/// Ο μήνας από το όνομα του φύλλου («Μάρτιος 2026»), αλλιώς ο τωρινός
String _sheetMonth(XlSheet s) {
  final m = s.name.split(RegExp(r'[\s_\-.]+')).map(monthIn).nonNulls.firstOrNull;
  return m == null ? curYM() : ymOf(_yearIn(s.name) ?? now.year, m + 1);
}

// ======================= πίνακας με μήνες =======================
List<XlTable> _grids(XlSheet s) {
  final out = <XlTable>[];
  for (var r = 0; r < s.rows; r++) {
    for (var c = 1; c + 2 < s.cols; c++) {
      final m0 = _headMonth(s, r, c);
      if (m0 == null) continue;
      var n = 1;
      while (m0 + n < 12 && _headMonth(s, r, c + n) == m0 + n) { n++; }
      if (n < 3) continue;
      final t = _grid(s, r, c, m0, n);
      if (t != null) out.add(t);
      c += n - 1;
    }
  }
  return out;
}
int? _headMonth(XlSheet s, int r, int c) { final v = s.cells[(r, c)]; return v is String ? monthIn(v.trim()) : null; }

XlTable? _grid(XlSheet s, int head, int first, int m0, int n) {
  // τα ονόματα των γραμμών: η πιο κοντινή στήλη αριστερά από τον πρώτο μήνα που έχει κείμενο
  var labels = first - 1;
  while (labels > 0 && !List.generate(6, (i) => s.cells[(head + 1 + i, labels)]).any((v) => v is String && v.trim().isNotEmpty)) { labels--; }
  var year = _yearIn(s.text(head, first + n)) ?? _yearIn(s.text(head, first)) ?? _yearIn(s.name);
  final y0 = year;

  final expense = <XlRow>[], income = <XlRow>[], tentative = <XlRow>[];
  // η χρονιά μπορεί να φανεί αργότερα, στο σύνολο: τα ποσά κρατιούνται με τον μήνα τους
  final raw = <XlRow, List<(int, double, String, bool)>>{};
  Map<int, double>? totals;
  var inc = false, afterTotal = false, closed = false, blank = 0;
  for (var r = head + 1; r < s.rows; r++) {
    final label = s.text(r, labels).replaceAll(RegExp(r'\s+'), ' '), f = foldGreek(label);
    final cells = <(int, double, String, bool)>[];
    for (var i = 0; i < n; i++) {
      final v = s.cells[(r, first + i)], x = amountIn(v);
      if (x != null && x != 0) cells.add((m0 + i + 1, x, cleanNote(s.notes[(r, first + i)]), v is String));
    }
    if (f.isEmpty) { if (cells.isEmpty && ++blank > 3) break; continue; }
    blank = 0;
    if (cells.isEmpty && monthIn(s.text(r, first)) != null) break; // αρχίζει άλλος πίνακας
    if (RegExp(r'^[\d.,]+$').hasMatch(f)) { closed = true; continue; } // «2025»: σύνολα άλλης χρονιάς
    final y = _yearIn(f), other = y != null && y0 != null && y != y0;
    XlRow row(bool income) { final x = XlRow(label, income, []); raw[x] = cells; return x; }
    if (f.startsWith('ΥΠΟΛΟΙΠ')) {
      income.addAll(tentative);
      tentative.clear();
      if (expense.isNotEmpty) break;
      continue;
    }
    if (RegExp(r'^(ΕΞΟΔΑ|ΣΥΝΟΛ)').hasMatch(f)) {
      if (cells.isEmpty) { inc = false; afterTotal = false; closed = false; continue; }
      if (other) { closed = true; continue; }
      if (!inc && totals == null && (y != null || !closed) && expense.isNotEmpty) {
        totals = {for (var i = 0; i < n; i++) if (s.cells[(r, first + i)] case final double v) m0 + i + 1: round2(v)};
        year ??= y;
        afterTotal = true;
        closed = false;
      }
      continue;
    }
    if (f.startsWith('ΕΣΟΔΑ')) {
      if (cells.isEmpty) { inc = true; afterTotal = false; closed = false; tentative.clear(); continue; }
      if (other) { closed = true; continue; }
      if (income.isEmpty && tentative.isEmpty && !closed) income.add(row(true));
      continue;
    }
    if (closed || cells.isEmpty) continue;
    if (inc) { income.add(row(true)); } else if (afterTotal) { tentative.add(row(true)); } else { expense.add(row(false)); }
  }
  final rows = [...expense, ...income];
  // ένας πίνακας που λέγεται «Έσοδα» έχει μόνο έσοδα
  final allIncome = income.isEmpty && foldGreek(s.name).contains('ΕΣΟΔΑ') && !foldGreek(s.name).contains('ΕΞΟΔΑ');
  if (rows.isEmpty || rows.length < 2 && n < 6) return null;
  final yy = year ?? now.year;
  return XlTable(s, yy, [
    for (final r in rows)
      XlRow(r.label, r.income || allIncome, [for (final (m, x, note, text) in raw[r]!) XlCell('${ymOf(yy, m)}-01', x, note: note, asText: text)]),
  ], totals: allIncome ? const {} : totals ?? const {});
}

// ======================= λίστα κινήσεων =======================
const _words = <XlRole, List<String>>{
  XlRole.date: ['ημερομ', 'ημ/νια', 'ημνια', 'ημ.', 'ημερα', 'date', 'μηνασ', 'month'],
  XlRole.income: ['εσοδ', 'πιστωσ', 'καταθεσ', 'εισπραξ', 'income', 'credit'],
  XlRole.expense: ['εξοδ', 'χρεωσ', 'αναληψ', 'πληρωμ', 'expense', 'debit'],
  XlRole.amount: ['ποσο', 'αξια', 'ευρω', '€', 'κοστοσ', 'τιμη', 'amount', 'price'],
  XlRole.category: ['κατηγορ', 'category'],
  XlRole.type: ['τυποσ', 'ειδοσ', 'type', 'κινηση'],
  XlRole.note: ['περιγραφ', 'αιτιολογ', 'σημειωσ', 'σχολι', 'παρατηρ', 'description', 'note', 'καταστημα', 'τι '],
  XlRole.person: ['προσωπ', 'ποιοσ', 'person'],
};
final _folded = {for (final e in _words.entries) e.key: [for (final w in e.value) foldGreek(w)]};
const _money = {XlRole.amount, XlRole.income, XlRole.expense};

bool _says(String s, XlRole income) => _folded[income]!.any(foldGreek(s).startsWith);

XlSpec? _specByHeader(XlSheet s) {
  for (var r = 0; r < s.rows && r < 40; r++) {
    final cols = <XlRole, int>{};
    for (var c = 0; c < s.cols; c++) {
      final v = s.cells[(r, c)];
      if (v is! String || v.trim().length > 30) continue;
      final f = foldGreek(v);
      final role = _folded.entries.where((e) => e.value.any(f.startsWith)).firstOrNull?.key;
      if (role == null || cols.containsKey(role)) continue;
      if (_money.contains(role) && !_column(s, r + 1, c).any((x) => amountIn(x) != null)) {
        // «Έξοδο» πάνω από ονόματα: είναι η περιγραφή, όχι το ποσό
        if (_column(s, r + 1, c).isNotEmpty) cols.putIfAbsent(XlRole.note, () => c);
        continue;
      }
      cols[role] = c;
    }
    if (cols.length < 2 || !cols.keys.any(_money.contains)) continue;
    // «Είδος» είναι κατηγορία όταν δεν γράφει «έσοδο» και «έξοδο»
    if (cols[XlRole.type] case final c? when !_column(s, r + 1, c).any((x) => _says('$x', XlRole.income) || _says('$x', XlRole.expense))) {
      cols.remove(XlRole.type);
      cols.putIfAbsent(cols.containsKey(XlRole.category) ? XlRole.note : XlRole.category, () => c);
    }
    // στήλη με κείμενα που δεν αναγνωρίσαμε το όνομά της
    if (!cols.containsKey(XlRole.note) && !cols.containsKey(XlRole.category)) {
      for (var c = 0; c < s.cols; c++) {
        final all = _column(s, r + 1, c);
        if (!cols.containsValue(c) && all.isNotEmpty && all.where((v) => v is String && amountIn(v) == null && monthIn(v) == null).length * 2 > all.length) { cols[XlRole.note] = c; break; }
      }
    }
    if (cols.containsKey(XlRole.income) && cols.containsKey(XlRole.expense)) cols.remove(XlRole.amount);
    return _withKind(s, XlSpec(r + 1, cols, ym: _sheetMonth(s)));
  }
  return null;
}

/// Χωρίς επικεφαλίδες: από το τι έχει μέσα κάθε στήλη
XlSpec? _specByContent(XlSheet s) {
  final cols = <XlRole, int>{};
  for (var c = 0; c < s.cols; c++) {
    final all = _column(s, 0, c);
    if (all.length < 2) continue;
    bool most(bool Function(Object) f) => all.where(f).length * 10 >= all.length * 7;
    if (most((v) => (v is String || v is double && v == v.floorToDouble() && v > 36500) && dateIn(v, year: now.year, d1904: s.date1904) != null)) { cols.putIfAbsent(XlRole.date, () => c); }
    else if (most((v) => amountIn(v) != null)) { cols.putIfAbsent(XlRole.amount, () => c); }
    else if (most((v) => v is String)) { cols.putIfAbsent(cols.containsKey(XlRole.note) ? XlRole.category : XlRole.note, () => c); }
  }
  if (!cols.containsKey(XlRole.amount) || cols.length < 2) return null;
  return _withKind(s, XlSpec(0, cols, ym: _sheetMonth(s)));
}

List<Object> _column(XlSheet s, int from, int c) => [for (var r = from; r < s.rows; r++) ?s.cells[(r, c)]]..removeWhere((v) => v is String && v.trim().isEmpty);

XlSpec _withKind(XlSheet s, XlSpec x) {
  final c = x.cols[XlRole.amount];
  if (c == null) return x;
  final all = [for (final v in _column(s, x.first, c)) ?amountIn(v)], neg = all.where((v) => v < 0).length;
  // λίγα αρνητικά ανάμεσα σε έξοδα είναι επιστροφές, όχι πρόσημο
  if (neg * 4 >= all.length - neg && neg > 0) return x.copy(kind: XlKind.signed);
  final name = foldGreek(s.name);
  return x.copy(kind: name.contains('ΕΣΟΔΑ') && !name.contains('ΕΞΟΔΑ') ? XlKind.income : XlKind.expense);
}

/// Διαβάζει τη λίστα με τις στήλες που λέει το [x]
XlTable readList(XlSheet s, XlSpec x) {
  Object? at(int r, XlRole k) => x.cols[k] == null ? null : s.cells[(r, x.cols[k]!)];
  String text(int r, XlRole k) => x.cols[k] == null ? '' : s.text(r, x.cols[k]!).replaceAll(RegExp(r'\s+'), ' ');
  // «−30» στη στήλη των εξόδων είναι έξοδο 30, αν όλα εκεί είναι αρνητικά
  bool negative(XlRole k) {
    if (x.cols[k] == null) return false;
    final all = [for (final v in _column(s, x.first, x.cols[k]!)) ?amountIn(v)].where((v) => v != 0);
    return all.isNotEmpty && all.every((v) => v < 0);
  }
  final flip = {for (final k in _money) k: negative(k)};
  final year = int.parse(x.ym.substring(0, 4)), byDate = x.cols.containsKey(XlRole.date);
  final groups = <String, XlRow>{};
  (String, bool)? last;
  var skipped = 0;
  for (var r = x.first; r < s.rows; r++) {
    final cat = text(r, XlRole.category), note = text(r, XlRole.note);
    if ([cat, note, text(r, XlRole.date)].any((v) => RegExp('^(ΣΥΝΟΛ|ΥΠΟΛΟΙΠ|ΤΟΤΑL)').hasMatch(foldGreek(v)))) continue;
    if (List.generate(s.cols, (c) => s.cells[(r, c)]).any((v) => v is String && foldGreek(v).startsWith('ΠΡΟΓΡΑΜΜΑΤΙΣΜΕΝ'))) continue; // από δική μας εξαγωγή
    var d = byDate ? dateIn(at(r, XlRole.date), year: year, d1904: s.date1904) : ('${x.ym}-01', false);
    if (d == null && text(r, XlRole.date).isEmpty) {
      // χωρίς μέρα, αλλά με τον μήνα σε δική του στήλη
      for (var c = 0; c < s.cols && d == null; c++) {
        final v = s.cells[(r, c)];
        if (v is String && !x.cols.containsValue(c) && monthIn(v.trim()) != null) d = dateIn(v, year: last == null ? year : int.parse(last.$1.substring(0, 4)));
      }
    }
    if (d != null) last = d;
    final found = <(bool, double)>[];
    for (final k in _money) {
      var v = amountIn(at(r, k));
      if (v == null || v == 0) continue;
      if (flip[k]! && (k != XlRole.amount || x.kind != XlKind.signed)) v = -v;
      final type = text(r, XlRole.type);
      final (bool income, double value) = switch (k) {
        XlRole.income => (true, v),
        XlRole.expense => (false, v),
        _ when _says(type, XlRole.income) => (true, v.abs()),
        _ when _says(type, XlRole.expense) => (false, v.abs()),
        _ when x.kind == XlKind.signed => (v > 0, v.abs()),
        _ => (x.kind == XlKind.income, v),
      };
      found.add((income, value));
    }
    if (found.isEmpty) continue;
    if (last == null) { skipped++; continue; }
    // κενή ημερομηνία: ίδια με την από πάνω. Αν όμως γράφει κάτι που δεν είναι ημερομηνία, δεν μαντεύουμε.
    if (d == null && text(r, XlRole.date).isNotEmpty) { skipped++; continue; }
    for (final (income, v) in found) {
      final label = cat.isNotEmpty ? cat : note;
      groups.putIfAbsent('$income|${foldGreek(label)}', () => XlRow(label, income, []))
          .cells.add(XlCell(last.$1, v, dayKnown: last.$2, note: cat.isNotEmpty ? note : '', person: text(r, XlRole.person)));
    }
  }
  return XlTable(s, year, groups.values.toList(), spec: x, skipped: skipped);
}
