// HomeFlow · Τα δεδομένα (αντίστοιχο των core.js και model.js)
//
// Τα δεδομένα μένουν όπως είναι στο αρχείο homeflow-data.json (Map/List της JSON).
// Έτσι το αρχείο ανοίγει και στο παλιό HomeFlow, και δεν χάνεται κανένα πεδίο,
// ακόμα κι αν αυτή η έκδοση δεν το γνωρίζει.
import '../core/format.dart';

typedef J = Map<String, dynamic>;

List<J> listOf(dynamic v) => v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : <J>[];
double numOf(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) ?? 0 : 0);
String strOf(dynamic v) => v == null ? '' : v.toString();
bool truthy(dynamic v) => !(v == null || v == false || v == 0 || v == '' || (v is double && v.isNaN));

/// Σύγκριση συμβολοσειρών όπως στη JavaScript (για ημερομηνίες «2026-10» κ.λπ.).
bool lt(String a, String b) => a.compareTo(b) < 0;
bool le(String a, String b) => a.compareTo(b) <= 0;

// ======================= μήνες (μορφή «2026-10») =======================
String ymOf(int y, int m) => '$y-${pad(m)}';
String curYM() => todayStr().substring(0, 7);
String addMonths(String s, int n) {
  var y = int.parse(s.substring(0, 4)), m = int.parse(s.substring(5, 7)) + n;
  while (m > 12) { m -= 12; y++; }
  while (m < 1) { m += 12; y--; }
  return ymOf(y, m);
}
int monthsBetween(String a, String b) =>
    (int.parse(b.substring(0, 4)) - int.parse(a.substring(0, 4))) * 12 + (int.parse(b.substring(5, 7)) - int.parse(a.substring(5, 7)));
String ymLabel(String s) => '${months[int.parse(s.substring(5, 7)) - 1]} ${s.substring(0, 4)}';
int lastDay(String s) => DateTime(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)) + 1, 0).day;

int daysUntil(String d) {
  final a = parseDay(d), b = parseDay(todayStr());
  return jsRound(a.difference(b).inMinutes / 1440);
}

class Db {
  Db(this.data);
  final J data;

  J get settings => data['settings'] as J;
  List<J> get categories => _list('categories');
  List<J> get transactions => _list('transactions');
  List<J> get recurring => _list('recurring');
  List<J> get tenants => _list('tenants');
  List<J> get accounts => _list('accounts');
  List<J> get taxes => _list('taxes');
  List<J> get people => _list('people');
  List<J> get cars => _list('cars');
  List<J> get policies => _list('policies');
  List<J> get powers => _list('powers');
  List<J> get notes => _list('notes');
  J get field => data['field'] as J;
  J get history => (data['history'] ??= <String, dynamic>{}) as J;

  List<J> _list(String k) {
    final v = data[k];
    if (v is List<J>) return v;
    final l = listOf(v);
    data[k] = l;
    return l;
  }

  // ---------- κατηγορίες ----------
  J? catById(String? id) { for (final c in categories) { if (c['id'] == id) return c; } return null; }
  String catName(String? id) => strOf((catById(id) ?? const {'name': '(άγνωστη)'})['name']);
  String catIcon(String? id) => strOf((catById(id) ?? const {'icon': '❔'})['icon']);
  List<J> activeCats(String type) => categories.where((c) => c['type'] == type && c['archived'] != true).toList()
    ..sort((a, b) => numOf(a['order']).compareTo(numOf(b['order'])));
}

// ======================= νέο αρχείο και διόρθωση παλιών αρχείων =======================
J defaultData() => {
      'app': 'HomeFlow', 'version': 1,
      'settings': {'persons': <dynamic>[], 'methods': ['Μετρητά', 'Τράπεζα', 'Κάρτα'], 'fontScale': 1.15, 'basicCats': true},
      'categories': [
        for (var i = 0; i < defaultCategories.length; i++)
          {'id': 'c${uid()}', 'name': defaultCategories[i].$1, 'icon': defaultCategories[i].$2, 'type': defaultCategories[i].$3,
            'color': palette[i % palette.length], 'budget': null, 'extra': false, 'archived': false, 'order': i},
      ],
      'transactions': <dynamic>[], 'recurring': <dynamic>[], 'tenants': <dynamic>[], 'accounts': <dynamic>[], 'taxes': <dynamic>[],
      'people': <dynamic>[], 'cars': <dynamic>[], 'policies': <dynamic>[], 'history': <String, dynamic>{},
    };

bool validData(dynamic d) => d is Map && d['categories'] is List && d['transactions'] is List;

J _assign(J defaults, Map src, [J? over]) => {...defaults, ...src.cast<String, dynamic>(), ...?over};

/// Ό,τι κάνει το normalize() του παλιού HomeFlow, με την ίδια σειρά.
J normalize(Map raw) {
  final d = raw.cast<String, dynamic>();
  d['settings'] = _assign({'persons': <dynamic>[], 'methods': ['Μετρητά', 'Τράπεζα', 'Κάρτα'], 'fontScale': 1.15}, (d['settings'] as Map?) ?? {});
  final cats = listOf(d['categories']);
  d['categories'] = [for (var i = 0; i < cats.length; i++) _assign({'color': palette[i % palette.length], 'budget': null, 'extra': false, 'archived': false, 'order': i}, cats[i])];
  d['transactions'] = [
    for (final t in listOf(d['transactions']))
      if (truthy(t['date']) && truthy(t['categoryId']))
        _assign({'note': '', 'person': '', 'method': '', 'planned': false, 'dayKnown': true, 'tenantId': '', 'recurringId': ''}, t, {'amount': _plusNum(t['amount'])}),
  ];
  d['recurring'] = [for (final r in listOf(d['recurring'])) _assign({'every': 1, 'day': 1, 'note': '', 'person': '', 'method': '', 'active': true, 'skip': <dynamic>[], 'until': '', 'total': null}, r)];
  d['tenants'] = [for (final t in listOf(d['tenants'])) _assign({'property': '', 'rents': <dynamic>[], 'opening': 0, 'end': '', 'dueDay': 1, 'note': '', 'active': true, 'share': 100}, t)];
  final accs = listOf(d['accounts']);
  d['accounts'] = [for (var i = 0; i < accs.length; i++) _assign({'bank': '', 'name': '', 'owner': '', 'currency': 'EUR', 'kind': 'current', 'archived': false, 'order': i, 'history': <dynamic>[], 'moves': <dynamic>[]}, accs[i])];
  final s = d['settings'] as J;
  final usd = _plusNum(s['usdPerEur']);
  s['usdPerEur'] = usd == 0 ? 1.16 : usd;
  d['taxes'] = [for (final t in listOf(d['taxes'])) _assign({'name': '', 'person': '', 'kind': 'other', 'installments': <dynamic>[]}, t)];
  d['people'] = [for (final p in listOf(d['people'])) _assign({'name': '', 'note': '', 'entries': <dynamic>[]}, p)];
  d['cars'] = [for (final c in listOf(d['cars'])) _assign({'name': '', 'brand': '', 'model': '', 'plate': '', 'year': '', 'color': '', 'type': '🚗', 'since': '', 'fuelCategoryId': '', 'sold': '', 'kteo': '', 'km': <dynamic>[], 'services': <dynamic>[]}, c)];
  d['field'] = _assign({'waterings': <dynamic>[], 'payments': <dynamic>[], 'categoryId': ''}, (d['field'] as Map?) ?? {});
  final field = d['field'] as J;
  final catList = d['categories'] as List<J>;
  // Τα νέα αρχεία ξεκινούν μόνο με τις βασικές κατηγορίες· το «Χωράφι» μπαίνει όταν χρειαστεί (fieldCatId).
  if (s['basicCats'] != true && (!truthy(field['categoryId']) || !catList.any((c) => c['id'] == field['categoryId']))) {
    J? c;
    for (final x in catList) { if (x['type'] == 'expense' && RegExp('χωράφ', caseSensitive: false).hasMatch(strOf(x['name']))) { c = x; break; } }
    if (c == null) {
      c = {'id': 'c_field', 'name': 'Χωράφι – πότισμα', 'icon': '🌳', 'type': 'expense', 'color': '#65a30d', 'budget': null, 'extra': false, 'archived': false, 'order': catList.length};
      catList.add(c);
    }
    field['categoryId'] = c['id'];
  }
  d['policies'] = [for (final p in listOf(d['policies'])) _assign({'kind': 'other', 'name': '', 'what': '', 'company': '', 'number': '', 'amount': 0, 'every': 12, 'next': '', 'categoryId': '', 'attachments': <dynamic>[], 'history': <dynamic>[]}, p)];
  // ΔΕΗ: πολλά «μοιράσματα»
  if (d['powers'] is! List) d['powers'] = d['power'] is Map ? [{'id': 'pw1', ...(d['power'] as Map).cast<String, dynamic>()}] : <J>[];
  d.remove('power');
  d['powers'] = listOf(d['powers']);
  for (final p in d['powers'] as List<J>) { p['bills'] ??= <dynamic>[]; if (!truthy(p['id'])) p['id'] = 'pw${uid()}'; }
  d['history'] ??= <String, dynamic>{};
  d['notes'] = d['notes'] is List ? listOf(d['notes']) : <J>[];
  _addBillRecurring(d);
  return d;
}

/// Το «+x || 0» της JavaScript
num _plusNum(dynamic v) {
  if (v is num) return v.isNaN ? 0 : v;
  if (v is String) { final t = v.trim(); if (t.isEmpty) return 0; return num.tryParse(t) ?? 0; }
  if (v is bool) return v ? 1 : 0;
  return 0;
}

// Μία φορά: πάγια λογαριασμών που επαναλαμβάνονται (από το Excel του 2026)
void _addBillRecurring(J d) {
  final s = d['settings'] as J;
  final mig = (s['migrations'] as List?) ?? <dynamic>[];
  s['migrations'] = mig;
  if (mig.contains('bills-2026')) return;
  mig.add('bills-2026');
  final cats = d['categories'] as List<J>, rec = d['recurring'] as List<J>;
  bool has(String id) => cats.any((c) => c['id'] == id);
  J mk(String id, String cat, num amount, String from, int every, String note, bool variable) => {
        'id': id, 'type': 'expense', 'categoryId': cat, 'amount': amount, 'day': 1, 'every': every, 'note': note, 'person': '', 'method': '',
        'active': true, 'skip': <dynamic>[], 'from': from, 'until': '', 'total': null, 'variable': variable};
  final add = [
    if (has('e25')) mk('r_dei', 'e25', 150, '2026-09', 1, 'λογαριασμός', true),
    if (has('e26')) mk('r_ote', 'e26', 34.88, '2026-09', 1, '', false),
    if (has('e27')) mk('r_eydap', 'e27', 75, '2026-11', 4, 'λογαριασμός', true),
    if (has('e29')) mk('r_koin', 'e29', 100, '2026-09', 1, '2 × 50 €', true),
  ].where((r) => !rec.any((x) => x['id'] == r['id'] || (x['categoryId'] == r['categoryId'] && truthy(x['active'])))).toList();
  rec.addAll(add);
}
