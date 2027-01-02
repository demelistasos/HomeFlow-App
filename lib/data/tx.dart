// HomeFlow · Κινήσεις, πάγια, υπενθυμίσεις, φίλτρα και αναζήτηση
// (αντίστοιχο των form.js, list.js, recurring.js, search.js και μέρους των model.js, accounts.js, extras.js)
import 'dart:typed_data';

import '../core/format.dart';
import 'currency.dart';
import 'db.dart';
import 'help.dart';
import 'model.dart';
import 'phase4.dart' show stableSorted;

const accKindsPay = ['current', 'cash', 'deposit', 'other'];

/// Πεζά, χωρίς τόνους, «ς» → «σ» (για αναζήτηση)
String normS(dynamic s) {
  final t = strOf(s).toLowerCase();
  final out = Uint16List(t.length);
  for (var i = 0; i < t.length; i++) { final c = t.codeUnitAt(i); out[i] = c < 0x80 ? c : _plain[c] ?? c; }
  return String.fromCharCodes(out);
}

/// Τονισμένα ελληνικά, τελικό σίγμα και τονισμένα λατινικά (é, ü κ.λπ.) → απλό γράμμα
final _plain = () {
  const from = 'άέήίόύώϊϋΐΰςàáâãäåèéêëìíîïòóôõöùúûü', to = 'αεηιουωιυιυσaaaaaaeeeeiiiiooooouuuu';
  return {for (var i = 0; i < from.length; i++) from.codeUnitAt(i): to.codeUnitAt(i)};
}();

const _gr2lat = {'α': 'a', 'β': 'v', 'γ': 'g', 'δ': 'd', 'ε': 'e', 'ζ': 'z', 'η': 'i', 'θ': 'th', 'ι': 'i', 'κ': 'k', 'λ': 'l', 'μ': 'm', 'ν': 'n', 'ξ': 'ks', 'ο': 'o', 'π': 'p', 'ρ': 'r', 'σ': 's', 'τ': 't', 'υ': 'i', 'φ': 'f', 'χ': 'h', 'ψ': 'ps', 'ω': 'o'};

/// «Σκελετός» ήχου: ίδιος για ελληνικά και λατινικά (π.χ. «μαρια» = «maria»)
String skel(dynamic s) => normS(s)
    .replaceAllMapped(RegExp('[α-ω]'), (m) => _gr2lat[m[0]] ?? m[0]!)
    .replaceAll('ph', 'f').replaceAll('ch', 'h').replaceAll(RegExp('[cq]'), 'k').replaceAll('x', 'ks').replaceAll(RegExp('[yu]'), 'i')
    .replaceAll('w', 'o').replaceAll(RegExp('tz|dz|j'), 'z').replaceAll('oi', 'o').replaceAllMapped(RegExp(r'([a-z])\1'), (m) => m[1]!);

/// Τα φίλτρα της σελίδας «Κινήσεις»
class ListFilter {
  int year = now.year; // 0 = όλες οι χρονιές
  int month = 0; // 0 = όλοι οι μήνες
  String type = 'all', cat = '', q = '';
  bool get any => cat.isNotEmpty || q.isNotEmpty || type != 'all' || month != 0;
  void clear() { cat = ''; q = ''; type = 'all'; month = 0; }
}

/// Ό,τι γράφει η φόρμα κίνησης
class TxDraft {
  TxDraft({required this.type});
  String? id;
  String type;
  String amountStr = '', categoryId = '', note = '', date = todayStr(), person = '', method = '', tenantId = '', recurringId = '', accountId = '';
  bool dayKnown = true, planned = false, makeRecurring = false, accTouched = false, allCats = false;
  List<String> covers = [];
  String? source, created;
  List<dynamic>? attachments;
  /// Όσα μας επέστρεψαν για αυτό το έξοδο: {from, amount, date}
  List<dynamic>? refunds;
  int batchCount = 0;

  factory TxDraft.of(J t, double paid) => TxDraft(type: strOf(t['type']))
    ..id = strOf(t['id'])
    ..amountStr = numFmt(paid).replaceAll('.', '')
    ..categoryId = strOf(t['categoryId'])
    ..note = strOf(t['note'])
    ..date = strOf(t['date'])
    ..dayKnown = t['dayKnown'] != false
    ..person = strOf(t['person'])
    ..method = strOf(t['method'])
    ..planned = t['planned'] == true
    ..tenantId = strOf(t['tenantId'])
    ..recurringId = strOf(t['recurringId'])
    ..accountId = strOf(t['accountId'])
    ..covers = [for (final c in (t['covers'] as List?) ?? const []) '$c']
    ..source = t['source'] as String?
    ..created = t['created'] as String?
    ..attachments = t['attachments'] as List?
    ..refunds = t['refunds'] as List?;
}

/// Αποτέλεσμα αποθήκευσης κίνησης
class TxSaved {
  TxSaved(this.rec, this.before, this.newRec);
  final J rec;
  final J? before; // η κίνηση πριν από την αλλαγή
  final J? newRec; // νέο πάγιο (αν ζητήθηκε «κάθε μήνα»)
}

/// Ό,τι γράφει το παράθυρο πάγιου
class RecDraft {
  RecDraft({required this.type});
  String? id;
  String type, amountStr = '', categoryId = '', note = '', from = curYM(), person = '', method = '', accountId = '', until = '', totalStr = '';
  int day = now.day, every = 1;
  bool variable = false;

  factory RecDraft.of(J r) => RecDraft(type: strOf(r['type']))
    ..id = strOf(r['id'])
    ..amountStr = numFmt(numOf(r['amount'])).replaceAll('.', '')
    ..categoryId = strOf(r['categoryId'])
    ..note = strOf(r['note'])
    ..day = truthy(r['day']) ? numOf(r['day']).toInt() : 1
    ..every = truthy(r['every']) ? numOf(r['every']).toInt() : 1
    ..from = strOf(r['from'])
    ..person = strOf(r['person'])
    ..method = strOf(r['method'])
    ..accountId = strOf(r['accountId'])
    ..until = strOf(r['until'])
    ..totalStr = truthy(r['total']) ? '${numOf(r['total']).toInt()}' : ''
    ..variable = r['variable'] == true;
}

class SearchHit {
  SearchHit(this.group, this.icon, this.title, {this.sub = '', this.amt = '', this.amtType, this.kbd = '', required this.go});
  final String group, icon, title, sub, amt, kbd;
  final String? amtType; // 'income' / 'expense' για χρώμα
  final SearchGo go;
}

/// Πού πάει ένα αποτέλεσμα αναζήτησης
class SearchGo {
  const SearchGo(this.kind, [this.args = const {}]);
  final String kind; // page, form, tx, list
  final Map<String, dynamic> args;
}

/// Σελίδες και ενέργειες της αναζήτησης: εικονίδιο, τίτλος, λέξεις, πού πάει, πλήκτρα
const searchCommands = <(String, String, String, SearchGo, String)>[
  ('➖', 'Νέο έξοδο', 'καταχωρηση εξοδο πληρωμη', SearchGo('form', {'type': 'expense'}), 'Ctrl+E'),
  ('➕', 'Νέο έσοδο', 'καταχωρηση εσοδο', SearchGo('form', {'type': 'income'}), 'Ctrl+I'),
  ('🏠', 'Αρχική', 'αρχικη μηνας', SearchGo('page', {'page': 'home'}), 'Ctrl+1'),
  ('🔔', 'Υπενθυμίσεις', 'να θυμηθω υπενθυμισεις εκκρεμοτητες', SearchGo('page', {'page': 'home', 'tab': 'remind'}), ''),
  ('📌', 'Προγραμματισμένα', 'παγια εγινε', SearchGo('page', {'page': 'home', 'tab': 'planned'}), ''),
  ('📋', 'Κινήσεις', 'λιστα ολες', SearchGo('page', {'page': 'list'}), 'Ctrl+2'),
  ('🔑', 'Ενοίκια', 'ενοικιαστες', SearchGo('page', {'page': 'rent'}), 'Ctrl+3'),
  ('💰', 'Λογαριασμοί', 'χρηματα τραπεζεσ λογαριασμοι υπολοιπα', SearchGo('page', {'page': 'money'}), 'Ctrl+4'),
  ('🔁', 'Πάγια', 'επαναλαμβανομενα', SearchGo('page', {'page': 'recurring'}), 'Ctrl+5'),
  ('🏛️', 'Εφορία', 'φοροι ενφια δοσεισ', SearchGo('page', {'page': 'tax'}), 'Ctrl+6'),
  ('🤝', 'Οφειλές', 'οφειλεσ χρωστανε δανεικα', SearchGo('page', {'page': 'people'}), 'Ctrl+7'),
  ('🚗', 'Αυτοκίνητα', 'σερβισ χιλιομετρα κτεο', SearchGo('page', {'page': 'cars'}), 'Ctrl+8'),
  ('🌱', 'Χωράφι', 'ποτισμα', SearchGo('page', {'page': 'field'}), 'Ctrl+9'),
  ('🗓️', 'Ημερολόγιο πληρωμών', 'ημερολογιο πληρωμεσ μηνασ', SearchGo('page', {'page': 'home', 'tab': 'cal'}), ''),
  ('🛡️', 'Ασφάλειες και τέλη κυκλοφορίας', 'ασφαλεια τελη κυκλοφοριασ', SearchGo('page', {'page': 'recurring', 'tab': 'pol'}), ''),
  ('📅', 'Έτος', 'χρονια ετοσ πινακασ excel', SearchGo('page', {'page': 'year'}), ''),
  ('📈', 'Ιστορικό χρόνων', 'παλια χρονια', SearchGo('page', {'page': 'history'}), ''),
  ('👥', 'Μέλη', 'προσωπα ονοματα ομαδα οικογενεια μελη λογαριασμοσ προσκληση', SearchGo('page', {'page': 'settings', 'tab': 'family'}), ''),
  ('👥', 'Δραστηριότητα', 'ιστορικο οικογενεια μελη ποιοσ ειδοποιησεισ αλλαγεσ', SearchGo('page', {'page': 'activity'}), ''),
  ('⚙️', 'Ρυθμίσεις', 'ρυθμισεισ', SearchGo('page', {'page': 'settings', 'tab': 'general'}), 'Ctrl+0'),
  ('🌙', 'Σκούρα / φωτεινή εμφάνιση', 'dark mode σκουρο θεμα εμφανιση', SearchGo('page', {'page': 'settings', 'tab': 'general'}), ''),
  ('🔒', 'PIN στο άνοιγμα', 'κωδικοσ κλειδωμα pin', SearchGo('page', {'page': 'settings', 'tab': 'general'}), ''),
  ('🔠', 'Μέγεθος γραμμάτων', 'γραμματα μεγαλα', SearchGo('page', {'page': 'settings', 'tab': 'general'}), ''),
  ('🛟', 'Αντίγραφα ασφαλείας (cloud, USB)', 'backup αντιγραφο onedrive usb', SearchGo('page', {'page': 'settings', 'tab': 'data'}), ''),
  ('🧹', 'Εκκαθάριση δεδομένων, ξεκίνημα από την αρχή', 'reset σβησιμο διαγραφη ολα', SearchGo('page', {'page': 'settings', 'tab': 'data'}), ''),
  ('🔔', 'Νέα υπενθύμιση', 'υπενθυμιση σημειωση θυμηθω', SearchGo('note'), ''),
  ('📊', 'Συγκεντρωτικό Excel', 'εκτυπωση excel αρχειο', SearchGo('excel'), 'Ctrl+P'),
  ('📄', 'PDF μήνα (σύνοψη για αρχείο ή λογιστή)', 'εκτυπωση pdf συνοψη μηνα λογιστησ', SearchGo('pdf'), ''),
  ('⬇', 'Κινήσεις από PDF τράπεζας', 'τραπεζα pdf εισαγωγη κινηση λογαριασμου αυτοματα', SearchGo('bank'), ''),
  ('⬇', 'Έσοδα και έξοδα από δικό σας Excel', 'excel xls εισαγωγη αρχειο περασμα', SearchGo('excel-in'), ''),
  ('❓', 'Βοήθεια', 'βοηθεια οδηγιεσ πωσ', SearchGo('help'), 'F1'),
];
const _quick = ['Νέο έξοδο', 'Νέο έσοδο', 'Υπενθυμίσεις', 'Ημερολόγιο πληρωμών', 'Ενοίκια', 'Συγκεντρωτικό Excel', 'Βοήθεια'];

extension TxLogic on Db {
  // ======================= ενοίκια, λογαριασμοί =======================
  num shareOf(J? t) => t != null && t['share'] != null ? numOf(t['share']) : 100;

  J? accById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final a in accounts) { if (a['id'] == id) return a; }
    return null;
  }

  String accLabel(J? a) => a == null ? '' : '${truthy(a['bank']) ? '${a['bank']} · ' : ''}${strOf(a['name'])}';

  List<J> payAccounts() => accounts.where((a) => a['archived'] != true && a['currency'] == 'EUR' && accKindsPay.contains(a['kind'])).toList();

  /// Πόσες φορές χρησιμοποιήθηκε κάθε λογαριασμός τον τελευταίο χρόνο
  Map<String, int> accUsage() {
    final since = shiftDay(todayStr(), -365);
    final u = <String, int>{};
    for (final t in transactions) {
      if (truthy(t['accountId']) && !lt(strOf(t['date']), since)) u[strOf(t['accountId'])] = (u[strOf(t['accountId'])] ?? 0) + 1;
    }
    return u;
  }

  /// Οι λογαριασμοί που φαίνονται αμέσως στη φόρμα. Ως [max]: όλοι, με τη σειρά του χρήστη.
  /// Περισσότεροι: τα μετρητά και οι πιο συχνοί του τελευταίου χρόνου. Τα μετρητά πάντα πρώτα, και ο επιλεγμένος πάντα μέσα.
  List<J> topAccounts(String? sel, [int max = 6]) {
    final all = stableSorted(payAccounts(), (x, y) => numOf(x['order']).compareTo(numOf(y['order'])));
    final cash = all.where((a) => a['kind'] == 'cash').take(1).toList();
    var rest = all.where((a) => !cash.contains(a)).toList();
    if (all.length > max) {
      final u = accUsage();
      rest = stableSorted(rest, (x, y) => (u[y['id']] ?? 0) - (u[x['id']] ?? 0)).take(max - cash.length).toList();
    }
    final top = [...cash, ...rest];
    final cur = accById(sel);
    if (cur != null && !top.contains(cur)) top.add(cur);
    return top;
  }

  // ---------- μετρητά: ο λογαριασμός και ο τρόπος πληρωμής πάνε μαζί ----------
  bool isCashAcc(String id) => accById(id)?['kind'] == 'cash';
  bool isCashMethod(String m) => normS(m).startsWith('μετρητ');
  /// Πώς λέγονται τα μετρητά στους τρόπους πληρωμής του χρήστη ('' αν τα έχει σβήσει)
  String get cashMethod => [for (final m in (settings['methods'] as List?) ?? const []) strOf(m)].where(isCashMethod).firstOrNull ?? '';

  /// Ο τρόπος πληρωμής αφού άλλαξε ο λογαριασμός από [prev] σε [acc]
  String methodForAcc(String prev, String acc, String method) {
    if (isCashAcc(acc)) return isCashMethod(method) || cashMethod.isEmpty ? method : cashMethod;
    return isCashMethod(method) && (acc.isNotEmpty || isCashAcc(prev)) ? '' : method;
  }

  /// Ο λογαριασμός αφού διαλέχτηκε ο τρόπος πληρωμής [method]
  String accForMethod(String acc, String method) {
    if (isCashMethod(method)) {
      if (isCashAcc(acc)) return acc;
      final cash = payAccounts().where((a) => a['kind'] == 'cash').firstOrNull;
      return cash == null ? acc : strOf(cash['id']);
    }
    return method.isNotEmpty && isCashAcc(acc) ? '' : acc;
  }

  /// Ο λογαριασμός που χρησιμοποιήθηκε τελευταία για μια κατηγορία
  void rememberAcc(String cat, String acc) {
    if (cat.isEmpty) return;
    final m = ((settings['accByCat'] as Map?) ?? <String, dynamic>{}).cast<String, dynamic>();
    if (acc.isNotEmpty) { m[cat] = acc; } else { m.remove(cat); }
    settings['accByCat'] = m;
  }

  String suggestAcc(String cat) {
    final id = strOf((settings['accByCat'] as Map?)?[cat]);
    final a = accById(id);
    return a != null && a['archived'] != true ? id : '';
  }

  // ======================= φόρμα κίνησης =======================
  /// Πόσες φορές χρησιμοποιήθηκε κάθε κατηγορία τον τελευταίο χρόνο
  Map<String, int> usageCount(String type) {
    final since = shiftDay(todayStr(), -365);
    final c = <String, int>{};
    for (final t in transactions) {
      if (t['type'] == type && !lt(strOf(t['date']), since)) c[strOf(t['categoryId'])] = (c[strOf(t['categoryId'])] ?? 0) + 1;
    }
    return c;
  }

  /// Οι κατηγορίες της φόρμας: οι πιο συχνές πρώτα
  List<J> formCats(String type, String sel) {
    final usage = usageCount(type);
    final cats = activeCats(type);
    if (sel.isNotEmpty && !cats.any((c) => c['id'] == sel)) { final c = catById(sel); if (c != null) cats.add(c); }
    final idx = {for (var i = 0; i < cats.length; i++) cats[i]: i};
    cats.sort((a, b) {
      final d = (usage[b['id']] ?? 0) - (usage[a['id']] ?? 0);
      if (d != 0) return d;
      final o = numOf(a['order']).compareTo(numOf(b['order']));
      return o != 0 ? o : idx[a]!.compareTo(idx[b]!);
    });
    return cats;
  }

  /// Οι πιο συχνές σημειώσεις μιας κατηγορίας
  List<String> frequentNotes(String cid, [int max = 8]) {
    final c = <String, int>{};
    final first = <String, int>{};
    var i = 0;
    for (final t in transactions) {
      if (t['categoryId'] != cid || !truthy(t['note'])) continue;
      final k = strOf(t['note']).trim();
      if (k.isNotEmpty && k.length < 40) { c[k] = (c[k] ?? 0) + 1; first.putIfAbsent(k, () => i++); }
    }
    final keys = c.keys.toList()..sort((a, b) { final d = c[b]! - c[a]!; return d != 0 ? d : first[a]!.compareTo(first[b]!); });
    return keys.take(max).toList();
  }

  J? formTenant(TxDraft f) => f.type == 'income' && f.tenantId.isNotEmpty && tenants.isNotEmpty && f.categoryId == rentCatId() ? tenantById(f.tenantId) : null;

  /// Οι ενοικιαστές που φαίνονται στη φόρμα (όσοι δεν είχαν φύγει πριν από τη μέρα της πληρωμής)
  List<J> formTenants(TxDraft f) {
    if (!(f.type == 'income' && f.categoryId.isNotEmpty && tenants.isNotEmpty && f.categoryId == rentCatId())) return [];
    final ym = f.date.length >= 7 ? f.date.substring(0, 7) : curYM();
    return tenants.where((t) => !truthy(t['end']) || !lt(strOf(t['end']), ym) || t['id'] == f.tenantId).toList();
  }

  /// Πληρωμή ενοικίου για πολλούς μήνες: όταν το ποσό είναι πάνω από ένα ενοίκιο, ρωτάει για ποιους μήνες είναι
  List<({String k, String label})>? coverOptions(TxDraft f, double? amt) {
    final t = formTenant(f);
    if (t == null || amt == null || amt.isNaN || amt == 0) return null;
    final s = f.date.substring(0, 7), due = tenantRent(t, s);
    if (due == 0 || amt <= due + 0.005) return null;
    final n = jsRound(amt / due).clamp(2, 6);
    List<String> span(String from, int k) => [for (var i = 0; i < k; i++) addMonths(from, i)];
    String name(List<String> arr) => arr.map((x) => months[int.parse(x.substring(5)) - 1]).join(' + ');
    final opts = [(k: '', label: 'Ενοίκιο ${months[int.parse(s.substring(5)) - 1]} + παλιά οφειλή')];
    final back = span(addMonths(s, -(n - 1)), n), fwd = span(s, n);
    opts.add((k: back.join(','), label: name(back)));
    if (fwd.join(',') != back.join(',')) opts.add((k: fwd.join(','), label: '${name(fwd)} (προπληρωμή)'));
    return opts;
  }

  /// Έλεγχος της φόρμας. Επιστρέφει μήνυμα λάθους ή null.
  String? checkTx(TxDraft f) {
    final amt = parseAmount(f.amountStr);
    if (amt == null || amt.isNaN || amt <= 0) return 'Γράψτε ένα ποσό μεγαλύτερο από 0.';
    if (f.categoryId.isEmpty) return 'Διαλέξτε κατηγορία.';
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(f.date)) return 'Η ημερομηνία δεν είναι σωστή.';
    return null;
  }

  /// Αποθήκευση κίνησης (νέα ή αλλαγή), όπως το saveForm() του παλιού HomeFlow
  TxSaved saveTx(TxDraft f) {
    final amt = parseAmount(f.amountStr)!;
    final isRent = f.type == 'income' && tenants.isNotEmpty && f.categoryId == rentCatId();
    final ten = isRent && f.tenantId.isNotEmpty ? tenantById(f.tenantId) : null;
    final sh = ten != null ? shareOf(ten) : 100;
    final rec = <String, dynamic>{
      'tenantId': isRent ? f.tenantId : '', 'recurringId': f.recurringId,
      if (sh != 100) 'rentAmount': amt,
      'id': f.id ?? uid(), 'date': f.date, 'dayKnown': f.dayKnown, 'type': f.type, 'amount': sh != 100 ? round2(amt * sh / 100) : amt, 'categoryId': f.categoryId,
      'note': f.note, 'person': f.person, 'method': f.method, 'planned': f.planned,
      'source': f.source ?? 'app', 'created': f.created ?? DateTime.now().toUtc().toIso8601String(),
      if ((f.attachments ?? const []).isNotEmpty) 'attachments': f.attachments,
      if (f.accountId.isNotEmpty) 'accountId': f.accountId,
      if (isRent && f.tenantId.isNotEmpty && f.covers.length > 1 && coverOptions(f, amt) != null) 'covers': f.covers,
    };
    if (f.type == 'expense' && (f.refunds ?? const []).isNotEmpty) { rec['refunds'] = f.refunds; applyRefunds(rec, amt); }
    if (f.id == null || f.accTouched) rememberAcc(strOf(rec['categoryId']), f.accountId);
    if (f.id != null) {
      final i = transactions.indexWhere((t) => t['id'] == f.id);
      final before = Map<String, dynamic>.of(transactions[i]);
      transactions[i] = rec;
      return TxSaved(rec, before, null);
    }
    transactions.add(rec);
    J? newRec;
    if (f.makeRecurring) {
      newRec = {
        'id': 'r${uid()}', 'type': rec['type'], 'amount': amt, 'categoryId': rec['categoryId'], 'note': rec['note'], 'day': int.parse(f.date.substring(8, 10)), 'every': 1,
        'from': f.date.substring(0, 7), 'until': '', 'person': rec['person'], 'method': rec['method'], 'active': true, 'skip': <dynamic>[],
        if (f.accountId.isNotEmpty) 'accountId': f.accountId,
      };
      recurring.add(newRec);
      rec['recurringId'] = newRec['id'];
      generateRecurring();
    }
    return TxSaved(rec, null, newRec);
  }

  double refunded(J t) => round2(listOf(t['refunds']).fold<double>(0, (a, r) => a + numOf(r['amount'])));

  /// Στα έξοδα μετράει ό,τι έμεινε σε εμάς. Το «rentAmount» κρατά όσα πληρώθηκαν (paidOf), όπως στα ενοίκια με μερίδιο.
  void applyRefunds(J t, double paid) => t..['rentAmount'] = paid..['amount'] = round2(paid > refunded(t) ? paid - refunded(t) : 0);

  /// «πληρώσατε 50,00 €, σας επέστρεψαν 30,00 €»
  String refundText(J t) => listOf(t['refunds']).isEmpty ? '' : 'πληρώσατε ${eur(paidOf(t))}, σας επέστρεψαν ${eur(refunded(t))}';

  /// Αναίρεση νέας κίνησης (και του πάγιου που φτιάχτηκε μαζί)
  void undoNewTx(TxSaved s) {
    transactions.removeWhere((t) => t['id'] == s.rec['id'] || (s.newRec != null && t['recurringId'] == s.newRec!['id']));
    if (s.newRec != null) recurring.removeWhere((r) => r['id'] == s.newRec!['id']);
  }

  void undoEditTx(TxSaved s) {
    final j = transactions.indexWhere((t) => t['id'] == s.before!['id']);
    if (j >= 0) transactions[j] = s.before!;
  }

  /// Διαγραφή κίνησης. Αν ήταν από πάγιο, να μην ξαναφτιαχτεί αυτόν τον μήνα.
  ({J t, J? r, String ym})? deleteTx(String id) {
    final t = transactions.where((x) => x['id'] == id).firstOrNull;
    if (t == null) return null;
    transactions.removeWhere((x) => x['id'] == id);
    final r = truthy(t['recurringId']) ? recurring.where((x) => x['id'] == t['recurringId']).firstOrNull : null;
    final ym = r != null ? recMonth(t) : strOf(t['date']).substring(0, 7);
    if (r != null) {
      final skip = [...((r['skip'] as List?) ?? const [])];
      if (!skip.contains(ym)) r['skip'] = [...skip, ym];
    }
    return (t: t, r: r, ym: ym);
  }

  void undoDelete(({J t, J? r, String ym}) d) {
    transactions.add(d.t);
    if (d.r != null) d.r!['skip'] = [...((d.r!['skip'] as List?) ?? const [])]..remove(d.ym);
  }

  // ======================= πάγια =======================
  String freqText(J r) {
    final e = truthy(r['every']) ? numOf(r['every']).toInt() : 1;
    final f = e == 1 ? 'Κάθε μήνα' : e == 12 ? 'Μία φορά τον χρόνο' : 'Κάθε $e μήνες';
    return '$f, στις ${truthy(r['day']) ? numOf(r['day']).toInt() : 1} του μήνα';
  }

  List<J> recList(String type) {
    final l = recurring.where((r) => r['type'] == type).toList();
    l.sort((a, b) {
      final d = (truthy(b['active']) ? 1 : 0) - (truthy(a['active']) ? 1 : 0);
      return d != 0 ? d : catName(a['categoryId']).compareTo(catName(b['categoryId']));
    });
    return l;
  }

  double recMonthly(String type) => round2(recurring.where((r) => truthy(r['active']) && !recEnded(r) && r['type'] == type)
      .fold<double>(0, (a, r) => a + numOf(r['amount']) / (truthy(r['every']) ? numOf(r['every']) : 1)));

  String? checkRec(RecDraft d) {
    final amt = parseAmount(d.amountStr);
    if (amt == null || amt.isNaN || amt <= 0) return 'Γράψτε ένα ποσό μεγαλύτερο από 0.';
    if (d.categoryId.isEmpty) return 'Διαλέξτε κατηγορία.';
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(d.from)) return 'Διαλέξτε μήνα έναρξης.';
    if (d.until.isNotEmpty && lt(d.until, d.from)) return 'Ο τελευταίος μήνας είναι πριν από την έναρξη.';
    final total = d.totalStr.isEmpty ? null : int.tryParse(d.totalStr);
    if (d.totalStr.isNotEmpty && !(total != null && total >= 1)) return 'Οι δόσεις πρέπει να είναι αριθμός.';
    if (total != null && d.until.isEmpty) return 'Για τις δόσεις, διαλέξτε και τον μήνα της τελευταίας δόσης.';
    return null;
  }

  J saveRec(RecDraft d) {
    final amt = parseAmount(d.amountStr)!;
    final total = d.totalStr.isEmpty ? null : int.tryParse(d.totalStr);
    final fields = <String, dynamic>{
      'type': d.type, 'amount': amt, 'categoryId': d.categoryId, 'note': d.note, 'day': d.day, 'every': d.every, 'from': d.from, 'person': d.person, 'method': d.method,
      'until': d.until, 'total': total, 'variable': d.variable, 'accountId': d.accountId,
    };
    J r;
    if (d.id != null) {
      r = recurring.firstWhere((x) => x['id'] == d.id);
      r.addAll(fields);
      // οι προγραμματισμένες (όχι οι πληρωμένες) ξαναφτιάχνονται με τα νέα στοιχεία
      transactions.removeWhere((t) => t['recurringId'] == r['id'] && t['planned'] == true);
    } else {
      r = {'id': 'r${uid()}', 'active': true, 'skip': <dynamic>[], ...fields};
      recurring.add(r);
    }
    generateRecurring();
    return r;
  }

  int recPending(J r) => transactions.where((t) => t['recurringId'] == r['id'] && t['planned'] == true).length;

  void stopRec(J r) {
    r['active'] = false;
    transactions.removeWhere((t) => t['recurringId'] == r['id'] && t['planned'] == true);
  }

  void resumeRec(J r) {
    r['active'] = true;
    if (lt(strOf(r['from']), curYM())) r['from'] = curYM();
    generateRecurring();
  }

  // ======================= δικές μου υπενθυμίσεις =======================
  String? checkNote(String text, String date, String amountStr) {
    if (text.trim().isEmpty) return 'Γράψτε περιγραφή.';
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) return 'Διαλέξτε ημερομηνία.';
    final amt = amountStr.trim().isEmpty ? null : parseAmount(amountStr);
    if (amountStr.trim().isNotEmpty && (amt == null || amt.isNaN)) return 'Το ποσό δεν είναι σωστό.';
    return null;
  }

  J saveNote(String? id, String text, String date, String amountStr) {
    final amt = amountStr.trim().isEmpty ? null : parseAmount(amountStr);
    final rec = <String, dynamic>{'id': id ?? 'n${uid()}', 'date': date, 'text': text.trim(), 'amount': amt == null || amt == 0 ? null : amt, 'done': false};
    final i = notes.indexWhere((x) => x['id'] == rec['id']);
    if (i >= 0) { notes[i] = {...notes[i], ...rec}; return notes[i]; }
    notes.add(rec);
    return rec;
  }

  // ======================= Κινήσεις: φίλτρα =======================
  List<int> yearsWithTx() => ({for (final t in countedTx) yOf(t)}.toList()..sort());

  List<J> filteredList(ListFilter f) {
    final qt = normS(f.q.trim()).split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    // ένα ποσό έχει μόνο ψηφία και σημεία: χωρίς τέτοιο στην αναζήτηση, δεν χρειάζεται να γραφτεί για κάθε κίνηση
    final nums = qt.any((x) => RegExp(r'^[0-9.,\-]+$').hasMatch(x));
    final names = qt.isEmpty ? const <String, String>{} : {for (final c in categories) strOf(c['id']): normS(c['name'])};
    final out = countedTx.where((t) {
      if (f.year != 0 && yOf(t) != f.year) return false;
      if (f.month != 0 && mOf(t) != f.month) return false;
      if (f.type != 'all' && t['type'] != f.type) return false;
      if (f.cat.isNotEmpty && t['categoryId'] != f.cat) return false;
      if (qt.isNotEmpty) {
        final tn = truthy(t['tenantId']) ? tenantById(t['tenantId']) : null;
        final amt = nums ? ' ${numFmt(numOf(t['amount']))} ${jsNum(t['amount']).replaceAll('.', ',')}' : '';
        final hay = '${names[t['categoryId']] ?? normS(catName(t['categoryId']))} ${normS('${strOf(t['note'])} ${strOf(t['person'])} ${strOf(t['method'])} ${strOf(tn?['name'])}')}$amt';
        if (!qt.every(hay.contains)) return false;
      }
      return true;
    }).toList();
    final idx = {for (var i = 0; i < out.length; i++) out[i]: i};
    out.sort((a, b) {
      final d = strOf(b['date']).compareTo(strOf(a['date']));
      if (d != 0) return d;
      final c = strOf(b['created']).compareTo(strOf(a['created']));
      return c != 0 ? c : idx[a]!.compareTo(idx[b]!);
    });
    return out;
  }

  /// Οι κινήσεις σε CSV (για Excel: «;» και δεκαδικά με κόμμα)
  String txCsv(List<J> list) {
    String cell(dynamic v) { final s = strOf(v); return RegExp('[;"\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s; }
    final rows = <List<dynamic>>[
      ['Ημερομηνία', 'Τύπος', 'Κατηγορία', 'Σημείωση', 'Πρόσωπο', 'Τρόπος', 'Λογαριασμός', 'Ενοικιαστής', 'Ποσό', 'Προγραμματισμένο'],
      for (final t in [...list]..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date']))))
        [
          t['dayKnown'] == false ? strOf(t['date']).substring(0, 7) : t['date'], t['type'] == 'income' ? 'Έσοδο' : 'Έξοδο', catName(t['categoryId']), t['note'], t['person'], t['method'],
          accLabel(accById(strOf(t['accountId']))), truthy(t['tenantId']) ? (tenantById(t['tenantId'])?['name'] ?? '') : '',
          jsNum(round2(numOf(t['amount']))).replaceAll('.', ','), t['planned'] == true ? 'ναι' : '',
        ],
    ];
    return '﻿${rows.map((r) => r.map(cell).join(';')).join('\r\n')}\r\n';
  }

  // ======================= αναζήτηση παντού =======================
  List<SearchHit> searchAll(String q) {
    final toks = normS(q).split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    final sk = toks.map(skel).toList();
    final nq0 = normS(q);
    final qLat = RegExp('[a-z]').hasMatch(nq0), qGr = RegExp('[α-ω]').hasMatch(nq0);
    final lat = RegExp('[a-z]'), gr = RegExp('[α-ω]');
    bool hit(String text) {
      final h = normS(text);
      if (toks.every(h.contains)) return true;
      // ελληνικά ↔ λατινικά μόνο όταν το κείμενο έχει το «άλλο» αλφάβητο (π.χ. «μαρια» → Maria)
      if (!((qGr && lat.hasMatch(h)) || (qLat && gr.hasMatch(h)))) return false;
      final hs = skel(text);
      return sk.every((t) => t.length >= 3 && hs.contains(t));
    }

    if (toks.isEmpty) {
      return [for (final c in searchCommands) if (_quick.contains(c.$2)) SearchHit('Γρήγορα', c.$1, c.$2, kbd: c.$5, go: c.$4)];
    }
    final out = <SearchHit>[];
    for (final c in searchCommands) { if (hit('${c.$2} ${c.$3}')) out.add(SearchHit('Σελίδες και ενέργειες', c.$1, c.$2, kbd: c.$5, go: c.$4)); }
    for (var i = 0; i < helpTopics.length; i++) {
      final h = helpTopics[i];
      if (hit('${h.$2} ${h.$3.join(' ')} βοηθεια πωσ')) out.add(SearchHit('Βοήθεια', '❓', h.$2, go: SearchGo('help', {'topic': i})));
    }
    for (final t in tenants) {
      if (!hit('${t['name']} ${strOf(t['property'])} ενοικιαστησ ενοικιο')) continue;
      final b = tenantLedger(t).balance;
      out.add(SearchHit('Ενοικιαστές', '🏠', strOf(t['name']),
          sub: '${strOf(t['property'])}${truthy(t['end']) && lt(strOf(t['end']), curYM()) ? ' · αποχώρησε' : ''}', amt: b > 0.005 ? 'οφειλή ${eur(b)}' : '✓', go: const SearchGo('page', {'page': 'rent'})));
    }
    for (final p in people) { if (hit('${p['name']} ${strOf(p['note'])} οφειλη')) out.add(SearchHit('Οφειλές', '🤝', strOf(p['name']), go: const SearchGo('page', {'page': 'people'}))); }
    for (final p in policies) {
      if (!hit('${p['name']} ${strOf(p['what'])} ${strOf(p['company'])} ${strOf(p['number'])} ασφαλεια τελη')) continue;
      out.add(SearchHit('Ασφάλειες και τέλη', polIcon(p), '${p['name']}${truthy(p['what']) ? ' – ${p['what']}' : ''}',
          sub: truthy(p['next']) ? 'επόμενη ${shortDate(strOf(p['next']))}' : '', amt: truthy(p['amount']) ? eur(numOf(p['amount'])) : '', go: const SearchGo('page', {'page': 'recurring', 'tab': 'pol'})));
    }
    for (final c in cars) {
      final plate = strOf(c['plate']);
      if (hit('${c['name']} ${strOf(c['brand'])} ${strOf(c['model'])} $plate ${plate.replaceAll(RegExp(r'\s'), '')} αυτοκινητο')) out.add(SearchHit('Αυτοκίνητα', '🚗', strOf(c['name']), go: const SearchGo('page', {'page': 'cars'})));
    }
    for (final a in accounts) {
      if (a['archived'] == true || !hit('${strOf(a['bank'])} ${strOf(a['name'])} ${strOf(a['owner'])} λογαριασμοσ')) continue;
      final lb = accBalanceAt(a);
      out.add(SearchHit('Λογαριασμοί', '🏦', accLabel(a), sub: strOf(a['owner']), amt: lb != null ? money(lb.balance, strOf(a['currency'])) : '', go: SearchGo('acc', {'id': a['id'], 'kind': a['kind']})));
    }
    for (final t in taxes) {
      if (!hit('${t['name']} ${strOf(t['person'])} εφορια')) continue;
      final inst = listOf(t['installments']);
      out.add(SearchHit('Εφορία', '🏛️', '${t['name']} – ${strOf(t['person'])}', sub: '${inst.where((i) => truthy(i['paid'])).length} από ${inst.length} πληρωμένες', go: const SearchGo('page', {'page': 'tax'})));
    }
    for (final c in categories) {
      if (c['archived'] == true || !hit('${c['name']} κατηγορια')) continue;
      final y = now.year;
      out.add(SearchHit('Κατηγορίες', strOf(c['icon']), strOf(c['name']), sub: c['type'] == 'income' ? 'έσοδα' : 'έξοδα',
          amt: '${eur(sum(transactions.where((t) => t['categoryId'] == c['id'] && yOf(t) == y && t['planned'] != true)))} ($y)', go: SearchGo('list', {'year': y, 'cat': c['id']})));
    }
    // κινήσεις: κείμενο, κατηγορία, ποσό
    final txs = <J>[];
    final nums = toks.any((x) => RegExp(r'^[0-9.,\-]+$').hasMatch(x));
    for (final t in transactions) {
      final amt = nums ? '${numFmt(numOf(t['amount']))} ${jsNum(t['amount']).replaceAll('.', ',')}' : '';
      final hay = '${catName(t['categoryId'])} ${strOf(t['note'])} ${strOf(t['person'])} ${strOf(t['method'])} $amt ${dateLabel(t)} ${months[mOf(t) - 1]} ${strOf(tenantById(strOf(t['tenantId']))?['name'])}';
      if (hit(hay)) txs.add(t);
    }
    txs.sort((a, b) => strOf(b['date']).compareTo(strOf(a['date'])));
    final g = 'Κινήσεις (${txs.length})';
    for (final t in txs.take(40)) {
      out.add(SearchHit(g, catIcon(t['categoryId']), '${catName(t['categoryId'])}${truthy(t['note']) ? ' – ${t['note']}' : ''}',
          sub: '${dateLabel(t)}${t['planned'] == true ? ' · προγραμματισμένο' : ''}', amt: '${t['type'] == 'income' ? '+' : '−'} ${eur(numOf(t['amount']))}', amtType: strOf(t['type']),
          go: SearchGo('tx', {'id': t['id']})));
    }
    if (txs.length > 40) out.add(SearchHit(g, '📋', 'Όλες οι ${txs.length} κινήσεις με «$q»', go: SearchGo('list', {'year': 0, 'q': q})));
    // Πρώτα οι ομάδες που έχουν κάτι με όνομα που ταιριάζει ακριβώς
    final nq = normS(q).trim();
    int score(SearchHit r) { final t = normS(r.title); return t == nq ? 0 : t.startsWith(nq) ? 1 : t.contains(nq) ? 2 : 3; }
    final gBest = <String, int>{};
    for (final r in out) { final s = score(r); gBest[r.group] = (gBest[r.group] ?? 9) < s ? gBest[r.group]! : s; }
    final gOrder = <String>[];
    for (final r in out) { if (!gOrder.contains(r.group)) gOrder.add(r.group); }
    final ix = {for (var i = 0; i < out.length; i++) out[i]: i};
    out.sort((a, b) {
      var d = gBest[a.group]! - gBest[b.group]!;
      if (d != 0) return d;
      d = gOrder.indexOf(a.group) - gOrder.indexOf(b.group);
      if (d != 0) return d;
      d = score(a) - score(b);
      return d != 0 ? d : ix[a]! - ix[b]!;
    });
    return out;
  }
}

/// Ο αριθμός όπως τον γράφει η JavaScript (String(12.5) → «12.5», String(12) → «12»)
String jsNum(dynamic v) {
  final n = numOf(v);
  if (n == n.roundToDouble() && n.abs() < 1e15) return n.toInt().toString();
  return n.toString();
}
