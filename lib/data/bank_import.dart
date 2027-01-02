// NIKOnomy · Πέρασμα κινήσεων τράπεζας: προτείνει κατηγορία, βρίσκει ό,τι υπάρχει ήδη, τα πάγια και τις μεταφορές.
// Εδώ δεν γράφεται τίποτα μέχρι το [BankImport.apply]. Όπου κάτι δεν είναι σίγουρο, το [BankItem.ask] λέει τι να ρωτήσει η οθόνη.
import 'dart:convert';

import '../core/format.dart';
import 'bank_statement.dart';
import 'db.dart';
import 'model.dart';
import 'phase4.dart';
import 'tx.dart';

/// Τι θα γίνει με την κίνηση
/// [refund]: φίλος επέστρεψε χρήματα για κάτι που πληρώσαμε εμείς· δεν είναι έσοδο
enum BankAct { add, same, planned, transfer, refund, skip }

/// Τι πρέπει να απαντήσει ο χρήστης
enum BankAsk { none, category, duplicate, planned, transfer }

class BankItem {
  BankItem(this.row, this.ref);
  final BankRow row;
  final String ref;
  BankAct act = BankAct.add;
  BankAsk ask = BankAsk.category;
  String cat = '', note = '', tenantId = '';
  /// Η κίνηση που υπάρχει ήδη στην εφαρμογή (διπλή ή προγραμματισμένη)
  J? existing;
  /// Ο άλλος λογαριασμός μιας μεταφοράς ('' = δεν είναι στην εφαρμογή)
  String other = '';
  /// Το έξοδο που αφορά μια επιστροφή: [BankItem] από το ίδιο PDF, κίνηση της εφαρμογής, ή null
  Object? target;
  /// Κατηγορία που ταιριάζει αλλά δεν υπάρχει ακόμα (όνομα, εικονίδιο)
  (String, String)? idea;
  bool recHint = false, makeRec = false, variable = false;
  /// Το απάντησε ή το άλλαξε ο χρήστης· [learn]: να το θυμάται την επόμενη φορά
  bool touched = false, learn = false;
  bool notDup = false, notPlanned = false, notTransfer = false;
  /// Έχει ξαναπεράσει από PDF
  bool known = false;
}

// ======================= γνωστά καταστήματα =======================
class _Concept {
  const _Concept(this.cat, [this.idea, this.type = 'expense']);
  final String cat; // πώς μοιάζει το όνομα της κατηγορίας (χωρίς τόνους)
  final String? idea; // όνομα από τις έτοιμες προτάσεις, αν δεν υπάρχει
  final String type;
}

const _market = _Concept('σουπερ|super ?market', 'Σούπερ μάρκετ');
const _food = _Concept('εξοδοι|εξοδοσ|φαγητ|εστιατ|καφε|διασκεδ', 'Έξοδοι');
const _telecom = _Concept('τηλεφ|ιντερνετ|internet', 'Τηλέφωνο & ίντερνετ');
const _power = _Concept('ρευμα|^δεη', 'Ρεύμα');
const _water = _Concept('^νερο|ευδαπ|υδρευσ', 'Νερό');
const _fuel = _Concept('καυσιμ|βενζιν', 'Καύσιμα');
const _health = _Concept('γιατρ|φαρμακ|υγεια', 'Γιατροί & φάρμακα');
const _subs = _Concept('συνδρομ', 'Συνδρομές');
const _transport = _Concept('συγκοιν|μετακιν|ταξι(?!δ)', 'Συγκοινωνίες');
const _travel = _Concept('ταξιδ|διακοπ', 'Ταξίδια');
const _clothes = _Concept('ρουχ|ενδυσ', 'Ρούχα');
const _gym = _Concept('γυμναστ', 'Γυμναστήριο');
const _tax = _Concept('εφορι|^φορο', 'Εφορία');
const _loan = _Concept('δανει', 'Δάνειο');
const _insurance = _Concept('^ασφαλ', 'Ασφάλειες');
const _salary = _Concept('μισθ', 'Μισθός', 'income');
const _pension = _Concept('συνταξ', 'Σύνταξη', 'income');
const _interest = _Concept('τοκο', 'Τόκοι', 'income');

/// Άκρη λέξης. Το \b της Dart δεν ξέρει ελληνικά γράμματα.
const _edge = '(?:(?<![a-zα-ω0-9])(?=[a-zα-ω0-9])|(?<=[a-zα-ω0-9])(?![a-zα-ω0-9]))';

/// (μοτίβο στο κείμενο της τράπεζας, όνομα για τη σημείωση, κατηγορία, έρχεται κάθε μήνα).
/// Κενό όνομα = γενική λέξη (π.χ. «cafe»), άρα η σημείωση μένει όπως τη γράφει η τράπεζα.
final _shops = <(RegExp, String, _Concept, bool)>[
  for (final (p, n, c, m) in const [
    (r'spotify', 'Spotify', _subs, true), (r'netflix', 'Netflix', _subs, true), (r'disney ?(plus|\+)', 'Disney+', _subs, true), (r'youtube', 'YouTube', _subs, true),
    (r'apple ?\.?com', 'Apple', _subs, false), (r'google', 'Google', _subs, false), (r'openai|chatgpt', 'ChatGPT', _subs, true), (r'claude|anthropic', 'Claude', _subs, true),
    (r'\bnova\b', 'Nova', _telecom, true), (r'cosmote|\bote\b|οτε\b', 'Cosmote', _telecom, true), (r'vodafone', 'Vodafone', _telecom, true),
    (r'galaxias|γαλαξιασ', 'Γαλαξίας', _market, false), (r'sklavenit|σκλαβενιτ', 'Σκλαβενίτης', _market, false), (r'\blidl\b', 'Lidl', _market, false), (r'masouti|μασουτ', 'Μασούτης', _market, false),
    (r'^(ab|αβ)\b|^ab ?(shop|vas|city|food|sup)|alfa ?beta|αλφα ?βητα', 'ΑΒ Βασιλόπουλος', _market, false), (r'my ?market', 'My market', _market, false), (r'market ?in\b', 'Market In', _market, false), (r'kritikos|κρητικοσ', 'Κρητικός', _market, false),
    (r'\bbazaar\b', 'Bazaar', _market, false), (r'thanopoul|θανοπουλ', 'Θανόπουλος', _market, false), (r'chalkiadak|χαλκιαδακ', 'Χαλκιαδάκης', _market, false), (r'super ?market|σουπερ ?μαρκετ|mini ?market', '', _market, false),
    (r'\bbeat\b', 'Beat', _transport, false), (r'free ?now', 'FreeNow', _transport, false), (r'\buber\b(?! ?eats)', 'Uber', _transport, false), (r'\boasa\b|\bοασα\b', 'ΟΑΣΑ', _transport, false),
    (r'\bktel\b|\btaxi\b|attiko ?metro', '', _transport, false),
    (r'\bwolt\b', 'Wolt', _food, false), (r'e-?food\b', 'efood', _food, false), (r'coffee|\bcafe\b|\bkafe\b|καφε|\bbar\b|tavern|ταβερν|restaurant|εστιατορ|\bgrill\b|\bpizza', '', _food, false),
    (r'booking', 'Booking', _travel, false), (r'airbnb', 'Airbnb', _travel, false), (r'aegean ?air|ryanair|\bhotel\b|ferryhopper', '', _travel, false),
    (r'\beko\b', 'ΕΚΟ', _fuel, false), (r'\bshell\b', 'Shell', _fuel, false), (r'\bavin\b', 'Avin', _fuel, false), (r'\brevoil\b', 'Revoil', _fuel, false), (r'\bbp\b', 'BP', _fuel, false),
    (r'\bδεη\b|\bdei\b|\bppc\b', 'ΔΕΗ', _power, true), (r'protergia', 'Protergia', _power, true), (r'\bheron\b|\bηρων\b', 'Ήρων', _power, true), (r'elpedison|enerwave', 'Elpedison', _power, true),
    (r'eydap|ευδαπ', 'ΕΥΔΑΠ', _water, false),
    (r'pharmac|farmak|φαρμακ', '', _health, false),
    (r'\bzara\b', 'Zara', _clothes, false), (r'\bh ?& ?m\b', 'H&M', _clothes, false),
    (r'\bgym\b|fitness', '', _gym, true),
    (r'\baade\b|\bααδε\b|ενφια|\benfia\b', 'ΑΑΔΕ', _tax, false),
    (r'δοση δανει|δανειου', '', _loan, true), (r'ασφαλιστ|interamerican', '', _insurance, false),
    (r'μισθοδ|payroll', '', _salary, true), (r'συνταξ|εφκα', '', _pension, true), (r'πιστωτικοι τοκοι', '', _interest, false),
  ]) (RegExp(p.replaceAll(r'\b', _edge)), n, c, m),
];

/// Το γνωστό κατάστημα της κίνησης. Σε μεταφορά προς άτομο δεν ψάχνουμε σούπερ μάρκετ: «Κρητικός» και «Σκλαβενίτης» είναι και επώνυμα.
Iterable<(RegExp, String, _Concept, bool)> _shopsOf(BankRow r) {
  final s = normS(r.text);
  return _shops.where((x) => x.$3.type == r.type && !(r.kind == BankKind.person && x.$3 == _market) && x.$1.hasMatch(s));
}

/// Η κατηγορία της εφαρμογής για ένα γνωστό κατάστημα μέσα σε ελεύθερο κείμενο, ή κενό
String shopCategory(Db db, String text, String type) {
  final s = normS(text);
  for (final (re, _, c, _) in _shops) {
    if (c.type != type || !re.hasMatch(s)) continue;
    final name = RegExp(c.cat);
    return strOf(db.formCats(type, '').where((x) => name.hasMatch(normS(x['name']))).firstOrNull?['id']);
  }
  return '';
}

/// Το κατάστημα ή το πρόσωπο, χωρίς κωδικούς συναλλαγής («Spotify P00AA11» → «spotify»). Κενό αν δεν μένει κάτι σταθερό.
String bankKey(BankRow r) => _keys[r] ??= _bankKey(r);
final _keys = Expando<String>();
String _bankKey(BankRow r) {
  final s = normS(r.text);
  for (final (_, name, _, _) in _shopsOf(r)) { if (name.isNotEmpty) return normS(name); }
  if (r.kind == BankKind.order || r.kind == BankKind.atm) return ''; // μόνο αριθμός εντολής: δεν λέει ποιος
  final words = [for (final w in s.split(RegExp(r'[^a-zα-ω0-9]+'))) if (!RegExp(r'\d.*\d').hasMatch(w)) w.replaceAll(RegExp(r'\d'), '')]..removeWhere((w) => w.isEmpty);
  final k = words.join(' ');
  return k.length < 3 ? '' : k;
}

/// Τι γράφεται στη σημείωση
String bankNote(BankRow r) {
  for (final (_, name, _, _) in _shopsOf(r)) { if (name.isNotEmpty) return name; }
  return r.text;
}

/// Μόνο ο ήχος, χωρίς κενά. Κρατιέται στη μνήμη: συγκρίνεται κάθε κίνηση της τράπεζας με όλες τις σημειώσεις.
String _flat(String s) => _flats[s] ??= skel(s.replaceAll(_instalment, '')).replaceAll(_notWord, '');
final _flats = <String, String>{}, _instalment = RegExp(r'\(δόση.*?\)'), _notWord = RegExp('[^a-z0-9]');

/// Μοιάζει η σημείωση του χρήστη με το κείμενο της τράπεζας; («Νόβα» και «NOVA»)
bool _related(String note, BankRow r) {
  final n = _flat(note);
  if (n.length < 4) return false;
  return _flat(r.text).contains(n) || (bankKey(r).length >= 4 && n.contains(_flat(bankKey(r))));
}

int _days(String a, String b) => (parseDay(a).difference(parseDay(b)).inHours / 24).round().abs();
bool _near(double a, double b, double pct) => (a - b).abs() <= pct * (a > b ? a : b) + .005;

/// Επιλογή «νέος λογαριασμός» στην οθόνη
const newBankAcc = '__new';
/// Δεν υπάρχει ακόμα λογαριασμός μετρητών: φτιάχνεται στο πέρασμα, για να φαίνεται πού πήγαν οι αναλήψεις
const newCashAcc = '__cash';

class BankImport {
  BankImport(this.db, this.st, {String? account}) : items = [for (final r in st.rows) BankItem(r, st.ref(r))] {
    _flats.clear();
    acc = account ?? _guessAcc();
    _classifyAll();
  }
  final Db db;
  final BankStatement st;
  final List<BankItem> items;
  /// Ο λογαριασμός της εφαρμογής: id, '' (χωρίς) ή [newBankAcc]
  String acc = '';
  /// Να γραφτεί στον λογαριασμό το τελικό υπόλοιπο της τράπεζας
  bool setBalance = true;

  Iterable<BankItem> get open => items.where((i) => i.ask != BankAsk.none);
  Iterable<BankItem> get ready => items.where((i) => i.ask == BankAsk.none && i.act != BankAct.same && i.act != BankAct.skip);
  Iterable<BankItem> get left => items.where((i) => i.ask == BankAsk.none && (i.act == BankAct.same || i.act == BankAct.skip));

  Map _map(String k) => db.settings[k] is Map ? db.settings[k] as Map : const {};

  String _guessAcc() {
    final saved = strOf(_map('bankAccs')[st.key]);
    if (db.accById(saved) != null) return saved;
    final same = db.payAccounts().where((a) => normS(a['bank']).contains(normS(st.bank))).toList();
    return same.length == 1 ? strOf(same.first['id']) : '';
  }

  void setAcc(String id) { acc = id; _classifyAll(); }

  // ======================= τι είναι κάθε κίνηση =======================
  void _classifyAll() {
    final todo = [for (final i in items) if (!i.touched) i];
    for (final i in todo) { i..existing = null..known = false; }
    final used = {for (final i in items) if (i.existing != null) strOf(i.existing!['id'])};
    _findExisting(todo, used);
    for (final i in todo) { if (i.existing == null) _classify(i, used); }
  }

  /// Αν κάτι γράφτηκε ρητά σε άλλον λογαριασμό, δεν είναι αυτή η κίνηση
  bool _otherAcc(J t) => truthy(t['accountId']) && acc.isNotEmpty && t['accountId'] != acc;

  /// Όσα υπάρχουν ήδη. Κάθε κίνηση της εφαρμογής ταιριάζει με μία μόνο της τράπεζας, πρώτα οι πιο κοντινές μέρες.
  void _findExisting(List<BankItem> todo, Set<String> used) {
    final moves = [for (final a in db.accounts) for (final m in listOf(a['moves'])) (a, m)];
    final byRef = {
      for (final t in db.transactions) if (truthy(t['bankRef'])) strOf(t['bankRef']): t,
      for (final (_, m) in moves) if (truthy(m['bankRef'])) strOf(m['bankRef']): m,
      for (final t in db.transactions) for (final x in listOf(t['refunds'])) if (truthy(x['bankRef'])) strOf(x['bankRef']): t,
    };
    final pairs = <(int, BankItem, J)>[];
    for (final i in todo) {
      final hit = byRef[i.ref];
      if (hit != null) {
        i..existing = hit..known = true..act = BankAct.same..ask = BankAsk.none;
        used.add(strOf(hit['id']));
        continue;
      }
      final r = i.row;
      int dist(String d) { final a = _days(d, r.day), b = _days(d, r.booked); return a < b ? a : b; }
      for (final t in db.transactions) {
        if (t['type'] != r.type || t['planned'] == true || truthy(t['bankRef']) || _otherAcc(t) || used.contains(strOf(t['id']))) continue;
        final d = strOf(t['date']), paid = db.paidOf(t);
        if ((paid - r.amount).abs() < .005) {
          if (t['dayKnown'] == false ? d.substring(0, 7) == r.day.substring(0, 7) : dist(d) <= 3) pairs.add((t['dayKnown'] == false ? 3 : dist(d), i, t));
        } else if (truthy(t['recurringId']) && d.substring(0, 7) == r.day.substring(0, 7) && _near(paid, r.amount, .35) && _related(strOf(t['note']), r)) {
          pairs.add((20, i, t)); // το πάγιο του μήνα, γραμμένο με άλλο ποσό
        }
      }
      for (final (a, m) in moves) {
        if (a['id'] != acc || truthy(m['bankRef']) || used.contains(strOf(m['id']))) continue;
        final v = numOf(m['amount']);
        if ((v > 0) == r.income && (v.abs() - r.amount).abs() < .005 && dist(strOf(m['date'])) <= 3) pairs.add((dist(strOf(m['date'])), i, m));
      }
    }
    pairs.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, i, t) in pairs) {
      if (i.existing != null || used.contains(strOf(t['id']))) continue;
      i..existing = t..act = BankAct.same..ask = BankAsk.duplicate;
      used.add(strOf(t['id']));
    }
  }

  void _classify(BankItem i, [Set<String>? used]) {
    final r = i.row;
    i..existing = null..target = null..act = BankAct.add..cat = ''..idea = null..tenantId = ''..other = ''..note = bankNote(r)..recHint = false..makeRec = false..variable = false..ask = BankAsk.category;
    final (cat, sure) = _guessCat(i);
    if (!i.notPlanned && _findPlanned(i, cat, used ?? {for (final x in items) if (x != i && x.existing != null) strOf(x.existing!['id'])})) return;
    if (!i.notTransfer) {
      if (r.kind == BankKind.atm) {
        i..act = BankAct.transfer..ask = BankAsk.none..note = r.income ? 'Κατάθεση μετρητών' : 'Ανάληψη από ATM'..other = strOf(db.cashAccounts().firstOrNull?['id'] ?? newCashAcc);
        return;
      }
      if (_rule(i)?['act'] == 'transfer') { i..act = BankAct.transfer..ask = BankAsk.none..other = strOf(_rule(i)!['other']); return; }
      if (_rule(i)?['act'] == 'refund') { i..act = BankAct.refund..ask = BankAsk.none; return; }
      if (r.kind == BankKind.person && _isHolder(r.text)) { i..act = BankAct.transfer..ask = BankAsk.transfer; return; }
    }
    i.cat = cat;
    if (cat.isNotEmpty && sure) i.ask = BankAsk.none;
    _recHint(i);
  }

  Map? _rule(BankItem i) {
    final k = bankKey(i.row);
    final x = k.isEmpty ? null : _map('bankRules')['${i.row.type}|$k'];
    return x is Map ? x : null;
  }

  /// Δικαιούχος του ίδιου λογαριασμού: οι δύο πρώτες λέξεις (επώνυμο, όνομα), με όποια σειρά. Το τρίτο όνομα είναι του πατέρα.
  bool _isHolder(String text) {
    Set<String> two(String s) => normS(s).split(' ').take(2).map(skel).toSet();
    final t = two(text);
    return t.length == 2 && st.holders.any((h) { final x = two(h); return x.length == 2 && x.containsAll(t); });
  }

  bool _usable(String id, String type) { final c = db.catById(id); return c != null && c['type'] == type && c['archived'] != true; }

  /// Κατηγορία και αν είναι σίγουρη: ό,τι έμαθε, το ιστορικό του χρήστη, γνωστά καταστήματα
  (String, bool) _guessCat(BankItem i) {
    final r = i.row;
    final rule = strOf(_rule(i)?['cat']);
    final ten = r.income ? _tenant(r) : null;
    if (ten != null) { i.tenantId = strOf(ten['id']); return (db.rentCatId(), true); }
    if (_usable(rule, r.type)) return (rule, true);
    final n = <String, int>{};
    for (final t in db.transactions) {
      final c = strOf(t['categoryId']);
      if (t['type'] == r.type && t['planned'] != true && _usable(c, r.type) && _related(strOf(t['note']), r)) n[c] = (n[c] ?? 0) + 1;
    }
    if (n.isNotEmpty) {
      final best = n.entries.reduce((a, b) => b.value > a.value ? b : a);
      return (best.key, best.value >= .7 * n.values.reduce((a, b) => a + b));
    }
    for (final (_, _, c, _) in _shopsOf(r)) {
      final re = RegExp(c.cat);
      final hit = db.formCats(r.type, '').where((x) => re.hasMatch(normS(x['name']))).firstOrNull;
      if (hit != null) return (strOf(hit['id']), true);
      for (final (name, icon, type) in [...suggestedCategories, ...defaultCategories]) { if (type == r.type && name == c.idea) i.idea = (name, icon); }
      break;
    }
    return ('', false);
  }

  /// Ενοικιαστής: όλο το όνομα, ή το επώνυμο μαζί με το ακριβές ποσό του ενοικίου
  J? _tenant(BankRow r) {
    final words = normS(r.text).split(RegExp(r'[^a-zα-ω]+')).map(skel).toSet();
    final hits = db.tenants.where((t) {
      if (!db.tenantActiveIn(t, r.day.substring(0, 7))) return false;
      final name = [for (final w in normS(t['name']).split(RegExp(r'[^a-zα-ω]+'))) if (w.length >= 3) skel(w)];
      if (name.length >= 2 && name.every(words.contains)) return true;
      return name.any((w) => w.length >= 5 && words.contains(w)) && (db.tenantRent(t, r.day.substring(0, 7)) - r.amount).abs() < .005;
    }).toList();
    return hits.length == 1 ? hits.first : null;
  }

  /// Προγραμματισμένη κίνηση πάγιου, του ίδιου μήνα
  bool _findPlanned(BankItem i, String cat, Set<String> used) {
    final r = i.row;
    final yms = {r.day.substring(0, 7), r.booked.substring(0, 7)};
    (int, J, bool)? best;
    for (final t in db.transactions) {
      if (t['planned'] != true || t['type'] != r.type || _otherAcc(t) || used.contains(strOf(t['id'])) || !yms.contains(strOf(t['date']).substring(0, 7))) continue;
      final paid = db.paidOf(t), note = strOf(t['note']);
      final equal = (paid - r.amount).abs() < .005, text = _related(note, r), sameCat = cat.isNotEmpty && t['categoryId'] == cat;
      final rec = db.recurring.where((x) => x['id'] == t['recurringId']).firstOrNull;
      final close = _near(paid, r.amount, .35), blank = note.trim().isEmpty;
      int? score;
      if (equal && (text || sameCat)) { score = 0; }
      else if (close && text) { score = 1; }
      else if (close && sameCat && blank) { score = 2; }
      else if (equal && _days(strOf(t['date']), r.day) <= 10) { score = 3; }
      if (score == null || (best != null && best.$1 <= score)) continue;
      best = (score, t, score == 0 || (score <= 2 && rec?['variable'] == true));
    }
    if (best == null) return false;
    i..existing = best.$2..act = BankAct.planned..cat = strOf(best.$2['categoryId'])..ask = best.$3 ? BankAsk.none : BankAsk.planned;
    used.add(strOf(best.$2['id']));
    return true;
  }

  /// Ίδια πληρωμή και τον προηγούμενο μήνα, ή κάτι που είναι γνωστό ότι έρχεται κάθε μήνα → «Να γίνει πάγιο;»
  void _recHint(BankItem i) {
    final r = i.row, k = bankKey(r), s = normS(r.text);
    if (k.isEmpty || db.recurring.any((x) => x['type'] == r.type && truthy(x['active']) && !db.recEnded(x) && _related(strOf(x['note']), r))) return;
    if (items.where((x) => x.row.type == r.type && bankKey(x.row) == k).length > 1) return; // πολλές φορές τον μήνα: δεν είναι πάγιο
    final shop = _shops.where((x) => x.$3.type == r.type && x.$1.hasMatch(s)).firstOrNull;
    final prev = addMonths(r.day.substring(0, 7), -1);
    final before = db.transactions.where((t) => t['type'] == r.type && t['bankKey'] == k && strOf(t['date']).startsWith(prev)).toList();
    i..recHint = shop?.$4 == true || (before.length == 1 && _near(db.paidOf(before.first), r.amount, .1))
      ..variable = shop?.$3 == _power;
  }

  // ======================= απαντήσεις =======================
  void setCategory(BankItem i, String cat, {bool learn = true}) {
    i..act = BankAct.add..existing = null..cat = cat..ask = BankAsk.none..touched = true..learn = learn;
    if (!db.tenants.any((t) => t['id'] == i.tenantId) || cat != strOf(db.settings['rentCategoryId'])) i.tenantId = '';
    if (i.note.isEmpty) i.note = bankNote(i.row);
    _recHint(i);
  }

  /// Νέα κατηγορία από την πρόταση, για όλες τις κινήσεις που την περιμένουν
  void useIdea(BankItem i, String catId) {
    final idea = i.idea;
    for (final x in items) { if (x == i || (x.ask == BankAsk.category && x.idea == idea)) setCategory(x, catId, learn: false); }
  }

  /// Οι υπόλοιπες αναπάντητες του ίδιου είδους (π.χ. όλες οι εισπράξεις από άτομα)
  List<BankItem> similar(BankItem i) => i.row.kind == BankKind.card || i.row.kind == BankKind.other
      ? const []
      : [for (final x in items) if (x != i && x.ask == BankAsk.category && x.row.kind == i.row.kind && x.row.income == i.row.income) x];

  void setTransfer(BankItem i, String other) => i..act = BankAct.transfer..existing = null..other = other..ask = BankAsk.none..touched = true..learn = i.row.kind != BankKind.atm;
  /// Χρήματα από άτομο: συνήθως επιστροφή για κάτι που πληρώσαμε εμείς
  bool canRefund(BankItem i) => i.row.income && i.row.kind == BankKind.person;
  void setRefund(BankItem i) => i..act = BankAct.refund..existing = null..cat = ''..target = null..ask = BankAsk.none..touched = true..learn = true;

  /// Έξοδα που μπορεί να αφορά η επιστροφή, το πιο πρόσφατο πρώτο: έγιναν έως 60 μέρες πριν και μένει τουλάχιστον τόσο ποσό
  List<({Object target, String day, String text, double left})> refundTargets(BankItem i) {
    final out = <({Object target, String day, String text, double left})>[];
    bool fits(String day, double left) => le(day, i.row.booked) && _days(day, i.row.day) <= 60 && left >= i.row.amount - .005;
    double pending(Object t) => items.where((x) => x != i && x.act == BankAct.refund && identical(x.target, t)).fold<double>(0, (a, x) => a + x.row.amount);
    final linked = <String>{};
    for (final x in items) {
      if (x.row.income || (x.act != BankAct.add && x.act != BankAct.same && x.act != BankAct.planned)) continue;
      final t = x.existing;
      if (t != null && t['categoryId'] == null) continue; // μεταφορά, όχι έξοδο
      if (t != null) linked.add(strOf(t['id']));
      final left = round2(x.row.amount - (t == null ? 0 : db.refunded(t)) - pending(x));
      final cat = strOf(t?['categoryId']).isNotEmpty ? strOf(t!['categoryId']) : x.cat;
      if (fits(x.row.day, left)) out.add((target: x, day: x.row.day, text: [bankNote(x.row), if (cat.isNotEmpty) db.catName(cat)].join(' · '), left: left));
    }
    for (final t in db.transactions) {
      if (t['type'] != 'expense' || t['planned'] == true || linked.contains(strOf(t['id']))) continue;
      final left = round2(numOf(t['amount']) - pending(t)), day = strOf(t['date']);
      if (fits(day, left)) out.add((target: t, day: day, text: [if (truthy(t['note'])) strOf(t['note']), db.catName(strOf(t['categoryId']))].join(' · '), left: left));
    }
    return out..sort((a, b) => b.day.compareTo(a.day));
  }

  void setSkip(BankItem i) => i..act = BankAct.skip..existing = null..ask = BankAsk.none..touched = true..learn = false;

  void yes(BankItem i) => i..ask = BankAsk.none..touched = true;
  void no(BankItem i) {
    switch (i.ask) {
      case BankAsk.duplicate: i.notDup = true;
      case BankAsk.planned: i.notPlanned = true;
      case BankAsk.transfer: i.notTransfer = true;
      default: return;
    }
    i.touched = true;
    _classify(i);
  }

  // ======================= πέρασμα =======================
  /// Γράφει ό,τι έχει απαντηθεί. Επιστρέφει πόσες κινήσεις πέρασαν και πώς αναιρείται.
  ({int count, void Function() undo}) apply() {
    final before = jsonEncode(db.data);
    var n = 0;
    final saved = <BankItem, J>{}; // σε ποια κίνηση της εφαρμογής κατέληξε κάθε έξοδο του PDF
    if (acc == newBankAcc) acc = _createAcc();
    final toCash = [for (final i in items) if (i.act == BankAct.transfer && i.ask == BankAsk.none && i.other == newCashAcc) i];
    if (toCash.isNotEmpty) {
      final cash = db.newCashAccount();
      // ξεκινά από το 0 πριν από την πρώτη ανάληψη, αλλιώς οι αναλήψεις δεν θα μετρούσαν στο σημερινό υπόλοιπο
      cash['history'] = [<String, dynamic>{'date': _dayBefore(), 'balance': 0}];
      for (final i in toCash) { i.other = strOf(cash['id']); }
    }
    for (final i in items) {
      if (i.ask != BankAsk.none || i.act == BankAct.skip) continue;
      final r = i.row;
      if (i.existing != null) saved[i] = i.existing!;
      // η σημείωση λέει πάντα πού έγινε· ό,τι έχει γράψει ο χρήστης μένει όπως είναι
      final noNote = i.existing?['categoryId'] != null && !truthy(i.existing!['note']) && !truthy(i.existing!['bankRef']);
      if (noNote) i.existing!['note'] = bankNote(r);
      if (i.act == BankAct.same) { if (!truthy(i.existing!['bankRef'])) i.existing!['bankRef'] = i.ref; continue; }
      final mark = {'bankRef': i.ref, 'bankText': r.text, 'bankKey': bankKey(r)};
      switch (i.act) {
        case BankAct.add:
          final s = db.saveTx(TxDraft(type: r.type)
            ..amountStr = _str(r.amount)..categoryId = i.cat..note = i.note..date = r.day..accountId = acc..tenantId = i.tenantId
            ..method = _method(r)..makeRecurring = i.makeRec..source = 'bank');
          s.rec.addAll(mark);
          saved[i] = s.rec;
          if (s.newRec != null && i.variable) s.newRec!['variable'] = true;
        case BankAct.planned:
          i.existing!.addAll({'planned': false, 'amount': r.amount, 'date': r.day, 'dayKnown': true, if (acc.isNotEmpty) 'accountId': acc, ...mark});
        case BankAct.transfer:
          if (!_transfer(i, mark)) continue;
        case BankAct.refund: continue; // μετά, όταν θα υπάρχουν όλα τα έξοδα
        default:
      }
      n++;
    }
    for (final i in items) {
      if (i.act != BankAct.refund || i.ask != BankAsk.none) continue;
      final t = i.target is BankItem ? saved[i.target] : i.target as J?;
      if (_refund(i, t)) n++;
    }
    _learn();
    if (acc.isNotEmpty) {
      db.settings['bankAccs'] = {..._map('bankAccs'), st.key: acc};
      if (setBalance) db.saveBal(db.accById(acc)!, _str(st.closing), st.date);
    }
    return (count: n, undo: () { db.data..clear()..addAll((jsonDecode(before) as Map).cast<String, dynamic>()); });
  }

  static String _str(double v) => numFmt(v).replaceAll('.', '');

  String _method(BankRow r) {
    final all = [for (final m in (db.settings['methods'] as List?) ?? const []) strOf(m)];
    return all.where((m) => normS(m).contains(r.kind == BankKind.card ? 'καρτ' : 'τραπεζ')).firstOrNull ?? '';
  }

  /// Μεταφορά: δεν είναι έσοδο ούτε έξοδο. Χωρίς κανέναν λογαριασμό στην εφαρμογή δεν έχει πού να γραφτεί.
  bool _transfer(BankItem i, J mark) {
    final r = i.row, other = i.other == acc ? '' : i.other;
    final both = acc.isNotEmpty && other.isNotEmpty;
    if (acc.isEmpty && other.isEmpty) return false;
    final own = acc.isNotEmpty ? acc : other;
    final into = acc.isNotEmpty ? r.income : !r.income;
    final d = AccMoveDraft(both && r.income ? other : own, both ? 'transfer' : into ? 'in' : 'out')
      ..to = r.income ? acc : other
      ..amountStr = _str(r.amount)
      ..date = r.day
      ..text = i.note;
    final res = db.saveAccMove(d);
    // το σημάδι μπαίνει μόνο στη δική μας πλευρά: η άλλη θα ταιριάξει όταν περάσει το PDF της άλλης τράπεζας
    for (final (a, m) in res.added) { if (a['id'] == own) m.addAll(mark); }
    return res.error == null;
  }

  /// Επιστροφή: τα χρήματα μπαίνουν στον λογαριασμό χωρίς να γίνουν έσοδο, και το έξοδο που αφορούν μικραίνει
  bool _refund(BankItem i, J? t) {
    final r = i.row;
    if (t != null) {
      final paid = db.paidOf(t);
      t['refunds'] = [...listOf(t['refunds']), <String, dynamic>{'from': r.text, 'amount': r.amount, 'date': r.day, 'bankRef': i.ref}];
      db.applyRefunds(t, paid);
    }
    if (acc.isEmpty) return t != null;
    final res = db.saveAccMove(AccMoveDraft(acc, 'in')..amountStr = _str(r.amount)..date = r.day..text = 'Επιστροφή από ${r.text}');
    for (final (_, m) in res.added) { m.addAll({'bankRef': i.ref, 'bankText': r.text, 'bankKey': bankKey(r)}); }
    return res.error == null;
  }

  /// Η μέρα πριν από την πρώτη κίνηση του PDF
  String _dayBefore() => shiftDay(st.rows.map((r) => r.day).fold(st.date, (a, b) => lt(b, a) ? b : a), -1);

  /// Αν ο χρήστης έγραψε υπόλοιπο στον άλλο λογαριασμό μετά από τη μεταφορά, αυτή δεν αλλάζει το σημερινό υπόλοιπο. Επιστρέφει πότε το έγραψε.
  String? balanceSetAfter(BankItem i) {
    final days = [for (final h in listOf(db.accById(i.other)?['history'])) strOf(h['date'])]..sort();
    return days.isNotEmpty && lt(i.row.day, days.last) ? days.last : null;
  }

  /// Νέος λογαριασμός, με το υπόλοιπο που είχε πριν από την πρώτη κίνηση
  String _createAcc() {
    final id = 'a${uid()}';
    db.accounts.add({
      'id': id, 'bank': st.bank, 'name': 'Λογαριασμός …${st.last4}', 'owner': '', 'currency': 'EUR', 'kind': 'current', 'archived': false, 'maturity': '', 'order': db.accounts.length,
      'history': [<String, dynamic>{'date': _dayBefore(), 'balance': st.opening}], 'moves': <dynamic>[],
    });
    return id;
  }

  void _learn() {
    final rules = {..._map('bankRules')};
    for (final i in items) {
      final k = bankKey(i.row);
      if (k.isEmpty || i.ask != BankAsk.none) continue;
      // «είναι η ίδια»: μαθαίνει από την κατηγορία που είχε βάλει ο χρήστης
      final same = i.act == BankAct.same && !i.known ? strOf(i.existing!['categoryId']) : '';
      if (same.isNotEmpty) rules.putIfAbsent('${i.row.type}|$k', () => {'cat': same});
      if (!i.learn || i.act == BankAct.same) continue;
      rules['${i.row.type}|$k'] = i.act == BankAct.transfer ? {'act': 'transfer', 'other': i.other} : i.act == BankAct.refund ? {'act': 'refund'} : {'cat': i.cat};
    }
    db.settings['bankRules'] = rules;
  }
}
