// HomeFlow · Ποιες ειδοποιήσεις θα βγάλει το κινητό τις επόμενες μέρες
// Από το ημερολόγιο πληρωμών: προγραμματισμένα, δόσεις εφορίας, ενοίκια, ασφάλειες, ΚΤΕΟ, υπενθυμίσεις.
// Ένα κείμενο για κάθε μέρα (τι πληρώνεται σήμερα και τι σε 2 μέρες), στις ώρες που διάλεξε ο χρήστης.
import '../core/format.dart';
import 'db.dart';
import 'reminders.dart';

class PlannedNotice {
  PlannedNotice(this.day, this.title, this.body);
  final String day, title, body;
}

const maxNoticeTimes = 6;
final _hm = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

extension NotifyPlan on Db {
  /// Οι ώρες των ειδοποιήσεων («09:00»), με τη σειρά. Αν δεν έχει διαλέξει, στις 9 το πρωί.
  List<String> get noticeTimes {
    final v = settings['notifyTimes'];
    final l = v is List ? ({for (final x in v) if (_hm.hasMatch('$x')) '$x'}.toList()..sort()) : <String>[];
    return l.isEmpty ? ['09:00'] : l.take(maxNoticeTimes).toList();
  }
  set noticeTimes(List<String> l) => settings['notifyTimes'] = l.toSet().toList()..sort();

  List<PlannedNotice> notificationPlan({int days = 45, int ahead = 2}) {
    final cache = <String, Map<int, List<CalEvent>>>{};
    List<CalEvent> eventsOn(String day) {
      final y = int.parse(day.substring(0, 4)), m = int.parse(day.substring(5, 7)), d = int.parse(day.substring(8, 10));
      final ev = cache.putIfAbsent('$y-$m', () => calEvents(y, m));
      return (ev[d] ?? const <CalEvent>[]).where((e) => e.cls != 'ok').toList();
    }

    String line(CalEvent e) => '${e.icon} ${e.text}${e.amt != 0 ? ' · ${eur(e.amt)}' : ''}';
    final out = <PlannedNotice>[];
    final start = todayStr();
    for (var i = 0; i < days; i++) {
      final day = shiftDay(start, i);
      final now0 = eventsOn(day), soon = eventsOn(shiftDay(day, ahead));
      if (now0.isEmpty && soon.isEmpty) continue;
      final title = now0.isNotEmpty
          ? (now0.length == 1 ? 'Σήμερα: ${now0.first.text}' : 'Σήμερα: ${now0.length} πληρωμές')
          : (soon.length == 1 ? 'Σε $ahead μέρες: ${soon.first.text}' : 'Σε $ahead μέρες: ${soon.length} πληρωμές');
      final body = [
        ...now0.map(line),
        if (now0.isNotEmpty && soon.isNotEmpty) 'Σε $ahead μέρες:',
        ...soon.map(line),
      ].join('\n');
      out.add(PlannedNotice(day, title, body));
    }
    return out;
  }
}
