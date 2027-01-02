// NIKOnomy · Τι άλλαξε στα δεδομένα, εγγραφή προς εγγραφή
//
// Το αρχείο γράφεται ολόκληρο σε κάθε αποθήκευση. Για να μοιράζεται μια οικογένεια τα ίδια δεδομένα,
// χρειάζεται να ξέρουμε ποια εγγραφή προστέθηκε, άλλαξε ή σβήστηκε. Εδώ τα δεδομένα χωρίζονται σε
// εγγραφές («transactions/t1», «accounts/a1/moves/m3»), συγκρίνονται δύο στιγμές τους, και οι αλλαγές
// μπορούν να περάσουν σε άλλο αντίγραφο.
import 'dart:convert';

import 'db.dart';

/// Ρυθμίσεις του κάθε μέλους ή της συσκευής του: δεν φεύγουν ποτέ από το δικό του αρχείο.
const personalSettings = {
  'pin', 'theme', 'fontScale', 'hiddenPages', 'pageOrder', 'notify', 'notifyTimes', 'autoFit', 'callMe', 'monthClose', 'closedMonth',
  'accByCat', // «ποιος λογαριασμός ανά κατηγορία»: το θυμάται η εφαρμογή για τον καθένα
  'basicCats', // αν το αρχείο ξεκίνησε μόνο με τις βασικές κατηγορίες
  'bankAccs', 'bankRules', // τι θυμάται από τα PDF της τράπεζας του καθενός
  'excelCats', // σε ποια κατηγορία πάει κάθε γραμμή του Excel του καθενός
};

/// Ρυθμίσεις που είναι κοινές για όλη την οικογένεια. Ό,τι δεν είναι εδώ, δεν μοιράζεται.
const sharedSettings = {'persons', 'memberPersons', 'personWas', 'methods', 'rentCategoryId', 'taxCategoryId', 'usdPerEur', 'rates', 'migrations'};

/// Λίστες με εγγραφές, και ποιες λίστες μέσα τους ταξιδεύουν χωριστά (με το πεδίο που τις ξεχωρίζει)
const _lists = <String, Map<String, String>>{
  'categories': {}, 'transactions': {}, 'recurring': {}, 'notes': {}, 'policies': {},
  'tenants': {'rents': 'from'},
  'accounts': {'moves': 'id', 'history': 'date'},
  'taxes': {'installments': 'due'},
  'people': {'entries': 'id'},
  'cars': {'km': 'date', 'services': 'id'},
  'powers': {'bills': 'id'},
};
const _fieldLists = {'waterings': 'id', 'payments': 'id'};

/// Μια στιγμή των δεδομένων: κλειδί εγγραφής → περιεχόμενο
typedef Records = Map<String, String>;

enum ChangeKind { add, edit, remove }

class Change {
  const Change(this.key, this.before, this.after);
  final String key;
  /// Το περιεχόμενο πριν και μετά (null: δεν υπήρχε, ή σβήστηκε)
  final String? before, after;

  ChangeKind get kind => before == null ? ChangeKind.add : after == null ? ChangeKind.remove : ChangeKind.edit;

  /// Η ενότητα, π.χ. «transactions»
  String get section => key.split('/').first;

  /// Ποια πεδία άλλαξαν
  Set<String> get fields {
    Map read(String? s) { final v = s == null ? null : jsonDecode(s); return v is Map ? v : {'': v}; }
    final a = read(before), b = read(after);
    return {for (final k in {...a.keys, ...b.keys}) if (jsonEncode(a[k]) != jsonEncode(b[k])) '$k'};
  }

  @override
  String toString() => '${kind.name} $key';
}

/// Ίδιο περιεχόμενο = ίδιο κείμενο, όποια σειρά κι αν έχουν τα πεδία (και 50 = 50.0)
String canon(dynamic v) => jsonEncode(_sorted(v));
dynamic _sorted(dynamic v) {
  if (v is Map) return {for (final k in v.keys.map((k) => '$k').toList()..sort()) k: _sorted(v[k])};
  if (v is List) return [for (final x in v) _sorted(x)];
  if (v is double && v.isFinite && v == v.truncateToDouble() && v.abs() < 1e15) return v.toInt();
  return v;
}

/// Τα κλειδιά μιας λίστας. Αν δύο έχουν το ίδιο (π.χ. δύο δόσεις την ίδια μέρα), το δεύτερο γίνεται «…~2».
Iterable<(String, J)> _keyed(dynamic list, String field) sync* {
  final seen = <String, int>{};
  for (final x in listOf(list)) {
    final k = Uri.encodeComponent(strOf(x[field]));
    final n = seen[k] = (seen[k] ?? 0) + 1;
    yield (n == 1 ? k : '$k~$n', x);
  }
}

/// Χωρίζει τα δεδομένα σε εγγραφές (χωρίς τις προσωπικές ρυθμίσεις)
Records recordsOf(J data) {
  final out = <String, String>{};
  void put(String key, J x, Map<String, String> children) {
    out[key] = canon({for (final e in x.entries) if (!children.containsKey(e.key)) e.key: e.value});
    for (final c in children.entries) {
      for (final (k, y) in _keyed(x[c.key], c.value)) { out['$key/${c.key}/$k'] = canon(y); }
    }
  }

  for (final l in _lists.entries) {
    for (final (k, x) in _keyed(data[l.key], 'id')) { put('${l.key}/$k', x, l.value); }
  }
  if (data['field'] is Map) put('field/-', (data['field'] as Map).cast<String, dynamic>(), _fieldLists);
  for (final e in ((data['history'] as Map?) ?? const {}).entries) { out['history/${e.key}'] = canon(e.value); }
  for (final e in ((data['settings'] as Map?) ?? const {}).entries) {
    if (sharedSettings.contains(e.key) && e.value != null) out['settings/${e.key}'] = canon(e.value);
  }
  return out;
}

/// Καινούργιο αρχείο που δεν έχει πειράξει κανείς. Οι κατηγορίες παίρνουν κάθε φορά άλλα id, γι' αυτό συγκρίνονται χωρίς αυτά.
bool isUntouched(J data) {
  String shape(J d) {
    final s = (d['settings'] as Map?) ?? const {};
    return canon({
      ...{for (final e in recordsOf(d).entries) if (!e.key.startsWith('categories/') && !e.key.startsWith('settings/')) e.key: e.value},
      'categories': [for (final c in listOf(d['categories'])) {...c}..remove('id')],
      'settings': [s['persons'], s['methods']],
    });
  }
  return shape(data) == shape(normalize(defaultData()));
}

/// Τι άλλαξε από τη μία στιγμή στην άλλη
List<Change> changesBetween(Records a, Records b) => [
      for (final e in b.entries) if (a[e.key] != e.value) Change(e.key, a[e.key], e.value),
      for (final e in a.entries) if (!b.containsKey(e.key)) Change(e.key, e.value, null),
    ];

/// Περνάει αλλαγές στα δεδομένα. Οι προσωπικές ρυθμίσεις μένουν όπως είναι.
/// Οι εγγραφές που υπάρχουν ήδη μένουν τα ίδια αντικείμενα: ό,τι κρατάει μια οθόνη ή μια «Αναίρεση» ισχύει ακόμα.
/// Όσες ανήκουν μέσα σε εγγραφή που δεν υπάρχει (π.χ. κίνηση λογαριασμού που δεν βλέπω) δεν μπαίνουν.
void applyChanges(J data, Iterable<Change> changes) {
  final recs = recordsOf(data);
  final added = <String>{};
  for (final c in changes) {
    if (c.section == 'settings' && !sharedSettings.contains(c.key.split('/').last)) continue;
    final v = c.after;
    if (v == null) { recs.remove(c.key); continue; }
    if (!recs.containsKey(c.key)) added.add(c.key.substring(0, c.key.lastIndexOf('/')));
    recs[c.key] = v;
  }

  // κλειδί λίστας → οι εγγραφές της, με τη σειρά τους
  final groups = <String, List<(String, dynamic)>>{};
  for (final e in recs.entries) {
    groups.putIfAbsent(e.key.substring(0, e.key.lastIndexOf('/')), () => []).add((e.key, jsonDecode(e.value)));
  }
  J build(String key, dynamic body, Map<String, String> children, J? old) {
    final x = (body as Map).cast<String, dynamic>();
    for (final c in children.entries) {
      final g = groups['$key/${c.key}'] ?? [];
      // όσες ξεχωρίζουν με ημερομηνία μπαίνουν στη θέση τους, όχι στο τέλος
      if (c.value != 'id' && added.contains('$key/${c.key}')) g.sort((a, b) => a.$1.compareTo(b.$1));
      x[c.key] = [for (final (_, v) in g) (v as Map).cast<String, dynamic>()];
    }
    if (old == null) return x;
    if (canon(old) == canon(x)) return old;
    return old..clear()..addAll(x);
  }

  for (final l in _lists.entries) {
    final now = {for (final (k, x) in _keyed(data[l.key], 'id')) '${l.key}/$k': x};
    data[l.key] = <J>[for (final (k, v) in groups[l.key] ?? const <(String, dynamic)>[]) build(k, v, l.value, now[k])];
  }
  // το χωράφι είναι ένα για όλους: όσα πέρασα σε αυτό φαίνονται κι όταν δεν βλέπω τα υπόλοιπα στοιχεία του
  final f = groups['field'] ?? [if (_fieldLists.keys.any((k) => groups.containsKey('field/-/$k'))) ('field/-', <String, dynamic>{})];
  if (f.isNotEmpty) data['field'] = build('field/-', f.first.$2, _fieldLists, (data['field'] as Map?)?.cast<String, dynamic>());
  data['history'] = <String, dynamic>{for (final (k, v) in groups['history'] ?? const <(String, dynamic)>[]) k.split('/').last: v};
  final s = (data['settings'] ??= <String, dynamic>{}) as Map;
  s.removeWhere((k, _) => sharedSettings.contains(k));
  for (final (k, v) in groups['settings'] ?? const <(String, dynamic)>[]) { s[k.split('/').last] = v; }
}
