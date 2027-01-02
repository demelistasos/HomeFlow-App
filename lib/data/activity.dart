// NIKOnomy · Δραστηριότητα: το ιστορικό της οικογένειας σε απλά λόγια
import '../core/format.dart';
import 'currency.dart' as cur;
import 'db.dart';

/// Μια γραμμή του ιστορικού, όπως τη γράφει η βάση (πίνακας history)
class Activity {
  const Activity({required this.id, required this.key, required this.kind, required this.userId, required this.user, required this.at, this.before, this.after, this.auto = false});
  Activity.of(J r)
      : this(id: (r['id'] as num).toInt(), key: strOf(r['key']), kind: strOf(r['kind']), userId: r['user_id'] as String?, user: strOf(r['user_name']),
            at: DateTime.parse(strOf(r['at'])).toLocal(), before: _map(r['before']), after: _map(r['after']), auto: r['origin'] == 'auto');
  final int id;
  final String key, kind, user;
  final String? userId;
  final DateTime at;
  final J? before, after;
  /// Πάγιο που βγήκε μόνο του
  final bool auto;

  String get section => key.split('/').first;
  /// Το περιεχόμενο που δείχνουμε: όπως έγινε, ή όπως ήταν πριν σβηστεί
  J get data => after ?? before ?? const {};
}

J? _map(dynamic v) => v == null ? null : v is Map ? v.cast<String, dynamic>() : {'value': v};

/// Για ποιες ενότητες ειδοποιείται ο admin: κλειδί, εικονίδιο, όνομα
const newsSections = [
  ('transactions', '🧾', 'Έσοδα και έξοδα'), ('recurring', '🔁', 'Πάγια'), ('accounts', '💰', 'Λογαριασμοί'), ('tenants', '🔑', 'Ενοίκια'),
  ('taxes', '🏛️', 'Εφορία'), ('people', '🤝', 'Οφειλές'), ('cars', '🚗', 'Αυτοκίνητα'), ('field', '🌱', 'Χωράφι'), ('other', '📌', 'Όλα τα υπόλοιπα'),
];
String newsSection(String section) => newsSections.any((s) => s.$1 == section) ? section : 'other';

/// «accounts/moves» → εικονίδιο, τι είναι (αιτιατική: «πρόσθεσε …»)
const _nouns = {
  'recurring': ('🔁', 'πάγιο'), 'categories': ('📂', 'κατηγορία'), 'notes': ('🔔', 'υπενθύμιση'), 'policies': ('🛡️', 'ασφάλεια ή τέλη'),
  'tenants': ('🔑', 'ενοικιαστή'), 'tenants/rents': ('🔑', 'ποσό ενοικίου'),
  'accounts': ('💰', 'λογαριασμό'), 'accounts/moves': ('💰', 'κίνηση λογαριασμού'), 'accounts/history': ('💰', 'υπόλοιπο λογαριασμού'),
  'taxes': ('🏛️', 'φόρο'), 'taxes/installments': ('🏛️', 'δόση'), 'people': ('🤝', 'πρόσωπο στις Οφειλές'), 'people/entries': ('🤝', 'ποσό στις Οφειλές'),
  'cars': ('🚗', 'αυτοκίνητο'), 'cars/km': ('🚗', 'χιλιόμετρα'), 'cars/services': ('🔧', 'σέρβις'),
  'powers': ('💡', 'μοίρασμα ρεύματος'), 'powers/bills': ('💡', 'λογαριασμό ρεύματος'),
  'field': ('🌱', 'στοιχεία χωραφιού'), 'field/waterings': ('🌱', 'πότισμα'), 'field/payments': ('🌱', 'πληρωμή για το χωράφι'),
  'history': ('📈', 'στοιχεία παλιάς χρονιάς'), 'settings': ('⚙️', 'κοινή ρύθμιση'),
};
const _settings = {'persons': 'Πρόσωπα', 'memberPersons': 'Ονόματα μελών στις κινήσεις', 'methods': 'Τρόποι πληρωμής', 'usdPerEur': 'Ισοτιμία δολαρίου', 'rates': 'Ισοτιμίες νομισμάτων', 'rentCategoryId': 'Κατηγορία ενοικίων', 'taxCategoryId': 'Κατηγορία εφορίας'};

/// Πεδία που αξίζει να πούμε ότι άλλαξαν. Όσα δεν είναι εδώ (σειρά, εσωτερικά) δεν φαίνονται.
const _fields = {
  'name': 'όνομα', 'note': 'σημείωση', 'text': 'κείμενο', 'categoryId': 'κατηγορία', 'person': 'πρόσωπο', 'method': 'τρόπος πληρωμής', 'accountId': 'λογαριασμός', 'type': 'είδος',
  'tenantId': 'ενοικιαστής', 'attachments': 'συνημμένα', 'refunds': 'επιστροφές', 'icon': 'εικονίδιο', 'budget': 'όριο', 'archived': 'αρχειοθέτηση', 'day': 'μέρα', 'every': 'κάθε πότε',
  'from': 'έναρξη', 'until': 'λήξη', 'total': 'δόσεις', 'active': 'ενεργό', 'done': 'έγινε', 'paid': 'πληρωμή', 'property': 'ακίνητο', 'start': 'έναρξη', 'end': 'λήξη', 'leaseEnd': 'λήξη συμβολαίου',
  'share': 'μερίδιο', 'dueDay': 'μέρα πληρωμής', 'bank': 'τράπεζα', 'owner': 'κάτοχος', 'currency': 'νόμισμα', 'kind': 'είδος', 'balance': 'υπόλοιπο', 'dir': 'ποιος χρωστάει', 'km': 'χιλιόμετρα',
  'nextKm': 'επόμενο σέρβις', 'work': 'εργασίες', 'cost': 'κόστος', 'plate': 'πινακίδα', 'brand': 'μάρκα', 'model': 'μοντέλο', 'year': 'έτος', 'kteo': 'ΚΤΕΟ', 'sold': 'πώληση', 'hours': 'ώρες',
  'what': 'τι αφορά', 'company': 'εταιρεία', 'number': 'αριθμός', 'next': 'επόμενη πληρωμή', 'metered': 'πληρωμή', 'rest': 'πληρωμή', 'value': 'τιμή',
};

class ActivityText {
  const ActivityText(this.icon, this.what, this.detail);
  /// [what]: «πρόσθεσε έξοδο», [detail]: «45,00 € · Σούπερ μάρκετ»
  final String icon, what, detail;
}

String _day(dynamic d) => RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(strOf(d)) ? shortDate(strOf(d).substring(0, 10)) : strOf(d);

/// null: δεν λέει κάτι σε άνθρωπο (π.χ. άλλαξε η σειρά, ή ξαναβγήκαν οι κινήσεις ενός πάγιου που άλλαξε)
ActivityText? describe(Activity a, Db db) {
  final parts = a.key.split('/'), d = a.data, b = a.before, n = a.after;
  final place = parts.length > 2 ? '${parts[0]}/${parts[2]}' : parts[0];
  final tx = place == 'transactions';
  if (tx && !a.auto && parts[1].startsWith('g_') && n != null && n['planned'] == true && (b == null || b['planned'] == true)) return null;

  String money(num n) => cur.money(n, strOf(d['currency']));
  final changed = <String>[
    if (b != null && n != null)
      for (final k in {...b.keys, ...n.keys}) if ('${b[k]}' != '${n[k]}' && (_fields.containsKey(k) || k == 'amount' || k == 'rentAmount' || k == 'date' || k == 'due' || k == 'planned')) k,
  ];
  if (a.kind == 'edit' && changed.isEmpty) return null;
  // διορθώθηκε το όνομα ενός μέλους: άλλαξε σε όλες του τις κινήσεις, δεν το λέμε για την καθεμία
  if (changed.length == 1 && changed.single == 'person' && (db.settings['personWas'] as Map?)?[b!['person']] == n!['person']) return null;

  final (icon, noun) = tx
      ? (strOf(db.catById(strOf(d['categoryId']))?['icon']).isEmpty ? '🧾' : db.catIcon(strOf(d['categoryId'])), d['type'] == 'income' ? 'έσοδο' : 'έξοδο')
      : _nouns[place] ?? ('📌', 'εγγραφή');
  final paid = changed.contains('planned') && n!['planned'] != true;
  final stopped = place == 'recurring' && changed.contains('active');
  final what = a.auto ? 'μπήκε αυτόματα $noun'
      : paid ? 'σημείωσε «Έγινε» σε $noun'
      : stopped ? (n!['active'] == true ? 'ξεκίνησε ξανά πάγιο' : 'διέκοψε πάγιο')
      : '${switch (a.kind) { 'add' => 'πρόσθεσε', 'remove' => 'διέγραψε', _ => 'άλλαξε' }} $noun';

  // ποιο είναι: το ποσό, το όνομά του, και πού ανήκει
  String nameOf(Iterable<J> l, String id) => strOf(l.where((x) => x['id'] == id).firstOrNull?['name']);
  final parent = parts.length < 3 ? '' : switch (parts[0]) {
    'accounts' => nameOf(db.accounts, parts[1]), 'tenants' => nameOf(db.tenants, parts[1]), 'taxes' => nameOf(db.taxes, parts[1]),
    'people' => nameOf(db.people, parts[1]), 'cars' => nameOf(db.cars, parts[1]), 'powers' => nameOf(db.powers, parts[1]), _ => '',
  };
  final about = <String>[
    if (d['amount'] is num) money(d['amount'] as num)
    else if (d['balance'] is num) money(d['balance'] as num)
    else if (d['cost'] is num) eur(d['cost'] as num),
    if (d['km'] is num && place == 'cars/km') '${int0(d['km'] as num)} χλμ',
    if (d['hours'] is num) '${hrs(d['hours'] as num)} ώρες',
    if (tx || place == 'recurring') db.catName(strOf(d['categoryId'])),
    if (place == 'settings') _settings[parts[1]] ?? '',
    if (place == 'history') parts[1],
    parent, strOf(d['name']), strOf(d['note']), strOf(d['text']), strOf(d['work']),
    if (tx || place == 'taxes/installments' || place.startsWith('field/')) _day(d['date'] ?? d['due']),
  ].where((x) => x.isNotEmpty).toList();

  // τι άλλαξε: για ποσό και μέρα το πριν και το μετά, για τα άλλα μόνο ποιο
  final rest = <String>{for (final k in changed) if (_fields.containsKey(k) && !(stopped && k == 'active')) _fields[k]!};
  final diff = <String>[
    if (changed.contains('amount') && b!['amount'] is num && n!['amount'] is num) 'από ${money(b['amount'] as num)} σε ${money(n['amount'] as num)}',
    for (final k in ['date', 'due']) if (changed.contains(k)) 'από ${_day(b![k])} σε ${_day(n![k])}',
    if (rest.isNotEmpty && !paid) 'άλλαξε: ${rest.join(', ')}',
  ];
  return ActivityText(icon, what, [...about, ...diff].join(' · '));
}
