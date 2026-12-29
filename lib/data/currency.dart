// NIKOnomy · Νομίσματα των λογαριασμών: όνομα, σύμβολο, και ανάγνωση της ισοτιμίας
import 'dart:math' as math;

import '../core/format.dart';

class Currency {
  const Currency(this.code, this.name, this.symbol, this.about);
  final String code;
  /// Πληθυντικός με μικρό, για να στέκει και μέσα σε φράση: «Σε λίρες Αγγλίας»
  final String name;
  final String symbol;
  /// Πόσα περίπου κάνουν 1 €. ΔΕΝ μπαίνει ποτέ σε υπολογισμό: ξεχωρίζει μόνο το «17.000» από το «17» και πιάνει τα μεγάλα λάθη.
  final double about;

  String get title => name[0].toUpperCase() + name.substring(1);
}

const currencies = [
  Currency('EUR', 'ευρώ', '€', 1),
  Currency('USD', 'δολάρια ΗΠΑ', r'$', 1.16),
  Currency('GBP', 'λίρες Αγγλίας', '£', .87),
  Currency('CHF', 'φράγκα Ελβετίας', 'CHF', .93),
  Currency('ALL', 'λεκ Αλβανίας', 'ALL', 97),
  Currency('AUD', 'δολάρια Αυστραλίας', r'A$', 1.75),
  Currency('CAD', 'δολάρια Καναδά', r'C$', 1.62),
  Currency('TRY', 'λίρες Τουρκίας', '₺', 50),
  Currency('RON', 'λέι Ρουμανίας', 'RON', 5.1),
  Currency('RSD', 'δηνάρια Σερβίας', 'RSD', 117),
  Currency('MKD', 'δηνάρια Βόρειας Μακεδονίας', 'MKD', 61.5),
  Currency('BAM', 'μάρκα Βοσνίας', 'BAM', 1.96),
  Currency('SEK', 'κορόνες Σουηδίας', 'SEK', 11),
  Currency('NOK', 'κορόνες Νορβηγίας', 'NOK', 11.7),
  Currency('DKK', 'κορόνες Δανίας', 'DKK', 7.46),
  Currency('ISK', 'κορόνες Ισλανδίας', 'ISK', 145),
  Currency('CZK', 'κορόνες Τσεχίας', 'CZK', 24.3),
  Currency('PLN', 'ζλότι Πολωνίας', 'PLN', 4.25),
  Currency('HUF', 'φιορίνια Ουγγαρίας', 'HUF', 385),
  Currency('UAH', 'γρίβνες Ουκρανίας', '₴', 49),
  Currency('MDL', 'λέι Μολδαβίας', 'MDL', 19.6),
  Currency('GEL', 'λάρι Γεωργίας', 'GEL', 3.15),
  Currency('AMD', 'ντραμ Αρμενίας', 'AMD', 440),
  Currency('AZN', 'μανάτ Αζερμπαϊτζάν', 'AZN', 1.97),
  Currency('RUB', 'ρούβλια Ρωσίας', '₽', 92),
  Currency('BYN', 'ρούβλια Λευκορωσίας', 'BYN', 3.4),
  Currency('KZT', 'τένγκε Καζακστάν', 'KZT', 600),
  Currency('JPY', 'γεν Ιαπωνίας', '¥', 182),
  Currency('CNY', 'γουάν Κίνας', 'CNY', 8.2),
  Currency('HKD', 'δολάρια Χονγκ Κονγκ', r'HK$', 9.1),
  Currency('TWD', 'δολάρια Ταϊβάν', 'TWD', 36.5),
  Currency('KRW', 'γουόν Νότιας Κορέας', '₩', 1700),
  Currency('SGD', 'δολάρια Σιγκαπούρης', r'S$', 1.5),
  Currency('NZD', 'δολάρια Νέας Ζηλανδίας', r'NZ$', 2),
  Currency('INR', 'ρουπίες Ινδίας', '₹', 104),
  Currency('PKR', 'ρουπίες Πακιστάν', 'PKR', 326),
  Currency('LKR', 'ρουπίες Σρι Λάνκα', 'LKR', 357),
  Currency('BDT', 'τάκα Μπανγκλαντές', 'BDT', 142),
  Currency('PHP', 'πέσο Φιλιππίνων', '₱', 68.5),
  Currency('THB', 'μπατ Ταϊλάνδης', 'THB', 37.5),
  Currency('MYR', 'ρινγκίτ Μαλαισίας', 'MYR', 4.8),
  Currency('IDR', 'ρουπίες Ινδονησίας', 'IDR', 19400),
  Currency('VND', 'ντονγκ Βιετνάμ', '₫', 30500),
  Currency('ILS', 'σέκελ Ισραήλ', 'ILS', 3.8),
  Currency('AED', 'ντιράμ Εμιράτων', 'AED', 4.26),
  Currency('SAR', 'ριάλ Σαουδικής Αραβίας', 'SAR', 4.35),
  Currency('QAR', 'ριάλ Κατάρ', 'QAR', 4.23),
  Currency('KWD', 'δηνάρια Κουβέιτ', 'KWD', .357),
  Currency('BHD', 'δηνάρια Μπαχρέιν', 'BHD', .437),
  Currency('OMR', 'ριάλ Ομάν', 'OMR', .447),
  Currency('JOD', 'δηνάρια Ιορδανίας', 'JOD', .823),
  Currency('EGP', 'λίρες Αιγύπτου', 'EGP', 55),
  Currency('LBP', 'λίρες Λιβάνου', 'LBP', 104000),
  Currency('MAD', 'ντιράμ Μαρόκου', 'MAD', 10.7),
  Currency('TND', 'δηνάρια Τυνησίας', 'TND', 3.4),
  Currency('DZD', 'δηνάρια Αλγερίας', 'DZD', 151),
  Currency('ZAR', 'ραντ Νότιας Αφρικής', 'ZAR', 19.8),
  Currency('NGN', 'νάιρα Νιγηρίας', '₦', 1680),
  Currency('GHS', 'σέντι Γκάνας', 'GHS', 12.6),
  Currency('KES', 'σελίνια Κένυας', 'KES', 150),
  Currency('ETB', 'μπιρ Αιθιοπίας', 'ETB', 178),
  Currency('MXN', 'πέσο Μεξικού', 'MXN', 21),
  Currency('BRL', 'ρεάλ Βραζιλίας', r'R$', 6.2),
  Currency('ARS', 'πέσο Αργεντινής', 'ARS', 1650),
  Currency('CLP', 'πέσο Χιλής', 'CLP', 1080),
  Currency('COP', 'πέσο Κολομβίας', 'COP', 4400),
  Currency('PEN', 'σολ Περού', 'PEN', 3.9),
];

/// Κενό σημαίνει ευρώ. Ένα νόμισμα που δεν ξέρουμε (π.χ. από νεότερη έκδοση) φαίνεται με τον κωδικό του, ποτέ σαν ευρώ.
Currency currencyOf(String? code) {
  if (code == null || code.isEmpty) return currencies.first;
  for (final c in currencies) { if (c.code == code) return c; }
  return Currency(code, code, code, 1);
}

String curSym(String? c) => currencyOf(c).symbol;
String money(num? n, String? c) => '${numFmt(n ?? 0)}\u00A0${curSym(c)}';
String money0(num? n, String? c) => '${numFmt(n ?? 0, decimals: 0)}\u00A0${curSym(c)}';

/// Η ισοτιμία όπως τη γράφει κάποιος: «0,87», «0.87», «17.000», «1.650,5». null αν δεν στέκει.
/// Όταν διαβάζεται με δύο τρόπους, κρατάει αυτόν που είναι πιο κοντά στην πραγματικότητα.
double? parseRate(String raw, String code) {
  final s = raw.replaceAll(RegExp(r'\s'), '');
  if (!RegExp(r'^[0-9.,]+$').hasMatch(s)) return null;
  final about = currencyOf(code).about;
  double off(double v) => (math.log(v) - math.log(about)).abs();
  final reads = [s.replaceAll(',', '.'), s.replaceAll('.', '').replaceAll(',', '.'), s.replaceAll(',', '')]
      .map(double.tryParse).whereType<double>().where((v) => v > 0 && v.isFinite).toList()
    ..sort((a, b) => off(a).compareTo(off(b)));
  if (reads.isEmpty) return null;
  final limit = code == 'USD' ? 3 : 20;
  return off(reads.first) < math.log(limit) ? reads.first : null;
}

String rateStr(double r) => (r == r.roundToDouble() ? '${r.round()}' : '$r').replaceAll('.', ',');
