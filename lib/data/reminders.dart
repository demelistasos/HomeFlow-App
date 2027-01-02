// HomeFlow · «Να θυμηθώ» και ημερολόγιο πληρωμών (αντίστοιχο των reminders.js, calendar.js, backup.js)
import '../core/format.dart';
import '../core/emoji.dart';
import 'db.dart';
import 'model.dart';

/// Ένα κουμπί δίπλα σε υπενθύμιση ή γεγονός: τι κάνει και με ποια στοιχεία.
class Act {
  const Act(this.label, this.action, [this.args = const {}, this.primary = false]);
  final String label, action;
  final Map<String, Object?> args;
  final bool primary;
}

/// Υπενθύμιση. Το text έχει <b>…</b> για τα έντονα, όπως στο παλιό HomeFlow.
class Reminder {
  Reminder({required this.sort, required this.cls, required this.icon, required this.text, required this.sub, this.acts = const []});
  final num sort;
  final String cls, icon, text, sub;
  final List<Act> acts;
}

/// Κατάσταση των δεύτερων αντιγράφων (μόνο στον υπολογιστή)
class ExtraBackup {
  ExtraBackup(this.dir, this.last, this.present);
  final String dir;
  final String? last;
  final bool present;
}

class BackupState {
  BackupState({this.cloud, this.usb});
  final ExtraBackup? cloud, usb;
}

String agoText(String? iso) {
  if (iso == null || iso.isEmpty) return 'ποτέ';
  final t = DateTime.parse(iso).toLocal();
  final d = (now.difference(t).inMilliseconds / 86400000).floor();
  final hm = '${pad(t.hour)}:${pad(t.minute)}';
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  return d <= 0 && sameDay ? 'σήμερα $hm' : d <= 1 ? 'χθες $hm' : 'πριν $d μέρες (${shortDate(dayStr(t))})';
}

int _daysSince(String iso) => (now.difference(DateTime.parse(iso)).inMilliseconds / 86400000).floor();

extension Reminders on Db {
  List<Reminder> backupReminders(BackupState? b) {
    final out = <Reminder>[];
    if (b == null) return out;
    final usb = b.usb, cloud = b.cloud;
    if (usb != null && (usb.last == null || now.difference(DateTime.parse(usb.last!)).inMilliseconds > 30 * 86400000)) {
      out.add(Reminder(sort: 30, cls: 'wait', icon: '🔌', text: 'Αντίγραφο σε USB', sub: 'τελευταίο: ${agoText(usb.last)}. Συνδέστε το USB στον υπολογιστή.',
          acts: [const Act('🛟 Αντίγραφο τώρα', 'bk-now', {'k': 'usb'})]));
    }
    if (cloud != null && (!cloud.present || cloud.last == null || now.difference(DateTime.parse(cloud.last!)).inMilliseconds > 3 * 86400000)) {
      out.add(Reminder(sort: 29, cls: 'late', icon: '☁️', text: 'Το αντίγραφο στο cloud απέτυχε',
          sub: cloud.present ? 'τελευταίο: ${agoText(cloud.last)}' : 'ο φάκελος δεν βρέθηκε · είναι ανοιχτό το OneDrive / Google Drive;',
          acts: [const Act('🛟 Δοκιμή', 'bk-now', {'k': 'cloud'})]));
    }
    if (cloud == null && usb == null && transactions.length > 20) {
      out.add(Reminder(sort: 40, cls: 'wait', icon: '🛟', text: 'Δεν υπάρχει δεύτερο αντίγραφο', sub: 'σε βλάβη του υπολογιστή τα στοιχεία θα χαθούν',
          acts: [const Act('Ρύθμιση', 'bk-setup')]));
    }
    return out;
  }

  List<Reminder> noteReminders() => [
        for (final n in notes)
          if (n['done'] != true && daysUntil(strOf(n['date'])) <= 7)
            () {
              final dd = daysUntil(strOf(n['date']));
              return Reminder(
                  sort: dd, cls: dd < 0 ? 'late' : 'wait', icon: '📝', text: strOf(n['text']) + (truthy(n['amount']) ? ' · ${eur(numOf(n['amount']))}' : ''),
                  sub: dd < 0 ? 'ήταν ${shortDate(n['date'])}' : dd == 0 ? 'σήμερα' : dd == 1 ? 'αύριο' : 'σε $dd μέρες (${shortDate(n['date'])})',
                  acts: [Act('✓ Έγινε', 'note-done', {'id': n['id']}, true), Act('✎', 'note-edit', {'id': n['id']})]);
            }(),
      ];

  /// Όλες οι υπενθυμίσεις. [backup] υπάρχει μόνο στον υπολογιστή.
  List<Reminder> reminders({BackupState? backup}) {
    final out = <Reminder>[];
    for (final t in taxes) {
      final inst = listOf(t['installments']);
      final due = [for (var k = 0; k < inst.length; k++) (i: inst[k], k: k, dd: daysUntil(strOf(inst[k]['due'])))]
          .where((x) => x.i['paid'] != true && x.dd <= 20).toList();
      if (due.isEmpty) continue;
      final late = due.where((x) => x.dd < 0).toList();
      if (due.length == 1) {
        final x = due.first;
        out.add(Reminder(sort: x.dd, cls: x.dd < 0 ? 'late' : 'wait', icon: '🏛️', text: '${t['name']} – ${t['person']}: <b>${eur(numOf(x.i['amount']))}</b>',
            sub: x.dd < 0 ? 'έληξε ${shortDate(x.i['due'])}' : x.dd == 0 ? 'λήγει σήμερα' : 'λήγει σε ${x.dd} ${x.dd == 1 ? 'μέρα' : 'μέρες'} (${shortDate(x.i['due'])})',
            acts: [Act('✓ Πληρωμή', 'tax-pay', {'id': t['id'], 'k': x.k}, true)]));
      } else {
        final total = due.fold<double>(0, (a, x) => a + numOf(x.i['amount']));
        out.add(Reminder(sort: due.first.dd, cls: late.isNotEmpty ? 'late' : 'wait', icon: '🏛️', text: '${t['name']} – ${t['person']}: <b>${due.length} δόσεις, ${eur(total)}</b>',
            sub: late.isNotEmpty ? '${late.length} ${late.length == 1 ? 'έχει λήξει' : 'έχουν λήξει'} (η πρώτη ${shortDate(late.first.i['due'])})' : 'η πρώτη λήγει ${shortDate(due.first.i['due'])}',
            acts: [const Act('🏛️ Εφορία', 'goto-page', {'page': 'tax'})]));
      }
    }
    for (final c in cars.where((c) => !truthy(c['sold']))) {
      final st = carService(c);
      if (st != null && st.left < 1500) {
        out.add(Reminder(sort: st.left < 0 ? -50 : 5, cls: st.left < 0 ? 'late' : 'wait', icon: '🔧', text: '${c['name']}: σέρβις στα <b>${int0(st.next)} km</b>',
            sub: st.left < 0 ? 'εκπρόθεσμο κατά ${int0(-st.left)} km' : 'σε ${int0(st.left)} km', acts: [Act('🔧 Έγινε', 'car-service', {'id': c['id']})]));
      }
      final kteo = strOf(c['kteo']);
      if (kteo.isNotEmpty) {
        final dd = daysUntil(kteo);
        if (dd <= 30) {
          out.add(Reminder(sort: dd, cls: dd < 0 ? 'late' : 'wait', icon: '🚗', text: '${c['name']}: ΚΤΕΟ', sub: dd < 0 ? 'έληξε ${shortDate(kteo)}' : 'σε $dd μέρες (${shortDate(kteo)})',
              acts: [Act('✎', 'car-edit', {'id': c['id']})]));
        }
      }
    }
    {
      final y0 = now.year;
      for (final y in [y0 - 1, y0]) {
        final r = fieldYear(y);
        if (r.hours != 0 && r.paid == 0 && (y < y0 || now.month - 1 >= 9)) {
          final rate = fieldRate();
          out.add(Reminder(sort: 15, cls: 'wait', icon: '🌱', text: 'Χωράφι: πότισμα $y, <b>${hrs(r.hours)} ώρες</b>',
              sub: 'απλήρωτο${rate != 0 ? ' · περίπου ${eur(r.hours * rate)}' : ''}', acts: [const Act('💶 Πληρωμή', 'field-pay')]));
        }
      }
    }
    for (final r in recurring) {
      if (!truthy(r['active']) || !truthy(r['until']) || recEnded(r)) continue;
      final m = monthsBetween(curYM(), strOf(r['until']));
      if (m <= 2) {
        out.add(Reminder(sort: 10 + m, cls: 'wait', icon: '🏁',
            text: '${catName(r['categoryId'])}${truthy(r['note']) ? ' – ${r['note']}' : ''}: ${truthy(r['total']) ? 'τελευταία δόση' : 'τελευταία φορά'}',
            sub: m == 0 ? 'αυτόν τον μήνα (${ymLabel(r['until'])})' : 'τον ${ymLabel(r['until'])}', acts: [const Act('🔁 Πάγια', 'goto-page', {'page': 'recurring'})]));
      }
    }
    out.addAll(backupReminders(backup));
    for (final p in policies) {
      final next = strOf(p['next']);
      if (next.isEmpty) continue;
      final dd = daysUntil(next);
      if (dd <= 30) {
        out.add(Reminder(sort: dd, cls: dd < 0 ? 'late' : 'wait', icon: polIcon(p),
            text: '${p['name']}${truthy(p['what']) ? ' – ${p['what']}' : ''}${truthy(p['amount']) ? ': <b>${eur(numOf(p['amount']))}</b>' : ''}',
            sub: dd < 0 ? 'έληξε ${shortDate(next)}' : dd == 0 ? 'σήμερα' : 'σε $dd μέρες (${shortDate(next)})', acts: [Act('✓ Πληρωμή', 'pol-pay', {'id': p['id']}, true)]));
      }
    }
    for (final a in accounts) {
      final mat = strOf(a['maturity']);
      if (a['archived'] == true || mat.isEmpty) continue;
      final dd = daysUntil(mat);
      if (dd <= 7 && dd >= -15) {
        out.add(Reminder(sort: dd, cls: dd < 0 ? 'late' : 'wait', icon: '🔒', text: 'Προθεσμιακή ${a['bank']} · ${a['name']}',
            sub: dd < 0 ? 'έληξε ${shortDate(mat)}' : dd == 0 ? 'λήγει σήμερα' : 'λήγει σε $dd ${dd == 1 ? 'μέρα' : 'μέρες'} (${shortDate(mat)})',
            acts: [Act('⚙ Νέα λήξη', 'acc-edit', {'id': a['id']})]));
      }
    }
    for (final t in tenants) {
      final end = strOf(t['end']);
      if (end.isNotEmpty && lt(end, curYM())) continue;
      for (final (k, label, icon) in [('leaseEnd', 'λήγει το συμβόλαιο', '📄'), ('adjust', 'αναπροσαρμογή ενοικίου', '📈')]) {
        final v = strOf(t[k]);
        if (v.isEmpty) continue;
        final dd = daysUntil(v);
        if (dd <= 30 && dd >= -30) {
          out.add(Reminder(sort: dd, cls: dd < 0 ? 'late' : 'wait', icon: icon, text: '${t['name']}: $label', sub: dd < 0 ? 'ήταν ${shortDate(v)}' : 'σε $dd μέρες (${shortDate(v)})',
              acts: [Act('✎ Στοιχεία', 'tenant-edit', {'id': t['id']})]));
        }
      }
    }
    // κατηγορίες που πλησιάζουν ή ξεπερνούν την πρόβλεψη της χρονιάς
    {
      final y = now.year;
      final over = <({J c, double sp, int pct})>[];
      for (final c in categories) {
        final budget = numOf(c['budget']);
        if (c['type'] == 'expense' && budget > 0 && c['archived'] != true) {
          final sp = sum(transactions.where((t) => t['categoryId'] == c['id'] && yOf(t) == y && t['planned'] != true));
          if (sp >= budget * 0.9) over.add((c: c, sp: sp, pct: jsRound(sp / budget * 100)));
        }
      }
      over.sort((a, b) => b.pct.compareTo(a.pct));
      const goYear = Act('📅 Έτος', 'goto-page', {'page': 'year'});
      if (over.isNotEmpty && over.length <= 3) {
        for (final o in over) {
          out.add(Reminder(sort: 45, cls: o.pct > 100 ? 'late' : 'wait', icon: keepEmoji + strOf(o.c['icon']),
              text: '${o.c['name']}: ${o.pct > 100 ? 'πάνω από την πρόβλεψη' : 'στο ${o.pct}% της πρόβλεψης'}', sub: '${eur(o.sp)} από ${eur(numOf(o.c['budget']))} για το $y', acts: [goYear]));
        }
      } else if (over.isNotEmpty) {
        out.add(Reminder(sort: 45, cls: over.any((o) => o.pct > 100) ? 'late' : 'wait', icon: '📊', text: '${over.length} κατηγορίες κοντά ή πάνω από την πρόβλεψη',
            sub: over.take(4).map((o) => '${o.c['name']} ${o.pct}%').join(' · ') + (over.length > 4 ? ' …' : ''), acts: [goYear]));
      }
    }
    // υπόλοιπα λογαριασμών πάνω από 2 μήνες παλιά
    final accs = accounts.where((a) => a['archived'] != true && !isLimited(a) && listOf(a['history']).isNotEmpty).toList();
    if (accs.isNotEmpty) {
      final dates = accs.map((a) => accBalanceAt(a)!.date).toList()..sort();
      final lastDate = dates.last;
      final days = -daysUntil(lastDate);
      if (days > 60) {
        out.add(Reminder(sort: 35, cls: 'wait', icon: '💰', text: 'Ενημερώστε τα υπόλοιπα των λογαριασμών', sub: 'η τελευταία ενημέρωση ήταν ${shortDate(lastDate)}',
            acts: [const Act('💰 Λογαριασμοί', 'goto-page', {'page': 'money'})]));
      }
    }
    out.addAll(noteReminders());
    // USB: υπενθύμιση μία φορά την εβδομάδα (μόνο στον υπολογιστή)
    if (backup != null) {
      final u = backup.usb;
      if (u == null) {
        // όχι από την πρώτη μέρα, όταν δεν υπάρχει ακόμα τίποτα να χαθεί
        if (transactions.length > 20) {
          out.add(Reminder(sort: 60, cls: 'wait', icon: '🔌', text: 'Αντίγραφο σε USB', sub: 'Δεν έχει οριστεί ακόμα USB για τα αντίγραφα',
              acts: [const Act('Επιλογή USB', 'bk-choose', {'k': 'usb'}, true)]));
        }
      } else {
        final days = u.last != null ? _daysSince(u.last!) : 999;
        if (days >= 7) {
          out.add(Reminder(sort: 55, cls: 'wait', icon: '🔌', text: 'Συνδέστε το USB για αντίγραφο', sub: u.last != null ? 'Τελευταίο αντίγραφο πριν από $days μέρες' : 'Δεν έχει γίνει ακόμα αντίγραφο',
              acts: [const Act('Αντίγραφο τώρα', 'bk-now', {'k': 'usb'}, true)]));
        }
      }
    }
    // σταθερή ταξινόμηση, όπως το sort της JavaScript
    final idx = {for (var i = 0; i < out.length; i++) out[i]: i};
    out.sort((a, b) { final c = a.sort.compareTo(b.sort); return c != 0 ? c : idx[a]!.compareTo(idx[b]!); });
    return out;
  }

  // ======================= ημερολόγιο πληρωμών =======================
  Map<int, List<CalEvent>> calEvents(int year, int month) {
    final s = ymOf(year, month), ev = <int, List<CalEvent>>{};
    void add(String? date, CalEvent e) {
      if (date == null || date.length < 7 || date.substring(0, 7) != s) return;
      final d = date.length >= 10 ? (int.tryParse(date.substring(8, 10)) ?? 1) : 1;
      (ev[d == 0 ? 1 : d] ??= []).add(e);
    }
    final td = todayStr();
    for (final t in transactions.where((t) => t['planned'] == true && strOf(t['date']).substring(0, 7) == s)) {
      add(t['dayKnown'] == false ? '$s-01' : strOf(t['date']), CalEvent(keepEmoji + catIcon(t['categoryId']), catName(t['categoryId']), numOf(t['amount']), strOf(t['type']),
          lt(strOf(t['date']), td) ? 'late' : 'wait', 2, Act('✓ Καταχώρηση', 'confirm-planned', {'id': t['id']}, true)));
    }
    for (final n in notes) {
      final date = strOf(n['date']);
      add(date, CalEvent('📝', strOf(n['text']), numOf(n['amount']), 'expense', n['done'] == true ? 'ok' : lt(date, td) ? 'late' : 'wait', 2,
          n['done'] == true ? null : Act('✓ Έγινε', 'note-done', {'id': n['id']}, true)));
    }
    for (final x in taxInst()) {
      final due = strOf(x.i['due']);
      final paid = x.i['paid'] == true;
      add(due, CalEvent('🏛️', '${x.t['name']} – ${x.t['person']} (δόση ${x.k + 1})', numOf(x.i['amount']), 'expense', paid ? 'ok' : lt(due, td) ? 'late' : 'wait', 1,
          paid ? null : Act('✓ Πληρωμή', 'tax-pay', {'id': x.t['id'], 'k': x.k}, true)));
    }
    for (final t in tenants) {
      if (!tenantActiveIn(t, s)) continue;
      final st = tenantMonthStatus(t, s);
      final dueDay = truthy(t['dueDay']) ? numOf(t['dueDay']).toInt() : 1;
      add('$s-${pad(dueDay < lastDay(s) ? dueDay : lastDay(s))}', CalEvent('🔑', 'Ενοίκιο ${t['name']}', st.due, 'income', st.cls, 3,
          st.cls == 'ok' ? null : Act('💶 Πληρωμή', 'tenant-pay', {'id': t['id']})));
      if (truthy(t['leaseEnd'])) add(strOf(t['leaseEnd']), CalEvent('📄', '${t['name']}: λήγει το συμβόλαιο', 0, '', 'wait', 5));
      if (truthy(t['adjust'])) add(strOf(t['adjust']), CalEvent('📈', '${t['name']}: αναπροσαρμογή ενοικίου', 0, '', 'wait', 5));
    }
    for (final c in cars) {
      final k = strOf(c['kteo']);
      if (!truthy(c['sold']) && k.isNotEmpty) add(k, CalEvent('🚗', '${c['name']}: ΚΤΕΟ', 0, '', lt(k, td) ? 'late' : 'wait', 4));
    }
    for (final a in accounts) {
      if (a['archived'] != true && truthy(a['maturity'])) {
        add(strOf(a['maturity']), CalEvent('🔒', 'Λήγει προθεσμιακή ${a['bank']} · ${a['name']}', 0, '', 'wait', 4, Act('⚙', 'acc-edit', {'id': a['id']})));
      }
    }
    for (final p in policies) {
      final next = strOf(p['next']);
      add(next, CalEvent(polIcon(p), '${p['name']}${truthy(p['what']) ? ' – ${p['what']}' : ''}', numOf(p['amount']), 'expense', lt(next, td) ? 'late' : 'wait', 1,
          Act('✓ Πληρωμή', 'pol-pay', {'id': p['id']}, true)));
    }
    for (final l in ev.values) {
      final idx = {for (var i = 0; i < l.length; i++) l[i]: i};
      l.sort((a, b) { final c = a.sort.compareTo(b.sort); return c != 0 ? c : idx[a]!.compareTo(idx[b]!); });
    }
    return ev;
  }
}

class CalEvent {
  CalEvent(this.icon, this.text, this.amt, this.type, this.cls, this.sort, [this.act]);
  final String icon, text, type, cls;
  final double amt;
  final int sort;
  final Act? act;
}
