// NIKOnomy · Μία λίστα προσώπων: τα μέλη με λογαριασμό και όσοι δεν έχουν (παιδιά, παππούδες)
//
// Στις κινήσεις το πρόσωπο είναι απλώς όνομα. Ένα μέλος παίρνει το όνομα που υπάρχει ήδη στις κινήσεις,
// για να μη βγει ο ίδιος άνθρωπος δύο φορές: ό,τι όρισε ο admin, αλλιώς το ίδιο όνομα, αλλιώς το ίδιο μικρό όνομα.
import 'tx.dart';

String _first(String s) => normS(s).split(' ').first;

/// Μέλος → το όνομά του στις κινήσεις. [members]: μέλος → όνομα λογαριασμού, [chosen]: όσα όρισε ο admin.
Map<String, String> memberNames(Map<String, String> members, List<String> persons, Map<String, String> chosen) {
  final out = <String, String>{};
  for (final m in members.entries) {
    final pick = (chosen[m.key] ?? '').trim();
    final same = pick.isNotEmpty ? pick : persons.where((p) => normS(p) == normS(m.value)).firstOrNull;
    if (same != null) out[m.key] = same;
  }
  final free = [for (final p in persons) if (!out.containsValue(p)) p], left = [for (final k in members.keys) if (!out.containsKey(k)) k];
  for (final k in left) {
    final f = _first(members[k]!), hits = free.where((p) => _first(p) == f).toList();
    // μόνο όταν δεν γίνεται να είναι άλλος
    out[k] = hits.length == 1 && left.where((x) => _first(members[x]!) == f).length == 1 ? hits.first : members[k]!.trim();
  }
  return {for (final k in members.keys) k: out[k]!};
}

/// Αλλάζει το όνομα σε όσα το γράφουν στο «Ποιος»: κινήσεις, πάγια, φόρους, λεφτά που μπήκαν σε λογαριασμό
void renamePerson(dynamic x, String was, String now) {
  if (x is List) { for (final e in x) { renamePerson(e, was, now); } }
  if (x is! Map) return;
  if (x['person'] == was) x['person'] = now;
  for (final v in x.values) { renamePerson(v, was, now); }
}

/// Οι επιλογές στις φόρμες: πρώτα τα μέλη, μετά όσοι δεν έχουν λογαριασμό
List<String> allPersons(Map<String, String> names, List<String> persons) => {...names.values, ...persons}.toList();
