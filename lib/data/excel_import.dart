// NIKOnomy · Πέρασμα από δικό σας Excel: πίνακας με μία γραμμή για κάθε κατηγορία και μία στήλη για κάθε μήνα.
//
// Κάθε ποσό συγκρίνεται με ό,τι υπάρχει ήδη στην εφαρμογή για τον ίδιο μήνα και κατηγορία.
// Εδώ δεν γράφεται τίποτα μέχρι το [ExcelImport.apply].
import 'dart:convert';

import '../core/format.dart';
import 'db.dart';
import 'excel_read.dart';
import 'phase5.dart';
import 'tx.dart';

// ======================= ο πίνακας μέσα στο φύλλο =======================
/// Ένα ποσό του πίνακα
class XlCell {
  XlCell(this.month, this.amount, {this.note = '', this.asText = false});
  final int month; // 1-12
  final double amount;
  /// Το σχόλιο του κελιού
  final String note;
  /// Γραμμένο ως κείμενο (π.χ. «10+20» χωρίς «=»): το Excel δεν το μετράει στο σύνολο
  final bool asText;
}

class XlRow {
  XlRow(this.row, this.label, this.income, this.cells);
  final int row; // όπως το δείχνει το Excel, από το 1
  final String label;
  final bool income;
  final List<XlCell> cells;
  String get type => income ? 'income' : 'expense';
}

class XlTable {
  XlTable(this.sheet, this.year, this.rows, this.totals);
  final String sheet;
  final int year;
  final List<XlRow> rows;
  /// Το σύνολο εξόδων που γράφει το ίδιο το Excel, ανά μήνα
  final Map<int, double> totals;

  double sum(int month, {bool income = false}) => round2(rows.where((r) => r.income == income).expand((r) => r.cells).where((c) => c.month == month).fold<double>(0, (a, c) => a + c.amount));

  /// Μήνες όπου το σύνολο του Excel δεν βγαίνει από τις γραμμές του: (μήνας, σύνολο, άθροισμα γραμμών)
  List<(int, double, double)> get mismatches => [
        for (final e in totals.entries) if ((e.value - sum(e.key)).abs() > .01) (e.key, e.value, sum(e.key)),
      ];
}

/// Τα λατινικά γράμματα που μοιάζουν με ελληνικά γίνονται ελληνικά («MAI» → «ΜΑΙ»)
String foldGreek(String s) {
  const lat = 'ABEZHIKMNOPTYX', gr = 'ΑΒΕΖΗΙΚΜΝΟΡΤΥΧ';
  final up = normS(s).toUpperCase();
  return up.split('').map((c) { final i = lat.indexOf(c); return i < 0 ? c : gr[i]; }).join().replaceAll(RegExp(r'\s+'), ' ').trim();
}

final _monthStems = [for (final m in monthsShort) foldGreek(m).substring(0, 3)];
bool _isMonth(String s, int i) {
  final t = foldGreek(s);
  // «ΜΑΙ» και «ΜΑΪ», «ΙΟΥΝ» και «ΙΟΥΛ»
  return i == 5 || i == 6 ? t.startsWith(i == 5 ? 'ΙΟΥΝ' : 'ΙΟΥΛ') : t.startsWith(_monthStems[i]);
}

int? _yearIn(String s) => int.tryParse(RegExp(r'(?<!\d)20\d\d(?!\d)').firstMatch(s)?[0] ?? '');

/// Όλοι οι πίνακες μηνών του αρχείου, πρώτα αυτός που μοιάζει με τα έξοδα της χρονιάς
List<XlTable> findTables(List<XlSheet> sheets) {
  final out = <(int, XlTable)>[];
  for (final s in sheets) {
    for (var r = 0; r < s.rows; r++) {
      for (var c = 1; c + 11 < s.cols; c++) {
        if (!_isMonth(s.text(r, c), 0) || ![for (var i = 1; i < 12; i++) i].every((i) => _isMonth(s.text(r, c + i), i))) continue;
        final t = _table(s, r, c);
        if (t == null) continue;
        out.add(((foldGreek(s.name).contains('ΕΞΟΔΑ') ? 4 : 0) + (t.totals.isNotEmpty ? 2 : 0) + (t.rows.any((x) => x.income) ? 1 : 0), t));
      }
    }
  }
  final idx = {for (final (i, x) in out.indexed) x: i};
  out.sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : idx[a]! - idx[b]!);
  return [for (final (_, t) in out) t];
}

XlTable? _table(XlSheet s, int head, int first) {
  // τα ονόματα των γραμμών: η πιο κοντινή στήλη αριστερά από τον Ιανουάριο που έχει κείμενο
  var labels = first - 1;
  while (labels > 0 && !List.generate(6, (i) => s.cells[(head + 1 + i, labels)]).any((v) => v is String && v.trim().isNotEmpty)) { labels--; }
  final headYear = _yearIn(s.text(head, first + 12));
  var year = headYear ?? _yearIn(s.name);

  final expense = <XlRow>[], income = <XlRow>[], tentative = <XlRow>[];
  Map<int, double>? totals;
  var inc = false, afterTotal = false, closed = false, blank = 0;
  for (var r = head + 1; r < s.rows; r++) {
    final label = s.text(r, labels).replaceAll(RegExp(r'\s+'), ' '), f = foldGreek(label);
    final cells = [
      for (var i = 0; i < 12; i++)
        ?_cell(s, r, first + i, i + 1),
    ];
    if (f.isEmpty) { if (cells.isEmpty && ++blank > 3) break; continue; }
    blank = 0;
    if (RegExp(r'^[\d.,]+$').hasMatch(f)) { closed = true; continue; } // «2025»: σύνολα άλλης χρονιάς
    final y = _yearIn(f), other = y != null && year != null && y != year;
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
        totals = {for (var i = 0; i < 12; i++) if (s.cells[(r, first + i)] case final double v) i + 1: round2(v)};
        year ??= y;
        afterTotal = true;
        closed = false;
      }
      continue;
    }
    if (f.startsWith('ΕΣΟΔΑ')) {
      if (cells.isEmpty) { inc = true; afterTotal = false; closed = false; tentative.clear(); continue; }
      if (other) { closed = true; continue; }
      if (income.isEmpty && tentative.isEmpty && !closed) income.add(XlRow(r + 1, label, true, cells));
      continue;
    }
    if (closed || cells.isEmpty) continue;
    if (inc) { income.add(XlRow(r + 1, label, true, cells)); }
    else if (afterTotal) { tentative.add(XlRow(r + 1, label, true, cells)); }
    else { expense.add(XlRow(r + 1, label, false, cells)); }
  }
  if (expense.length + income.length < 2) return null;
  return XlTable(s.name, year ?? now.year, [...expense, ...income], totals ?? const {});
}

XlCell? _cell(XlSheet s, int r, int c, int month) {
  final v = s.cells[(r, c)];
  final x = v is double ? round2(v) : v is String ? parseAmount(v.replaceFirst(RegExp(r'^\s*=?\s*\+?'), '')) : null;
  if (x == null || x.isNaN || x == 0) return null;
  return XlCell(month, x, note: cleanNote(s.notes[(r, c)]), asText: v is String);
}

/// Το σχόλιο σε μία γραμμή, χωρίς το όνομα που βάζει μόνο του το Excel στην αρχή
String cleanNote(String? s) {
  final lines = [for (final l in (s ?? '').split(RegExp(r'[\r\n]+'))) l.replaceAll(RegExp(r'\s+'), ' ').trim()]..removeWhere((l) => l.isEmpty);
  if (lines.isNotEmpty && lines.first.endsWith(':')) lines.removeAt(0);
  return lines.join(' · ');
}

// ======================= σύγκριση με την εφαρμογή =======================
enum XlState {
  fresh, // δεν υπάρχει στην εφαρμογή
  same, // υπάρχει, με το ίδιο ποσό
  less, // η εφαρμογή έχει λιγότερα: μπορεί να περάσει η διαφορά
  more, // η εφαρμογή έχει περισσότερα
  negative, // αρνητικό ποσό: δεν γράφεται ως κίνηση
}

class XlItem {
  XlItem(this.cell);
  final XlCell cell;
  XlState state = XlState.fresh;
  /// Πόσα έχει ήδη η εφαρμογή για αυτό
  double have = 0;
  /// Τι προτείνουμε, και τι διάλεξε ο χρήστης
  bool auto = false;
  bool? choice;
  /// Να περάσει
  bool get on => can && (choice ?? auto);
  /// Γιατί δεν είναι επιλεγμένο από μόνο του
  String why = '';
  double get add => state == XlState.less ? round2(cell.amount - have) : cell.amount;
  bool get can => state == XlState.fresh || state == XlState.less;
}

class XlLine {
  XlLine(this.row) : items = [for (final c in row.cells) XlItem(c)];
  final XlRow row;
  final List<XlItem> items;
  /// Κατηγορία της εφαρμογής, ή [newCat], ή κενό (δεν ξέρουμε)
  String cat = '', person = '';
  bool skip = false;
  bool get ready => cat.isNotEmpty && !skip;
  Iterable<XlItem> get chosen => ready ? items.where((i) => i.on) : const [];
}

/// Να φτιαχτεί κατηγορία με το όνομα της γραμμής
const newCat = '__new';

/// Λέξεις του Excel που δεν μοιάζουν με το όνομα της κατηγορίας (λέξη → αρχή ονόματος)
const _alias = [('ΔΕΗ', 'ρευμ'), ('ΟΤΕ', 'τηλεφ'), ('NOVA', 'τηλεφ'), ('COSMOTE', 'τηλεφ'), ('ΕΥΔΑΠ', 'νερο'), ('SM', 'σουπερ'), ('ΣΜ', 'σουπερ'), ('ΠΕΤΡΕΛΑΙΟ', 'καυσιμ'), ('ΒΕΝΖΙΝΗ', 'καυσιμ'), ('ΕΝΦΙΑ', 'εφορ'), ('ΦΑΡΜΑΚΑ', 'γιατρ')];

class ExcelImport {
  ExcelImport(this.db, this.table) : lines = [for (final r in table.rows) XlLine(r)] {
    final persons = [for (final p in (db.settings['persons'] as List?) ?? const []) strOf(p)];
    for (final l in lines) {
      l.cat = _guess(l.row);
      l.person = persons.where((p) => foldGreek(p) == foldGreek(l.row.label)).firstOrNull ?? '';
    }
    compare();
  }
  final Db db;
  final XlTable table;
  final List<XlLine> lines;

  Iterable<XlLine> get open => lines.where((l) => l.cat.isEmpty && !l.skip);
  int get count => lines.fold(0, (a, l) => a + l.chosen.length);
  double total({required bool income}) => round2(lines.where((l) => l.row.income == income).expand((l) => l.chosen).fold<double>(0, (a, i) => a + i.add));

  Map get _saved => db.settings['excelCats'] is Map ? db.settings['excelCats'] as Map : const {};
  String _key(XlRow r) => '${r.type}|${foldGreek(r.label)}';

  String _guess(XlRow r) {
    final cats = db.activeCats(r.type);
    bool ok(String id) => cats.any((c) => c['id'] == id);
    final saved = strOf(_saved[_key(r)]);
    if (ok(saved)) return saved;
    final f = foldGreek(r.label);
    for (final c in cats) { if (foldGreek(strOf(c['name'])) == f) return strOf(c['id']); }
    if (r.income) return ''; // όνομα προσώπου, όχι είδος εσόδου
    // οι κατηγορίες που είχαν έρθει από το παλιό Excel κρατούν τον αριθμό της γραμμής τους («e25» = ΔΕΗ)
    if (ok('e${r.row}') && table.rows.any((x) => x.row == 25 && foldGreek(x.label).replaceAll('.', '') == 'ΔΕΗ')) return 'e${r.row}';
    final words = [for (final w in f.replaceAll('.', '').split(RegExp('[^A-ZΑ-Ω]+'))) if (w.length >= 2) w];
    // ίδια αρχή λέξης με το όνομα μιας κατηγορίας («ΓΙΑΤΡΟΣ» και «Γιατροί & φάρμακα»)
    for (final w in words) {
      if (w.length < 4) continue;
      for (final c in cats) {
        if (foldGreek(strOf(c['name'])).split(RegExp('[^A-ZΑ-Ω]+')).any((n) => n.length >= 4 && n.substring(0, n.length < 5 ? n.length : 5) == w.substring(0, w.length < 5 ? w.length : 5))) return strOf(c['id']);
      }
    }
    for (final w in words) {
      for (final (a, stem) in _alias) {
        if (foldGreek(a) != w) continue;
        final hit = cats.where((c) => normS(c['name']).split(' ').any((n) => n.startsWith(stem))).firstOrNull;
        if (hit != null) return strOf(hit['id']);
      }
    }
    return '';
  }

  /// Όνομα και εικονίδιο για νέα κατηγορία: από τις έτοιμες προτάσεις αν ταιριάζει, αλλιώς όπως το γράφει το Excel
  (String, String?) newCatOf(XlRow r) {
    final f = foldGreek(r.label);
    for (final (name, icon, type) in [...suggestedCategories, ...defaultCategories]) { if (type == r.type && foldGreek(name) == f) return (name, icon); }
    return (r.label, null);
  }

  String catLabel(XlLine l) => l.cat == newCat ? 'νέα κατηγορία «${newCatOf(l.row).$1}»' : db.catName(l.cat);

  void setCat(XlLine l, String cat) {
    l..cat = cat..skip = false;
    for (final i in l.items) { i.choice = null; }
    compare();
  }

  /// Τι υπάρχει ήδη. Μία κίνηση της εφαρμογής μετράει για μία μόνο γραμμή του Excel.
  void compare() {
    final ym0 = curYM();
    for (var m = 1; m <= 12; m++) {
      final ym = ymOf(table.year, m);
      final txs = [for (final t in db.transactions) if (t['planned'] != true && strOf(t['date']).startsWith(ym)) t];
      // μόνο όσα ήρθαν από Excel δεν έχουν μέρα: ο μήνας έχει ξαναπεράσει
      final again = txs.any((t) => t['dayKnown'] == false);
      final groups = <String, List<XlItem>>{};
      for (final l in lines) {
        // τα έσοδα συγκρίνονται όλα μαζί: στο Excel είναι ανά πρόσωπο, στην εφαρμογή ανά είδος
        for (final i in l.items) { if (i.cell.month == m) groups.putIfAbsent(l.row.income ? 'income' : l.cat, () => []).add(i); }
      }
      for (final g in groups.entries) {
        final income = g.key == 'income';
        final pool = [for (final t in txs) if (income ? t['type'] == 'income' : t['type'] == 'expense' && t['categoryId'] == g.key) numOf(t['amount'])];
        var left = round2(pool.fold<double>(0, (a, v) => a + v));
        final want = round2(g.value.fold<double>(0, (a, i) => a + i.cell.amount));
        final whole = left > 0 && (want - left).abs() < .005, rest = <XlItem>[];
        for (final i in g.value) {
          final a = i.cell.amount;
          i..have = 0..why = ''..auto = false;
          final exact = pool.indexWhere((v) => (v - a).abs() < .005);
          if (a < 0) {
            i.state = XlState.negative;
          } else if (whole || exact >= 0) {
            i..state = XlState.same..have = a;
            if (exact >= 0) { pool.removeAt(exact); left = round2(left - a); }
          } else {
            rest.add(i);
          }
        }
        for (final i in rest) {
          final a = i.cell.amount;
          if (left > .005) {
            i..have = left..state = (left - a).abs() < .005 ? XlState.same : left < a ? XlState.less : XlState.more;
            left = round2(left - a);
            continue;
          }
          i.state = XlState.fresh;
          if (lt(ym0, ym)) { i.why = 'δεν έχει έρθει ακόμα ο μήνας'; }
          else if (again) { i.why = 'ο μήνας έχει ξαναπεράσει από Excel, χωρίς αυτό το ποσό'; }
          i.auto = i.why.isEmpty;
        }
      }
    }
  }

  /// Τι θα γράψει στη σημείωση
  String noteOf(XlLine l, XlItem i) => [
        if (l.cat != newCat && l.person.isEmpty && foldGreek(db.catName(l.cat)) != foldGreek(l.row.label)) l.row.label,
        if (i.state == XlState.less) 'διαφορά από το Excel',
        if (i.cell.note.isNotEmpty) i.cell.note,
      ].join(' · ');

  ({int count, void Function() undo}) apply() {
    final before = jsonEncode(db.data);
    final accs = db.settings['accByCat'];
    var n = 0;
    for (final l in lines) {
      final chosen = l.chosen.toList();
      if (chosen.isEmpty) continue;
      if (l.cat == newCat) {
        final id = 'c${uid()}';
        final (name, icon) = newCatOf(l.row);
        db.addCat(l.row.type, name, id, icon: icon);
        l.cat = id;
      }
      for (final i in chosen) {
        db.saveTx(TxDraft(type: l.row.type)
          ..amountStr = numFmt(i.add).replaceAll('.', '')..categoryId = l.cat..note = noteOf(l, i)..person = l.person
          ..date = '${ymOf(table.year, i.cell.month)}-01'..dayKnown = false..source = 'excel');
        n++;
      }
    }
    // δεν ξέρουμε από ποιον λογαριασμό πληρώθηκαν: μένει ό,τι θυμόταν η εφαρμογή
    if (accs == null) { db.settings.remove('accByCat'); } else { db.settings['accByCat'] = (jsonDecode(before) as Map)['settings']['accByCat']; }
    db.settings['excelCats'] = {..._saved, for (final l in lines) if (l.ready && l.cat != newCat) _key(l.row): l.cat};
    return (count: n, undo: () { db.data..clear()..addAll((jsonDecode(before) as Map).cast<String, dynamic>()); });
  }
}
