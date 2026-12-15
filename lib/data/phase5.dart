// HomeFlow · Φάση 5: σύνοψη μήνα (για το PDF), συγκεντρωτικό Excel, CSV, κατηγορίες, συνημμένα
// (αντίστοιχο των report.js, excel.js, attachments.js και των ενεργειών κατηγοριών του παλιού HomeFlow)
import 'dart:math' as math;

import '../core/format.dart';
import 'db.dart';
import 'model.dart';
import 'phase3.dart';
import 'phase4.dart';
import 'reminders.dart';
import 'tx.dart';

// ======================= σύνοψη μήνα (μία σελίδα Α4) =======================
// Για να μένει πάντα σε μία σελίδα: κάθε γραμμή πίνακα είναι μία σειρά και μετράμε πόσο ύψος
// πιάνει κάθε κομμάτι. Αν δεν χωράνε όλα, πρώτα μικραίνουν τα γράμματα και μετά κρύβονται
// οι μικρότερες γραμμές με «και άλλοι N».
const _rptRoom = 236.0;
const _rptRow = {'normal': 5.9, 'dense': 5.0};
const _rptH2 = {'normal': 8.6, 'dense': 7.6};
const _rptMin = {'cats': 6, 'rent': 5, 'todo': 4};

class RptLayout {
  RptLayout(this.dense, this.cats, this.rent, this.todo);
  final bool dense;
  final int cats, rent, todo;
}

RptLayout rptLayout(int nCats, int nRent, int nTodo) {
  double height(Map<String, int> k, String mode) {
    final r = _rptRow[mode]!;
    return (k['cats']! + 2) * r + (nRent != 0 ? (k['rent']! + 2) * r + _rptH2[mode]! : 0) + _rptH2[mode]! + math.max(1, k['todo']!) * r;
  }

  final need = {'cats': nCats, 'rent': nRent, 'todo': nTodo};
  for (final mode in ['normal', 'dense']) {
    if (height(need, mode) <= _rptRoom) return RptLayout(mode == 'dense', nCats, nRent, nTodo);
  }
  final k = {...need};
  // κόβουμε μία γραμμή κάθε φορά από το μεγαλύτερο κομμάτι που μπορεί να μικρύνει
  while (height(k, 'dense') > _rptRoom) {
    final can = k.keys.where((x) => k[x]! > _rptMin[x]!).toList();
    if (can.isEmpty) break;
    final x = stableSorted(can, (a, b) => k[b]!.compareTo(k[a]!)).first;
    k[x] = k[x]! - 1;
  }
  return RptLayout(true, k['cats']!, k['rent']!, k['todo']!);
}

/// Κρατάει τις πρώτες γραμμές ώστε μαζί με τη γραμμή «και άλλοι» να είναι το πολύ max
({List<T> shown, List<T> rest}) rptCut<T>(List<T> rows, int max) =>
    rows.length <= max ? (shown: rows, rest: <T>[]) : (shown: rows.sublist(0, max - 1), rest: rows.sublist(max - 1));

/// Καθαρό κείμενο από το κείμενο μιας υπενθύμισης (χωρίς <b> και περιττά κενά)
String rptClean(String? s) => (s ?? '').replaceAll(RegExp(r'<[^>]+>'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

class RptCat {
  RptCat(this.name, this.extra, this.v, {this.more = false});
  final String name;
  final bool extra, more;
  final double v;
}

class RptRent {
  RptRent(this.t, this.st, this.bal, this.state, this.bad);
  final J t;
  final TenantStatus st;
  final double bal;
  final String state;
  final bool bad;
}

class RptTodo {
  RptTodo(this.sort, this.text, this.when, this.amt, this.late);
  final String sort, text, when;
  final double amt;
  final bool late;
}

class MonthReport {
  MonthReport(this.y, this.m, this.tI, this.tE, this.yI, this.yE, this.extra, this.cI, this.cE, this.rent, this.todo, this.layout);
  final int y, m;
  final double tI, tE, yI, yE, extra;
  final List<RptCat> cI, cE;
  final List<RptRent> rent;
  final List<RptTodo> todo;
  final RptLayout layout;
  double get bal => round2(tI - tE);
  String get s => ymOf(y, m);
}

// ======================= συγκεντρωτικό Excel =======================
/// Ένα κελί του Excel: τιμή (κείμενο ή αριθμός) και στυλ, όπως στο παλιό xlsx.js
class XC {
  const XC(this.v, [this.s]);
  final Object? v;
  final String? s;
  Map<String, Object?> toJson() => {'v': v, 's': s};
}

class XSheet {
  XSheet(this.name, this.rows, this.widths, {this.freeze = 0, this.landscape = false, this.key = ''});
  final String name;
  final List<List<Object?>> rows;
  final List<num> widths;
  final int freeze;
  final bool landscape;
  String key;
  bool active = false;
}

class XBook {
  XBook(this.title, this.sheets);
  final String title;
  final List<XSheet> sheets;
}

XC xh(String v) => XC(v, 'head');
XC? xm(num? v) => v == null || v == 0 || (v is double && v.isNaN) ? null : XC(round2(v), 'money');
XC xmz(num? v) => XC(round2(v ?? 0), 'money');
XC xmb(num? v) => XC(round2(v ?? 0), 'moneyB');
XC xb(String v) => XC(v, 'bold');
XC xtt(String v) => XC(v, 'totalTxt');
XC? xn(num? v) => v == null ? null : XC(v, 'num');
XC? xd(String? s) {
  if (s == null || s.isEmpty) return null;
  final p = s.split('-').map(int.parse).toList();
  final d = DateTime.utc(p[0], p[1], p.length > 2 ? p[2] : 1);
  return XC(d.difference(DateTime.utc(1899, 12, 30)).inDays, 'date');
}

List<List<Object?>> xHeadRows(String title, [String? sub]) => [
      [XC(title, 'title')],
      [XC(sub == null || sub.isEmpty ? 'HomeFlow · ${shortDate(todayStr())}' : sub, 'sub')],
      [],
    ];

String _strip(String s) => s.replaceAll(RegExp(r'<[^>]+>'), '');

/// Αριθμός σε κείμενο για CSV (δεκαδικά με κόμμα)
String csvNum(num n) => jsNum(round2(n)).replaceFirst('.', ',');
String csvCell(Object? v) {
  final s = v == null ? '' : '$v';
  return RegExp('[;"\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
}

// ======================= συνημμένα =======================
const attExts = ['pdf', 'jpg', 'jpeg', 'png', 'heic', 'gif', 'webp', 'doc', 'docx', 'xls', 'xlsx', 'odt', 'txt'];
String attIcon(String n) {
  final s = n.toLowerCase();
  if (s.endsWith('.pdf')) return '📄';
  if (RegExp(r'\.(jpe?g|png|heic|gif|webp)$').hasMatch(s)) return '🖼️';
  if (RegExp(r'\.(docx?|odt)$').hasMatch(s)) return '📝';
  if (RegExp(r'\.(xlsx?|ods|csv)$').hasMatch(s)) return '📊';
  return '📎';
}

/// Όνομα αρχείου όπως στον φάκελο «Συνημμένα» του παλιού: ημερομηνία_τυχαίο_όνομα
String attFileName(String name, String rand) => '${DateTime.now().toIso8601String().substring(0, 10)}_${rand}_${name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')}';

/// Όνομα του PDF ενός μήνα στον φάκελο «Μηνιαίες συνόψεις»
String monthPdfName(String s) => 'HomeFlow $s ${months[int.parse(s.substring(5)) - 1]}.pdf';

extension Phase5 on Db {
  // ---------- σύνοψη μήνα ----------
  List<RptCat> rptCatList(List<J> list) {
    final by = <String, double>{};
    for (final t in list) {
      final c = strOf(t['categoryId']);
      by[c] = (by[c] ?? 0) + numOf(t['amount']);
    }
    final rows = [for (final e in by.entries) RptCat(catName(e.key), catById(e.key)?['extra'] == true, round2(e.value))];
    return stableSorted(rows, (a, b) => b.v.compareTo(a.v));
  }

  List<RptRent> rptRentRows(String s) => [
        for (final t in tenants)
          if (tenantActiveIn(t, s) && tenantRent(t, s) != 0)
            () {
              final st = tenantMonthStatus(t, s), bal = tenantLedger(t).balance;
              final state = st.due == 0 ? '—' : st.paid >= st.due - 0.005 ? 'Εξοφλήθηκε' : st.paid > 0 ? 'Μερικώς' : 'Ανεξόφλητο';
              return RptRent(t, st, bal, state, state != 'Εξοφλήθηκε' && state != '—');
            }(),
      ];

  /// Τι μένει ανοιχτό: δόσεις εφορίας, προγραμματισμένα του μήνα, υπενθυμίσεις
  List<RptTodo> rptTodoItems(int year, int month, {BackupState? backup}) {
    final s = ymOf(year, month), end = '$s-${pad(DateTime(year, month + 1, 0).day)}', td = todayStr();
    final items = <RptTodo>[];
    for (final t in taxes) {
      final inst = listOf(t['installments']);
      for (var k = 0; k < inst.length; k++) {
        final i = inst[k], due = strOf(i['due']);
        if (truthy(i['paid']) || !le(due, end)) continue;
        items.add(RptTodo(due, '${strOf(t['name'])}${truthy(t['person']) ? ' – ${strOf(t['person'])}' : ''}: δόση ${k + 1}',
            '${lt(due, td) ? 'έληξε ' : 'λήγει '}${shortDate(due)}', numOf(i['amount']), lt(due, td)));
      }
    }
    for (final t in txIn(year, month, planned: true)) {
      final d = strOf(t['date']);
      items.add(RptTodo(d, '${catName(t['categoryId'])}${truthy(t['note']) ? ' – ${strOf(t['note'])}' : ''} (${t['type'] == 'expense' ? 'έξοδο' : 'έσοδο'}, εκκρεμεί)',
          shortDate(d), numOf(t['amount']), lt(d, td)));
    }
    final seen = items.map((x) => x.text).toSet();
    for (final r in reminders(backup: backup)) {
      // οι δόσεις της εφορίας είναι ήδη παραπάνω, μία-μία
      if (r.acts.any((a) => a.action == 'tax-pay' || (a.action == 'goto-page' && a.args['page'] == 'tax'))) continue;
      var text = rptClean(r.text), sub = rptClean(r.sub), when = '';
      if (seen.contains(text)) continue;
      // στη στήλη της ημερομηνίας μόνο κάτι σύντομο· τα υπόλοιπα πάνε δίπλα στο κείμενο
      final d = RegExp(r'\(([^()]*\d{4})\)\s*$').firstMatch(sub);
      if (d != null) {
        when = d.group(1)!;
        sub = '';
      } else if (sub.length <= 16) {
        when = sub;
        sub = '';
      }
      items.add(RptTodo('9', sub.isNotEmpty ? '$text · $sub' : text, when, 0, r.cls == 'late'));
    }
    return stableSorted(items, (a, b) => a.sort.compareTo(b.sort));
  }

  MonthReport monthReport(int year, int month, {BackupState? backup}) {
    final inc = txIn(year, month, type: 'income'), exp = txIn(year, month, type: 'expense');
    final a = yearAgg(year);
    final yI = round2(a.mInc.take(month).fold<double>(0, (x, y) => x + y)), yE = round2(a.mExp.take(month).fold<double>(0, (x, y) => x + y));
    final extra = round2(exp.where((t) => catById(t['categoryId'])?['extra'] == true).fold<double>(0, (x, t) => x + numOf(t['amount'])));
    final cI = rptCatList(inc), cE = rptCatList(exp), rent = rptRentRows(ymOf(year, month)), todo = rptTodoItems(year, month, backup: backup);
    final l = rptLayout(math.max(math.max(cI.length, cE.length), 1), rent.length, todo.length);
    return MonthReport(year, month, sum(inc), sum(exp), yI, yE, extra, cI, cE, rent, todo, l);
  }

  // ---------- Excel ----------
  XSheet _catSheet(int year, String type) {
    final a = yearAgg(year);
    final data = a.byCat[type == 'expense' ? 'exp' : 'inc']!, pl = a.byCat[type == 'expense' ? 'expPl' : 'incPl']!;
    final isExp = type == 'expense';
    final rows = xHeadRows('${isExp ? 'Έξοδα' : 'Έσοδα'} $year ανά κατηγορία', 'Τα ποσά των προγραμματισμένων (που δεν έχουν πραγματοποιηθεί) δεν υπολογίζονται.');
    rows.add([xh('Κατηγορία'), ...monthsShort.map(xh), xh('Σύνολο'), if (isExp) ...[xh('Πρόβλεψη'), xh('Διαφορά')]]);
    final tot = List.filled(12, 0.0);
    final cats = stableSorted(categories.where((c) => c['type'] == type), (x, y) => numOf(x['order']).compareTo(numOf(y['order'])));
    for (final c in cats) {
      final id = strOf(c['id']);
      final arr = data[id];
      if (arr == null && pl[id] == null) continue;
      final vals = arr ?? List.filled(12, 0.0);
      for (var i = 0; i < 12; i++) { tot[i] += vals[i]; }
      final s = vals.fold<double>(0, (x, y) => x + y);
      final budget = numOf(c['budget']);
      rows.add([
        '${strOf(c['icon'])} ${strOf(c['name'])}${c['extra'] == true ? ' (έκτακτο)' : ''}', ...vals.map(xm), xmz(s),
        if (isExp) ...[budget != 0 ? xmz(budget) : null, budget != 0 ? XC(round2(budget - s), budget - s < 0 ? 'moneyR' : 'moneyG') : null],
      ]);
    }
    rows.add([
      xtt('Σύνολο'), ...tot.map(xmb), xmb(tot.fold<double>(0, (x, y) => x + y)),
      if (isExp) ...[xmb(categories.where((c) => c['type'] == 'expense').fold<double>(0, (x, c) => x + numOf(c['budget']))), null],
    ]);
    return XSheet('${isExp ? 'Έξοδα' : 'Έσοδα'} $year', rows, [34, ...List.filled(12, 11), 13, 13, 12], freeze: 4, landscape: true, key: isExp ? 'year' : 'year-inc');
  }

  List<Object?> _txRow(J t, String month) => [
        t['dayKnown'] == false ? null : xd(strOf(t['date'])), month, catName(t['categoryId']), strOf(t['note']), strOf(t['person']),
        [strOf(t['method']), truthy(t['accountId']) && accById(strOf(t['accountId'])) != null ? accLabel(accById(strOf(t['accountId']))) : ''].where((x) => x.isNotEmpty).join(' · '),
        t['type'] == 'income' ? xmz(numOf(t['amount'])) : null, t['type'] == 'expense' ? xmz(numOf(t['amount'])) : null, t['planned'] == true ? 'προγραμματισμένο' : '',
      ];

  /// Το συγκεντρωτικό Excel μιας χρονιάς. [focus] = η σελίδα από όπου πατήθηκε (ανοίγει σε εκείνο το φύλλο).
  XBook summaryBook(int year, String focus, {bool declTab = false, BackupState? backup}) {
    final sheets = <XSheet>[];
    final a = yearAgg(year);
    final td = todayStr();
    // 1. Σύνοψη
    {
      final rows = xHeadRows('Σύνοψη $year');
      rows.add([xh('Μήνας'), xh('Έσοδα'), xh('Έξοδα'), xh('Υπόλοιπο'), xh('Έξοδα χωρίς έκτακτα')]);
      double ti = 0, te = 0, tn = 0;
      for (var m = 0; m < 12; m++) {
        ti += a.mInc[m];
        te += a.mExp[m];
        tn += a.mExpNoExtra[m];
        rows.add([months[m], xm(a.mInc[m]), xm(a.mExp[m]), a.mInc[m] != 0 || a.mExp[m] != 0 ? XC(round2(a.mInc[m] - a.mExp[m]), 'money') : null, xm(a.mExpNoExtra[m])]);
      }
      rows.add([xtt('Σύνολο'), xmb(ti), xmb(te), xmb(ti - te), xmb(tn)]);
      rows.addAll([[], [xb('Συνοπτική εικόνα (σήμερα)')]]);
      final mt = moneyTotals(td);
      final owed = tenants.fold<double>(0, (x, t) => x + math.max(0, tenantLedger(t).balance));
      final taxLeft = taxInst().where((x) => !truthy(x.i['paid']) && int.parse(strOf(x.i['due']).substring(0, 4)) == year).fold<double>(0, (s, x) => s + numOf(x.i['amount']));
      final taxLate = taxInst().where((x) => !truthy(x.i['paid']) && lt(strOf(x.i['due']), td)).length;
      rows.add(['Σύνολο χρημάτων (σε €)', xmz(mt.all)]);
      rows.add(['Οφειλές ενοικίων', xmz(owed)]);
      rows.add(['Εφορία: υπόλοιπο για το $year', xmz(taxLeft), taxLate != 0 ? '$taxLate ληξιπρόθεσμες δόσεις' : '']);
      for (final p in people) {
        final b = personBalance(p);
        rows.add(['${strOf(p['name'])}: ${b >= 0 ? 'μας οφείλουν' : 'οφείλουμε'}', xmz(b.abs())]);
      }
      final rem = reminders(backup: backup);
      if (rem.isNotEmpty) {
        rows.addAll([[], [xb('Υπενθυμίσεις')]]);
        for (final r in rem) { rows.add([_strip(r.text), _strip(r.sub)]); }
      }
      sheets.add(XSheet('Σύνοψη $year', rows, [52, 16, 16, 16, 20], freeze: 4, key: 'home'));
    }
    sheets.add(_catSheet(year, 'expense'));
    sheets.add(_catSheet(year, 'income'));
    // Κινήσεις
    {
      final rows = xHeadRows('Κινήσεις $year', 'Όλες οι καταχωρήσεις της χρονιάς. Μπορείτε να τις φιλτράρετε από το Excel (Δεδομένα → Φίλτρο).');
      rows.add(['Ημερομηνία', 'Μήνας', 'Κατηγορία', 'Σημείωση', 'Πρόσωπο', 'Τρόπος', 'Έσοδο', 'Έξοδο', 'Κατάσταση'].map(xh).toList());
      for (final t in stableSorted(transactions.where((t) => yOf(t) == year), (x, y) => strOf(x['date']).compareTo(strOf(y['date'])))) {
        rows.add(_txRow(t, months[mOf(t) - 1]));
      }
      sheets.add(XSheet('Κινήσεις $year', rows, [12, 12, 30, 34, 10, 11, 13, 13, 17], freeze: 4, key: 'list', landscape: true));
    }
    // Ενοίκια
    if (tenants.isNotEmpty) {
      final rows = xHeadRows('Ενοίκια $year', 'Πληρωμές ανά μήνα (ολόκληρο το ποσό του ενοικιαστή) και τρέχουσα οφειλή.');
      rows.add(['Ενοικιαστής', 'Ακίνητο', 'Ενοίκιο', 'Μερίδιό μας %', ...monthsShort, 'Σύνολο πληρωμών', 'Τρέχουσα οφειλή'].map(xh).toList());
      for (final t in tenants) {
        final pm = List.filled(12, 0.0);
        for (final p in tenantPayments(t).where((p) => yOf(p) == year)) { pm[mOf(p) - 1] += paidOf(p); }
        final b = tenantLedger(t).balance;
        final end = strOf(t['end']);
        rows.add([
          '${strOf(t['name'])}${end.isNotEmpty && lt(end, curYM()) ? ' (έφυγε)' : ''}', strOf(t['property']), xmz(currentRent(t)), XC(shareOf(t) / 100, 'pct'),
          ...pm.map(xm), xmz(pm.fold<double>(0, (x, y) => x + y)), XC(round2(b), b > 0.005 ? 'moneyR' : 'moneyG'),
        ]);
      }
      sheets.add(XSheet('Ενοίκια', rows, [26, 14, 12, 10, ...List.filled(12, 10), 13, 15], freeze: 4, key: 'rent', landscape: true));
      final dr = declRows(year);
      final r2 = xHeadRows('Ενοίκια για τη δήλωση $year', 'Ενοίκιο × μήνες μίσθωσης.');
      r2.add(['Ενοικιαστής', 'Ακίνητο', 'Μηνιαίο ενοίκιο', 'Μήνες', 'Ενοίκια χρονιάς', 'Μερίδιό μας %', 'Ποσό μεριδίου', 'Εισπράξεις ενοικίου', 'Παλιές οφειλές'].map(xh).toList());
      for (final r in dr) {
        r2.add([strOf(r.t['name']), strOf(r.t['property']), r.rents.map(eur).join(' → '), xn(r.months), xmz(r.contract), XC(r.share / 100, 'pct'), xmz(r.ours), xmz(r.rentPaid), xm(r.extra)]);
      }
      double s(double Function(DeclRow) f) => dr.fold<double>(0, (x, r) => x + f(r));
      r2.add([xtt('Σύνολο'), null, null, null, xmb(s((r) => r.contract)), null, xmb(s((r) => r.ours)), xmb(s((r) => r.rentPaid)), xmb(s((r) => r.extra))]);
      sheets.add(XSheet('Δήλωση $year', r2, [26, 14, 20, 8, 15, 11, 15, 17, 15], freeze: 4, key: 'decl'));
    }
    // Χρήματα
    if (accounts.isNotEmpty) {
      final rate = settings['usdPerEur'] == null ? 'undefined' : jsNum(settings['usdPerEur']).replaceFirst('.', ',');
      final rows = xHeadRows('Λογαριασμοί', 'Τελευταίο υπόλοιπο κάθε λογαριασμού. Ισοτιμία: 1 € = $rate \$');
      rows.add(['Είδος', 'Τράπεζα', 'Λογαριασμός', 'Δικαιούχος', 'Νόμισμα', 'Υπόλοιπο', 'Ημερομηνία', 'Σε €'].map(xh).toList());
      double tot = 0;
      for (final (k, l, _) in accKinds) {
        for (final ac in stableSorted(accounts.where((x) => x['kind'] == k && x['archived'] != true), (x, y) => numOf(x['order']).compareTo(numOf(y['order'])))) {
          final lb = lastBal(ac);
          final e = lb != null ? toEur(lb.balance, ac['currency'] as String?) : 0.0;
          tot += e;
          rows.add([l, ac['bank'], ac['name'], ac['owner'], ac['currency'] == 'USD' ? r'$' : '€', lb != null ? XC(lb.balance, 'num') : null, lb != null ? xd(lb.date) : null, xmz(e)]);
        }
      }
      rows.add([xtt('Σύνολο σε €'), null, null, null, null, null, null, xmb(tot)]);
      sheets.add(XSheet('Λογαριασμοί', rows, [24, 14, 22, 14, 9, 15, 12, 15], freeze: 4, key: 'money'));
    }
    // Ανά άτομο
    {
      final pr = personYearRows(year);
      if (pr.length > 1 || (pr.isNotEmpty && pr[0].who.isNotEmpty)) {
        final rows = xHeadRows('Ανά πρόσωπο $year', 'Από το πεδίο «Πρόσωπο» κάθε κίνησης. Τα προγραμματισμένα δεν υπολογίζονται.');
        rows.add(['Πρόσωπο', 'Έσοδα', 'Έξοδα', 'Διαφορά', 'Κύρια κατηγορία εξόδων'].map(xh).toList());
        for (final r in pr) {
          rows.add([r.who.isEmpty ? 'Κοινά (χωρίς πρόσωπο)' : r.who, xmz(r.inc), xmz(r.exp), XC(round2(r.inc - r.exp), r.inc - r.exp < 0 ? 'moneyR' : 'moneyG'),
            r.top.map((e) => '${catName(e.key)} ${eur0(e.value)}').join(' · ')]);
        }
        sheets.add(XSheet('Ανά πρόσωπο $year', rows, [26, 15, 15, 15, 60], freeze: 4, key: 'people-year'));
      }
    }
    // Κινήσεις λογαριασμών
    {
      final accs = accounts.where((a) => listOf(a['moves']).isNotEmpty || transactions.any((t) => t['accountId'] == a['id'] && t['planned'] != true)).toList();
      if (accs.isNotEmpty) {
        final rows = xHeadRows('Κινήσεις λογαριασμών', 'Το υπόλοιπο μετά από κάθε κίνηση. «📌» = υπόλοιπο που καταχωρήθηκε χειροκίνητα (ή από το Excel).');
        rows.add(['Λογαριασμός', 'Ημερομηνία', 'Περιγραφή', 'Ποσό', 'Υπόλοιπο'].map(xh).toList());
        for (final a in accs) {
          for (final r in accTimeline(a)) {
            rows.add([accLabel(a), xd(r.date), r.snap != null ? '📌 Καταχώρηση υπολοίπου' : (r.text.isNotEmpty ? r.text : (r.amount > 0 ? 'Κατάθεση' : 'Ανάληψη')),
              r.snap != null ? null : XC(r.amount, r.amount < 0 ? 'moneyR' : 'moneyG'), XC(r.bal, 'money')]);
          }
        }
        sheets.add(XSheet('Κινήσεις λογαριασμών', rows, [28, 12, 40, 14, 15], freeze: 4, key: 'accmoves'));
      }
    }
    // Εφορία
    if (taxes.isNotEmpty) {
      final rows = xHeadRows('Εφορία $year');
      rows.add(['Οφειλή', 'Υπόχρεος', 'Δόση', 'Λήξη', 'Ποσό', 'Κατάσταση', 'Πληρώθηκε'].map(xh).toList());
      for (final t in taxes) {
        final inst = listOf(t['installments']);
        for (var k = 0; k < inst.length; k++) {
          final i = inst[k], due = strOf(i['due']);
          if (int.parse(due.substring(0, 4)) != year) continue;
          rows.add([t['name'], t['person'], '${k + 1} / ${inst.length}', xd(due), xmz(numOf(i['amount'])),
            truthy(i['paid']) ? 'Πληρώθηκε' : lt(due, td) ? 'ΕΛΗΞΕ' : 'Εκκρεμεί', truthy(i['paidDate']) ? xd(strOf(i['paidDate'])) : null]);
        }
      }
      final ins = taxInst().where((x) => int.parse(strOf(x.i['due']).substring(0, 4)) == year).toList();
      rows.add([xtt('Πληρώθηκαν'), null, null, null, xmb(ins.where((x) => truthy(x.i['paid'])).fold<double>(0, (s, x) => s + numOf(x.i['amount'])))]);
      rows.add([xtt('Υπόλοιπο'), null, null, null, xmb(ins.where((x) => !truthy(x.i['paid'])).fold<double>(0, (s, x) => s + numOf(x.i['amount'])))]);
      sheets.add(XSheet('Εφορία $year', rows, [36, 10, 8, 12, 13, 14, 12], freeze: 4, key: 'tax'));
    }
    // Πάγια
    if (recurring.isNotEmpty) {
      final rows = xHeadRows('Πάγια');
      rows.add(['Τύπος', 'Κατηγορία', 'Σημείωση', 'Ποσό', 'Συχνότητα', 'Επόμενο', 'Τελευταίο', 'Κατάσταση'].map(xh).toList());
      for (final r in recurring) {
        final nd = nextDue(r);
        final until = strOf(r['until']);
        rows.add([
          r['type'] == 'income' ? 'Έσοδο' : 'Έξοδο', catName(r['categoryId']), strOf(r['note']), xmz(numOf(r['amount'])), freqText(r),
          r['active'] == true && nd != null ? ymLabel(nd) : '', until.isNotEmpty ? ymLabel(until) + (truthy(r['total']) ? ' (${jsNum(r['total'])} δόσεις)' : '') : '',
          r['active'] != true ? 'σε διακοπή' : recEnded(r) ? 'ολοκληρώθηκε' : r['variable'] == true ? 'ποσό κατά προσέγγιση' : '',
        ]);
      }
      sheets.add(XSheet('Πάγια', rows, [9, 28, 30, 12, 30, 16, 24, 20], freeze: 4, key: 'recurring', landscape: true));
    }
    // Οφειλές
    for (final p in people) {
      final rows = xHeadRows('Οφειλές: ${strOf(p['name'])}', strOf(p['note']));
      rows.add(['Ημερομηνία', 'Περιγραφή', 'Πληρωμές μας', 'Εισπράξεις', 'Υπόλοιπο'].map(xh).toList());
      double run = 0;
      for (final e in stableSorted(listOf(p['entries']), (x, y) => strOf(x['date']).compareTo(strOf(y['date'])))) {
        final amt = numOf(e['amount']);
        run = round2(run + (e['dir'] == 'out' ? amt : -amt));
        rows.add([xd(strOf(e['date'])), e['text'], e['dir'] == 'out' ? xmz(amt) : null, e['dir'] == 'in' ? xmz(amt) : null, xmz(run)]);
      }
      rows.add([xtt(run >= 0 ? 'Μας οφείλουν' : 'Οφείλουμε'), null, null, null, xmb(run.abs())]);
      sheets.add(XSheet('Οφειλές ${strOf(p['name'])}', rows, [12, 50, 16, 14, 14], freeze: 4, key: 'people'));
    }
    // Αυτοκίνητα
    if (cars.isNotEmpty) {
      final rows = xHeadRows('Αυτοκίνητα');
      rows.add(['Αυτοκίνητο', 'Μάρκα / μοντέλο', 'Πινακίδα', 'Χιλιόμετρα', 'Ημερομηνία', 'Επόμενο σέρβις (km)', 'Υπόλοιπο km', 'Χλμ $year', 'ΚΤΕΟ'].map(xh).toList());
      for (final c in cars) {
        final k = carKm(c), st = carService(c);
        rows.add([
          '${strOf(c['name'])}${truthy(c['sold']) ? ' (πουλήθηκε)' : ''}', [c['brand'], c['model'], c['year']].where(truthy).map(strOf).join(' '), strOf(c['plate']),
          k != null ? xn(numOf(k['km'])) : null, k != null ? xd(strOf(k['date'])) : null, st != null ? xn(st.next) : null,
          st != null ? XC(st.left, st.left < 0 ? 'moneyR' : 'num') : null, xn(carYearKm(c, year)), truthy(c['kteo']) ? xd(strOf(c['kteo'])) : null,
        ]);
      }
      rows.addAll([[], [xb('Σέρβις')], ['Αυτοκίνητο', 'Ημερομηνία', 'Χλμ', 'Εργασίες', 'Κόστος', 'Επόμενο (km)'].map(xh).toList()]);
      for (final c in cars) {
        for (final s in stableSorted(listOf(c['services']), (x, y) => strOf(y['date']).compareTo(strOf(x['date'])))) {
          rows.add([c['name'], xd(strOf(s['date'])), truthy(s['km']) ? xn(numOf(s['km'])) : null, s['work'], xm(numOf(s['cost'])), s['nextKm'] == null ? null : xn(numOf(s['nextKm']))]);
        }
      }
      sheets.add(XSheet('Αυτοκίνητα', rows, [24, 20, 12, 34, 13, 14, 12, 12, 12], key: 'cars'));
    }
    // Χωράφι
    final ws0 = listOf(field['waterings']), ps0 = listOf(field['payments']);
    if (ws0.isNotEmpty || ps0.isNotEmpty) {
      final rows = xHeadRows('Χωράφι – πότισμα');
      rows.add(['Χρονιά', 'Ποτίσματα', 'Ώρες', 'Πληρωμή', '€ την ώρα'].map(xh).toList());
      final ys = {...ws0.map((w) => int.parse(strOf(w['date']).substring(0, 4))), ...ps0.map((p) => numOf(p['year']).toInt())}.toList()..sort((x, y) => y.compareTo(x));
      for (final y in ys) {
        final r = fieldYearInfo(y);
        rows.add([xn(y), xn(r.ws.length), xn(r.hours), r.paid != 0 ? xmz(r.paid) : 'απλήρωτο', r.paid != 0 && r.hours != 0 ? xmz(r.paid / r.hours) : null]);
      }
      rows.addAll([[], [xb('Ποτίσματα $year')], ['Ημερομηνία', 'Ώρες'].map(xh).toList()]);
      for (final w in fieldYearInfo(year).ws) { rows.add([xd(strOf(w['date'])), xn(numOf(w['hours']))]); }
      sheets.add(XSheet('Χωράφι', rows, [12, 12, 10, 14, 12], key: 'field'));
    }
    // Ιστορικό
    {
      final rows = xHeadRows('Ιστορικό χρόνων');
      rows.add(['Χρονιά', 'Έσοδα', 'Έξοδα', 'Διαφορά', 'Πηγή'].map(xh).toList());
      for (final r in historyRows()) {
        rows.add([xn(r.y), xm(r.i), xm(r.e), r.i != null && r.e != null ? xmz(r.i! - r.e!) : null, r.src == 'Excel' ? 'Σύνολα από το παλιό Excel' : 'Καταχωρήσεις HomeFlow']);
      }
      sheets.add(XSheet('Ιστορικό', rows, [9, 15, 15, 15, 30], freeze: 4, key: 'history'));
    }
    const want = {'home': 'home', 'list': 'list', 'year': 'year', 'rent': 'rent', 'money': 'money', 'tax': 'tax', 'recurring': 'recurring', 'people': 'people', 'cars': 'cars', 'field': 'field', 'history': 'history'};
    final key = focus == 'rent' && declTab ? 'decl' : (want[focus] ?? 'home');
    final idx = sheets.indexWhere((s) => s.key == key);
    for (var i = 0; i < sheets.length; i++) { sheets[i].active = i == (idx < 0 ? 0 : idx); }
    return XBook('HomeFlow $year', sheets);
  }

  /// Μία λίστα κινήσεων σε Excel (ένα φύλλο)
  XBook txBook(List<J> list, String title) {
    final rows = xHeadRows(title);
    rows.add(['Ημερομηνία', 'Μήνας', 'Κατηγορία', 'Σημείωση', 'Πρόσωπο', 'Τρόπος', 'Έσοδο', 'Έξοδο', 'Κατάσταση'].map(xh).toList());
    double ti = 0, te = 0;
    for (final t in list) {
      if (t['type'] == 'income') {
        ti += numOf(t['amount']);
      } else {
        te += numOf(t['amount']);
      }
      rows.add(_txRow(t, '${months[mOf(t) - 1]} ${yOf(t)}'));
    }
    rows.add([xtt('Σύνολο'), null, null, null, null, null, xmb(ti), xmb(te)]);
    return XBook(title, [XSheet('Κινήσεις', rows, [12, 15, 30, 34, 10, 11, 13, 13, 17], freeze: 4, landscape: true)..active = true]);
  }

  /// Η χρονιά ανά κατηγορία σε CSV (για Excel)
  String yearCsv(int year) {
    final a = yearAgg(year);
    final lines = [['Κατηγορία', ...months, 'Σύνολο'].join(';')];
    for (final type in ['expense', 'income']) {
      lines.add(type == 'expense' ? 'ΕΞΟΔΑ' : 'ΕΣΟΔΑ');
      final data = a.byCat[type == 'expense' ? 'exp' : 'inc']!;
      for (final c in stableSorted(categories.where((c) => c['type'] == type), (x, y) => numOf(x['order']).compareTo(numOf(y['order'])))) {
        final arr = data[strOf(c['id'])];
        if (arr == null) continue;
        lines.add([csvCell(c['name']), ...arr.map(csvNum), csvNum(arr.fold<double>(0, (x, y) => x + y))].join(';'));
      }
      final tot = type == 'expense' ? a.mExp : a.mInc;
      lines.add(['Σύνολο', ...tot.map(csvNum), csvNum(tot.fold<double>(0, (x, y) => x + y))].join(';'));
      lines.add('');
    }
    return lines.join('\r\n');
  }

  // ---------- κατηγορίες (Ρυθμίσεις) ----------
  List<J> catsOf(String type) => stableSorted(categories.where((c) => c['type'] == type), (a, b) => numOf(a['order']).compareTo(numOf(b['order'])));

  Map<String, int> catCounts() {
    final m = <String, int>{};
    for (final t in transactions) {
      final c = strOf(t['categoryId']);
      m[c] = (m[c] ?? 0) + 1;
    }
    return m;
  }

  void moveCat(J c, int dir) {
    final list = catsOf(strOf(c['type']));
    final i = list.indexOf(c), j = i + dir;
    if (i < 0 || j < 0 || j >= list.length) return;
    final tmp = list[i];
    list[i] = list[j];
    list[j] = tmp;
    for (var k = 0; k < list.length; k++) { list[k]['order'] = k + (c['type'] == 'income' ? 100 : 0); }
  }

  String? addCat(String type, String name, String id) {
    name = name.trim();
    if (name.isEmpty) return 'Γράψτε ένα όνομα.';
    final order = [0, ...categories.map((c) => numOf(c['order']))].reduce(math.max).toInt() + 1;
    categories.add({'id': id, 'name': name, 'icon': type == 'expense' ? '📦' : '💶', 'type': type, 'color': palette[order % palette.length], 'budget': null, 'extra': false, 'archived': false, 'order': order});
    return null;
  }

  /// Διαγραφή κατηγορίας: μόνο αν δεν έχει καμία κίνηση
  bool deleteCat(J c) {
    if (transactions.any((t) => t['categoryId'] == c['id'])) return false;
    categories.remove(c);
    return true;
  }

  void setCatName(J c, String v) { if (v.trim().isNotEmpty) c['name'] = v.trim(); }
  void setCatBudget(J c, String v) {
    final x = double.tryParse(v.trim().replaceAll(',', '.'));
    c['budget'] = v.trim().isEmpty || x == null ? null : math.max(0, x);
  }

  // ---------- συνημμένα ----------
  /// Σε τι ανήκουν τα συνημμένα: ενοικιαστής, αυτοκίνητο, ασφάλεια, πρόσωπο ή κίνηση
  J? attOwner(String kind, String? id) => switch (kind) {
        'tenant' => tenantById(id),
        'car' => carById(id),
        'policy' => polById(id),
        'person' => personById(id),
        'tx' => transactions.where((t) => t['id'] == id).firstOrNull,
        _ => null,
      };
}
