// NIKOnomy · Πέρασμα από δικό σας Excel: σύγκριση με όσα υπάρχουν ήδη, κατηγορίες, και εγγραφή.
//
// Ποσό με ημερομηνία συγκρίνεται με τις κινήσεις εκείνης της μέρας. Ποσό που ξέρουμε μόνο τον μήνα του
// συγκρίνεται με το σύνολο του μήνα στην ίδια κατηγορία.
// Εδώ δεν γράφεται τίποτα μέχρι το [ExcelImport.apply].
import 'dart:convert';

import '../core/format.dart';
import 'bank_import.dart';
import 'db.dart';
import 'excel_table.dart';
import 'phase5.dart';
import 'tx.dart';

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
  /// Το όνομα χωρίς εικονίδιο μπροστά («🛒 Σούπερ μάρκετ» από δική μας εξαγωγή)
  static String _name(String s) => foldGreek(s).replaceFirst(RegExp('^[^A-ZΑ-Ω0-9]+'), '');
  String _key(XlRow r) => '${r.type}|${foldGreek(r.label)}';

  String _guess(XlRow r) {
    final cats = db.activeCats(r.type);
    bool ok(String id) => cats.any((c) => c['id'] == id);
    final saved = strOf(_saved[_key(r)]);
    if (ok(saved)) return saved;
    final f = _name(r.label);
    if (f.isEmpty) return '';
    for (final c in cats) { if (_name(strOf(c['name'])) == f) return strOf(c['id']); }
    if (r.income && table.spec == null) return ''; // στους πίνακες μηνών είναι όνομα προσώπου, όχι είδος εσόδου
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
    return shopCategory(db, r.label, r.type);
  }

  /// Όνομα και εικονίδιο για νέα κατηγορία: από τις έτοιμες προτάσεις αν ταιριάζει, αλλιώς όπως το γράφει το Excel
  (String, String?) newCatOf(XlRow r) {
    final f = foldGreek(r.label);
    for (final (name, icon, type) in [...suggestedCategories, ...defaultCategories]) { if (type == r.type && foldGreek(name) == f) return (name, icon); }
    return (r.label.isEmpty ? 'Από Excel' : r.label, null);
  }

  String catLabel(XlLine l) => l.cat == newCat ? 'νέα κατηγορία «${newCatOf(l.row).$1}»' : db.catName(l.cat);

  void setCat(XlLine l, String cat) {
    l..cat = cat..skip = false;
    for (final i in l.items) { i.choice = null; }
    compare();
  }

  /// Όσα δεν έχουν κατηγορία, όλα μαζί στην ίδια
  void setAll(String cat, {required bool income}) {
    for (final l in open.toList()) { if (l.row.income == income) l.cat = cat; }
    compare();
  }

  /// Τι υπάρχει ήδη. Μία κίνηση της εφαρμογής μετράει για μία μόνο γραμμή του Excel.
  void compare() {
    final ym0 = curYM(), used = <J>{};
    _compareDays(used);
    for (final ym in {for (final c in table.rows.expand((r) => r.cells)) if (!c.dayKnown) c.ym}) {
      final txs = [for (final t in db.transactions) if (t['planned'] != true && strOf(t['date']).startsWith(ym) && !used.contains(t)) t];
      // μόνο όσα ήρθαν από Excel δεν έχουν μέρα: ο μήνας έχει ξαναπεράσει
      final again = txs.any((t) => t['dayKnown'] == false);
      final groups = <String, List<XlItem>>{};
      for (final l in lines) {
        // τα έσοδα συγκρίνονται όλα μαζί: στο Excel είναι ανά πρόσωπο, στην εφαρμογή ανά είδος
        for (final i in l.items) { if (!i.cell.dayKnown && i.cell.ym == ym) groups.putIfAbsent(l.row.income && table.spec == null ? 'income' : '${l.row.type}|${l.cat}', () => []).add(i); }
      }
      for (final g in groups.entries) {
        final income = g.key == 'income';
        final pool = [for (final t in txs) if (income ? t['type'] == 'income' : '${t['type']}|${t['categoryId']}' == g.key) numOf(t['amount'])];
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

  /// Ποσά με ημερομηνία: ίδια μέρα και ίδιο ποσό = υπάρχει ήδη. Αν απλώς μοιάζει, το αφήνουμε στον χρήστη.
  void _compareDays(Set<J> used) {
    final items = [for (final l in lines) for (final i in l.items) if (i.cell.dayKnown) (l, i)];
    if (items.isEmpty) return;
    String key(String type, num v) => '$type|${v.toStringAsFixed(2)}';
    final by = <String, List<J>>{};
    for (final t in db.transactions) { by.putIfAbsent(key(strOf(t['type']), numOf(t['amount'])), () => []).add(t); }
    final months = {for (final t in db.transactions) if (t['dayKnown'] == false) strOf(t['date']).substring(0, 7)};
    final rest = <(XlLine, XlItem)>[];
    for (final (l, i) in items) {
      i..have = 0..why = ''..auto = false;
      if (i.cell.amount < 0) { i.state = XlState.negative; continue; }
      final hit = by[key(l.row.type, i.cell.amount)]?.where((t) => t['planned'] != true && t['dayKnown'] != false && t['date'] == i.cell.date && !used.contains(t)).firstOrNull;
      if (hit == null) { rest.add((l, i)); continue; }
      used.add(hit);
      i..state = XlState.same..have = i.cell.amount;
    }
    for (final (l, i) in rest) {
      i.state = XlState.fresh;
      final d = i.cell.date;
      final near = by[key(l.row.type, i.cell.amount)]?.where((t) {
        if (used.contains(t)) return false;
        final x = strOf(t['date']);
        return t['dayKnown'] == false || t['planned'] == true ? x.startsWith(i.cell.ym) : parseDay(x).difference(parseDay(d)).inHours.abs() <= 3 * 24 + 1;
      }).firstOrNull;
      if (near != null) {
        used.add(near);
        i.why = 'μοιάζει με ${near['planned'] == true ? 'προγραμματισμένη κίνηση' : 'κίνηση'} που υπάρχει: ${dateLabel(near)}, ${db.catName(strOf(near['categoryId']))}';
      } else if (lt(todayStr(), d)) {
        i.why = 'δεν έχει έρθει ακόμα η μέρα';
      } else if (months.contains(i.cell.ym)) {
        i.why = 'ο μήνας έχει ήδη σύνολα από Excel, μπορεί να μετρήσει δύο φορές';
      }
      i.auto = i.why.isEmpty;
    }
  }

  String _person(XlLine l, XlItem i) => [for (final p in (db.settings['persons'] as List?) ?? const []) strOf(p)].where((p) => foldGreek(p) == foldGreek(i.cell.person)).firstOrNull ?? l.person;

  /// Τι θα γράψει στη σημείωση
  String noteOf(XlLine l, XlItem i) => [
        if (l.cat != newCat && l.row.label.isNotEmpty && l.person.isEmpty && _name(db.catName(l.cat)) != _name(l.row.label)) l.row.label,
        if (i.state == XlState.less) 'διαφορά από το Excel',
        if (i.cell.note.isNotEmpty) i.cell.note,
        if (i.cell.person.isNotEmpty && _person(l, i).isEmpty) i.cell.person,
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
          ..amountStr = numFmt(i.add).replaceAll('.', '')..categoryId = l.cat..note = noteOf(l, i)..person = _person(l, i)
          ..date = i.cell.date..dayKnown = i.cell.dayKnown..source = 'excel');
        n++;
      }
    }
    // δεν ξέρουμε από ποιον λογαριασμό πληρώθηκαν: μένει ό,τι θυμόταν η εφαρμογή
    if (accs == null) { db.settings.remove('accByCat'); } else { db.settings['accByCat'] = (jsonDecode(before) as Map)['settings']['accByCat']; }
    db.settings['excelCats'] = {..._saved, for (final l in lines) if (l.ready && l.row.label.isNotEmpty && l.cat != newCat) _key(l.row): l.cat};
    return (count: n, undo: () { db.data..clear()..addAll((jsonDecode(before) as Map).cast<String, dynamic>()); });
  }
}
