// NIKOnomy · Μηνιαία κίνηση λογαριασμού από τράπεζα: από τις γραμμές του PDF σε κινήσεις.
//
// Κάθε τράπεζα έχει τη δική της μορφή. Για νέα τράπεζα: άλλη μία συνάρτηση στο [_formats].
// Ό,τι διαβάστηκε ελέγχεται με το υπόλοιπο που γράφει η ίδια η τράπεζα μετά από κάθε κίνηση.
// Αν κάτι δεν συμφωνεί, δεν περνάει τίποτα: καλύτερα ένα μήνυμα παρά λάθος ποσά.
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/format.dart';

/// Τι είδους κίνηση είναι για την τράπεζα
enum BankKind { card, atm, person, order, other }

class BankRow {
  BankRow({required this.booked, required this.value, required this.code, required this.text, required this.amount, required this.income, required this.balance, required this.kind});
  /// Ημερομηνία εγγραφής και αξίας (μορφή «2026-11-01»)
  final String booked, value;
  final String code, text;
  final double amount, balance;
  final bool income;
  final BankKind kind;

  /// Πότε έγινε στ' αλήθεια: η τράπεζα γράφει τις αγορές με κάρτα 1-2 μέρες αργότερα
  String get day => booked.compareTo(value) < 0 ? booked : value;
  String get type => income ? 'income' : 'expense';
}

class BankStatement {
  BankStatement({required this.bank, required this.iban, required this.label, required this.date, required this.opening, required this.closing, required this.rows, required this.holders});
  final String bank, iban, label;
  /// Ημερομηνία έκδοσης: τότε ισχύει το [closing]
  final String date;
  final double opening, closing;
  final List<BankRow> rows;
  /// Οι δικαιούχοι, όπως τους γράφει η τράπεζα
  final List<String> holders;

  String get last4 => iban.substring(iban.length - 4);
  /// Σταθερό «αποτύπωμα» του λογαριασμού (όχι το ίδιο το IBAN)
  String get key => _hash(iban);
  /// Αποτύπωμα μιας κίνησης: αν ξαναπεράσει το ίδιο PDF, την αναγνωρίζουμε
  String ref(BankRow r) => _hash('$iban|${r.booked}|${r.value}|${r.code}|${r.text}|${r.type}|${r.amount.toStringAsFixed(2)}|${r.balance.toStringAsFixed(2)}');
  double sum({required bool income}) => round2(rows.where((r) => r.income == income).fold<double>(0, (a, r) => a + r.amount));

  static String _hash(String s) => sha256.convert(utf8.encode(s)).toString().substring(0, 20);
}

/// Μήνυμα για τον χρήστη όταν το PDF δεν διαβάζεται
class BankPdfError implements Exception {
  BankPdfError(this.message);
  final String message;
  @override
  String toString() => message;
}

const _banks = {'011': 'Εθνική', '014': 'Alpha Bank', '017': 'Πειραιώς', '026': 'Eurobank'};
final _formats = <String, BankStatement Function(List<String> lines, String iban)>{'011': _nbg};

BankStatement parseStatement(List<String> raw) {
  final lines = [for (final l in raw) l.replaceAll(RegExp(r'\s+'), ' ').trim()]..removeWhere((l) => l.isEmpty);
  if (lines.isEmpty) throw BankPdfError('Αυτό το PDF είναι εικόνα (σκαναρισμένο) και δεν διαβάζεται. Κατεβάστε την κίνηση λογαριασμού από το e-banking.');
  final m = RegExp(r'GR ?\d{2}(?: ?\d){23}').firstMatch(lines.join('\n'));
  if (m == null) throw BankPdfError('Δεν βρέθηκε IBAN σε αυτό το PDF. Διαλέξτε την κίνηση λογαριασμού που δίνει η τράπεζα.');
  final iban = m[0]!.replaceAll(' ', '');
  final code = iban.substring(4, 7);
  final f = _formats[code];
  if (f == null) throw BankPdfError('Τα PDF ${_banks[code] == null ? 'αυτής της τράπεζας' : 'της τράπεζας ${_banks[code]}'} δεν διαβάζονται ακόμα. Προς το παρόν διαβάζονται της Εθνικής.');
  final s = f(lines, iban);
  _check(s);
  return s;
}

/// Κάθε υπόλοιπο πρέπει να βγαίνει από το προηγούμενο, και το τελευταίο να είναι το «νέο υπόλοιπο»
void _check(BankStatement s) {
  var bal = s.opening;
  for (final r in s.rows) {
    bal = round2(bal + (r.income ? r.amount : -r.amount));
    if ((bal - r.balance).abs() > .005) throw _mismatch(r);
  }
  if ((bal - s.closing).abs() > .005) throw _mismatch(null);
}

BankPdfError _mismatch(BankRow? r) => BankPdfError(
    'Τα ποσά που διαβάστηκαν δεν συμφωνούν με το υπόλοιπο της τράπεζας${r == null ? '' : ' (${shortDate(r.booked)}, ${eur(r.amount)})'}. Για ασφάλεια δεν πέρασε τίποτα.');

double _amt(String s) => double.parse(s.replaceAll('.', '').replaceAll(',', '.'));
String _iso(String d) => '${d.substring(6)}-${d.substring(3, 5)}-${d.substring(0, 2)}';

// ======================= Εθνική: «Κίνηση λογαριασμού» =======================
// ΗΜΕΡ. ΑΞΙΑ (κωδικός) ΑΙΤΙΟΛΟΓΙΑ ΠΟΣΟ Χ/Π ΥΠΟΛΟΙΠΟ
final _nbgRow = RegExp(r'^(\d{2}/\d{2}/\d{4}) (\d{2}/\d{2}/\d{4}) (\d{3}) (.*?) ?((?:\d{1,3}\.)*\d{1,3},\d{2}) ?([ΧXΠ]) (-?(?:\d{1,3}\.)*\d{1,3},\d{2})$');
const _nbgKinds = {'040': BankKind.card, '020': BankKind.atm, '013': BankKind.person, '064': BankKind.person, '022': BankKind.order};

BankStatement _nbg(List<String> lines, String iban) {
  double? opening, closing;
  String? date;
  var label = '';
  final rows = <BankRow>[], holders = <String>{};
  var inHolders = false;
  for (final l in lines) {
    final r = _nbgRow.firstMatch(l);
    if (r != null) {
      final value = _iso(r[2]!), code = r[3]!;
      rows.add(BankRow(booked: _iso(r[1]!), value: value, code: code, text: r[4]!, amount: _amt(r[5]!), income: r[6] == 'Π', balance: _amt(r[7]!), kind: _nbgKinds[code] ?? BankKind.other));
      continue;
    }
    final bal = RegExp(r'^(ΠΡΟΗΓΟΥΜΕΝΟ ΥΠΟΛΟΙΠΟ|ΝΕΟ ΥΠΟΛΟΙΠΟ) (-?[\d.]+,\d{2})$').firstMatch(l);
    if (bal != null) {
      if (bal[1]!.startsWith('ΝΕΟ')) { closing = _amt(bal[2]!); } else { opening = _amt(bal[2]!); }
      continue;
    }
    final d = RegExp(r'Ημερομηνία Έκδοσης: ?(\d{2}/\d{2}/\d{4})').firstMatch(l);
    if (d != null) date = _iso(d[1]!);
    final t = RegExp(r'Κίνηση λογαριασμού ([Α-Ω]+ \d{4})').firstMatch(l);
    if (t != null) label = _monthLabel(t[1]!);
    if (l.startsWith('ΛΟΓΑΡΙΑΣΜΟΣ') && l.contains('(') && !l.contains('ΕΥΡΩ')) throw BankPdfError('Προς το παρόν διαβάζονται μόνο λογαριασμοί σε ευρώ.');
    // τα ονόματα είναι οι γραμμές με σκέτα γράμματα κάτω από το «Συνδικαιούχοι:»
    if (inHolders && RegExp(r'^[Α-ΩA-ZΪΫ]+( [Α-ΩA-ZΪΫ]+){1,3}$').hasMatch(l)) { holders.add(l); } else { inHolders = l.startsWith('Συνδικαιούχοι') || l.startsWith('Δικαιούχος'); }
  }
  if (rows.isEmpty && (opening == null || opening != closing)) throw BankPdfError('Δεν βρέθηκαν κινήσεις σε αυτό το PDF. Διαλέξτε τη μηνιαία «Κίνηση λογαριασμού» της Εθνικής.');
  if (opening == null || closing == null || date == null) throw BankPdfError('Το PDF δεν είναι ολόκληρο: λείπει το αρχικό ή το τελικό υπόλοιπο. Κατεβάστε το ξανά από το e-banking.');
  return BankStatement(bank: 'Εθνική', iban: iban, label: label.isEmpty ? shortDate(date) : label, date: date, opening: opening, closing: closing, rows: rows, holders: holders.toList());
}

/// «ΝΟΕΜΒΡΙΟΣ 2026» → «Νοέμβριος 2026»
String _monthLabel(String s) {
  final p = s.split(' ');
  const caps = ['ΙΑΝ', 'ΦΕΒ', 'ΜΑΡ', 'ΑΠΡ', 'ΜΑΙ', 'ΙΟΥΝ', 'ΙΟΥΛ', 'ΑΥΓ', 'ΣΕΠ', 'ΟΚΤ', 'ΝΟΕ', 'ΔΕΚ'];
  final i = caps.indexWhere(p[0].replaceAll('Ϊ', 'Ι').startsWith);
  return i < 0 ? s : '${months[i]} ${p[1]}';
}
