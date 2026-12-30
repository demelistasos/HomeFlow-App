// NIKOnomy · Ρυθμίσεις → Οικογένεια: λογαριασμός, μέλη, προσκλήσεις
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cloud.dart';
import '../../app/state.dart';
import '../../app/sync.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/phase4.dart';
import '../../data/tx.dart';
import '../persons_list.dart';
import '../theme.dart';
import '../widgets.dart';

String _sees(bool all) => all ? 'Βλέπει όλα' : 'Βλέπει μόνο όσα περνάει';

class FamilyPanel extends StatefulWidget {
  const FamilyPanel({super.key, required this.app, required this.cloud});
  final AppState app;
  final Cloud cloud;
  @override
  State<FamilyPanel> createState() => _FamilyPanelState();
}

class _FamilyPanelState extends State<FamilyPanel> {
  Cloud get cloud => widget.cloud;
  final myName = TextEditingController(), family = TextEditingController(), code = TextEditingController();
  bool joining = false, inviteAll = false, busy = false;
  String? msg, lastCode;

  @override
  void initState() {
    super.initState();
    if (cloud.signedIn) cloud.refresh();
  }

  @override
  void dispose() {
    for (final c in [myName, family, code]) { c.dispose(); }
    super.dispose();
  }

  /// Τρέχει μια ενέργεια με τα κουμπιά κλειστά και δείχνει το μήνυμα, αν γύρισε κάποιο
  Future<bool> _do(Future<String?> Function() f) async {
    if (busy) return false;
    setState(() { busy = true; msg = null; });
    final e = await f();
    if (mounted) setState(() { busy = false; msg = e; });
    return e == null;
  }

  Future<bool> _ask(String title, String text, String ok) async =>
      await showDialog<bool>(
        context: context, animationStyle: motionStyle(context),
        builder: (ctx) => AlertDialog(title: Text(title), content: Text(text), actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ακύρωση')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
        ]),
      ) ?? false;

  Widget _field(TextEditingController ctl, String label, {bool hide = false, TextInputType? type, List<String>? auto, int max = 60, VoidCallback? onDone}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: ctl, obscureText: hide, keyboardType: type, autofillHints: auto, maxLength: max, enableSuggestions: !hide, autocorrect: false,
          decoration: InputDecoration(labelText: label, counterText: ''),
          onSubmitted: (_) => onDone?.call(),
        ),
      );

  Widget _two(String a, String b, bool first, ValueChanged<bool> set) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: Text(a), selected: first, onSelected: (_) => set(true)),
          ChoiceChip(label: Text(b), selected: !first, onSelected: (_) => set(false)),
        ]),
      );

  Widget _message(Hf c) => msg == null ? const SizedBox() : Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(msg!, style: TextStyle(color: cloud.waitsForEmail ? c.ink : c.exp, fontWeight: FontWeight.w700)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([cloud, widget.app.sync]),
        builder: (context, _) {
          final c = context.hf;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!cloud.signedIn || !cloud.loaded) _loading(c)
            else if (cloud.familyId == null) _start(c)
            else ...[
              if (widget.app.sync case final sync?) ...[_sync(c, sync), if (sync.on) _activity(c, sync)],
              _members(c), if (cloud.me?.admin ?? false) _invites(c),
            ],
            if (cloud.hasSession) _signedIn(c),
          ]);
        },
      );

  Widget _box(Widget child) => Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child));

  Widget _loading(Hf c) => Panel(
        title: '👪 Οικογένεια',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _message(c),
          Text('Δεν έχουν έρθει ακόμα τα στοιχεία της οικογένειας.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: busy ? null : () => _do(cloud.refresh), child: Text(busy ? 'Λίγο ακόμα…' : 'Δοκιμή ξανά')),
        ]),
      );

  // ---------- νέα οικογένεια ή κωδικός ----------
  Widget _start(Hf c) {
    void go() {
      if (myName.text.trim().isEmpty) { setState(() => msg = 'Γράψτε το όνομά σας.'); return; }
      if ((joining ? code : family).text.trim().isEmpty) { setState(() => msg = joining ? 'Γράψτε τον κωδικό πρόσκλησης.' : 'Γράψτε ένα όνομα για την οικογένεια.'); return; }
      _do(() => joining ? cloud.join(code.text, myName.text) : cloud.createFamily(family.text, myName.text));
    }
    return Panel(
      title: '👪 Οικογένεια',
      child: _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _two('Νέα οικογένεια', 'Έχω κωδικό πρόσκλησης', !joining, (v) => setState(() { joining = !v; msg = null; })),
        Text(joining ? 'Τον κωδικό τον δίνει ο διαχειριστής της οικογένειας.' : 'Θα είστε ο διαχειριστής: βλέπετε όλα, προσκαλείτε μέλη και ορίζετε τι βλέπει το καθένα.', style: TextStyle(color: c.ink3)),
        const SizedBox(height: 12),
        _field(myName, 'Το όνομά σας', max: 40),
        if (joining) _field(code, 'Κωδικός πρόσκλησης', max: 20, onDone: go) else _field(family, 'Όνομα οικογένειας', onDone: go),
        _message(c),
        FilledButton(onPressed: busy ? null : go, child: Text(busy ? 'Λίγο ακόμα…' : joining ? 'Είσοδος στην οικογένεια' : 'Δημιουργία οικογένειας')),
      ])),
    );
  }

  // ---------- συγχρονισμός ----------
  String _count(int n) => n == 1 ? '1 κίνηση' : '$n κινήσεις';

  Future<void> _startSync(Sync sync) => _do(() async {
        final List<CloudRecord> rows;
        try { rows = await sync.look(); } catch (e) { return cloudError(e); }
        if (!mounted) return null;
        final mine = _count(widget.app.db!.transactions.length);
        if (rows.any((r) => !r.deleted)) {
          if (await _ask('Τα οικονομικά της οικογένειας', 'Σε αυτή τη συσκευή θα φαίνονται πια τα οικονομικά της οικογένειας.\n\nΌσα έχει τώρα η συσκευή ($mine) δεν ανεβαίνουν. Μένουν σε αντίγραφο και μπορείτε να τα ξαναφέρετε.', 'Συνέχεια')) await sync.startFrom(rows);
        } else if (!(cloud.me?.admin ?? false)) {
          return 'Ο διαχειριστής δεν έχει ξεκινήσει ακόμα τον συγχρονισμό. Ξαναδοκιμάστε μόλις τον ξεκινήσει.';
        } else if (await _ask('Ανέβασμα στην οικογένεια', 'Τα οικονομικά αυτής της συσκευής ($mine) θα γίνουν τα κοινά της οικογένειας. Θα αποθηκευτούν και στον διακομιστή, και κάθε μέλος θα βλέπει όσα ορίζετε.\n\nΤα συνημμένα αρχεία μένουν μόνο σε αυτή τη συσκευή.', 'Ανέβασμα')) {
          await sync.startUpload();
        }
        return null;
      });

  Future<void> _stopSync(Sync sync) async {
    final r = await showDialog<int>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => AlertDialog(
        title: const Text('Διακοπή σε αυτή τη συσκευή'),
        content: Text('Οι άλλες συσκευές συνεχίζουν κανονικά.${sync.waiting > 0 ? ' Όσες αλλαγές δεν έχουν σταλεί ακόμα θα μείνουν μόνο εδώ.' : ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ακύρωση')),
          if (sync.hasBefore) OutlinedButton(onPressed: () => Navigator.pop(ctx, 1), child: const Text('Διακοπή και επαναφορά όσων είχε πριν')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('Διακοπή')),
        ],
      ),
    );
    if (r == 0) sync.stop();
    if (r == 1) await _do(sync.stopAndRestore);
  }

  Widget _sync(Hf c, Sync sync) {
    final n = sync.status == SyncStatus.ok ? 0 : sync.waiting, t = sync.lastOk;
    final waits = n == 0 ? '' : n == 1 ? ' Μία αλλαγή περιμένει να σταλεί.' : ' $n αλλαγές περιμένουν να σταλούν.';
    final text = switch (sync.status) {
      SyncStatus.off => 'Ξεκινήστε τον για να φαίνονται τα ίδια οικονομικά σε όλες τις συσκευές της οικογένειας.',
      SyncStatus.ok => 'Όλα είναι ενημερωμένα${t == null ? '' : ' (${pad(t.hour)}:${pad(t.minute)})'}.',
      SyncStatus.working => 'Γίνεται συγχρονισμός…',
      SyncStatus.offline => 'Δεν υπάρχει ίντερνετ. Συνεχίστε κανονικά, θα συγχρονιστεί μόνο του.$waits',
      SyncStatus.error => 'Δεν ολοκληρώθηκε. Θα ξαναδοκιμάσει μόνο του.$waits',
      SyncStatus.signedOut => 'Η συσκευή συγχρονιζόταν με άλλον λογαριασμό. Διακόψτε τον συγχρονισμό για να ξεκινήσετε με αυτόν.',
      SyncStatus.manyDeletes => 'Από αυτή τη συσκευή λείπουν ${sync.deletes} εγγραφές. Να σβηστούν για όλη την οικογένεια;',
    };
    return Panel(
      title: 'Συγχρονισμός',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: TextStyle(color: sync.status == SyncStatus.manyDeletes ? c.exp : c.ink3)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!sync.on) FilledButton(onPressed: busy ? null : () => _startSync(sync), child: Text(busy ? 'Λίγο ακόμα…' : 'Έναρξη σε αυτή τη συσκευή'))
          else if (sync.status == SyncStatus.manyDeletes) ...[
            FilledButton(onPressed: busy ? null : () => _do(() async { await sync.undoDeletes(); return null; }), child: const Text('Όχι, να ξανάρθουν')),
            OutlinedButton(onPressed: busy ? null : () => _do(() async { await sync.confirmDeletes(); return null; }), child: const Text('Ναι, να σβηστούν')),
          ] else ...[
            if (sync.status != SyncStatus.signedOut) OutlinedButton(onPressed: busy ? null : () => _do(() async { await sync.now(); return null; }), child: const Text('Συγχρονισμός τώρα')),
            TextButton(onPressed: busy ? null : () => _stopSync(sync), child: const Text('Διακοπή σε αυτή τη συσκευή')),
          ],
        ]),
      ]),
    );
  }

  // ---------- δραστηριότητα ----------
  Widget _activity(Hf c, Sync sync) => Panel(
        title: 'Δραστηριότητα',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Τι πρόσθεσε, άλλαξε ή διέγραψε το κάθε μέλος. Είναι και στο μενού.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => widget.app.go(activityPage.key), child: Text(sync.news.isEmpty ? 'Άνοιγμα' : 'Άνοιγμα (${sync.news.length} νέα)')),
        ]),
      );

  // ---------- πρόσωπα: με λογαριασμό και χωρίς ----------
  AppState get app => widget.app;

  /// Με ποιο όνομα φαίνεται το μέλος στις κινήσεις
  Future<void> _pickName(Member m) async {
    final now = app.memberPersons[m.userId];
    final v = await showDialog<String>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => SimpleDialog(title: Text('Ποιος είναι στις κινήσεις ο λογαριασμός «${m.name}»;'), children: [
        for (final p in {m.name, ...app.savedPersons})
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, p), child: Text(p, style: TextStyle(fontSize: 17, fontWeight: p == now ? FontWeight.w800 : FontWeight.w500))),
      ]),
    );
    if (v == null) return;
    app.db!.settings['memberPersons'] = {...(app.db!.settings['memberPersons'] as Map?) ?? const {}, m.userId: v};
    app.changed();
    // με αυτό το όνομα ξεχωρίζει η βάση ποιες κινήσεις το αφορούν
    if (!m.admin && (m.accounts.isNotEmpty || m.person.isNotEmpty)) await _do(() => cloud.setAccounts(m, m.accounts, v));
    if (mounted) setState(() {});
  }

  /// Τι βλέπει το μέλος, με ονόματα λογαριασμών
  String _seesText(Member m) {
    if (m.full || m.accounts.isEmpty) return _sees(m.seesAll);
    final db = app.db!, l = [for (final id in m.accounts) if (db.accById(id) case final a?) db.accLabel(a)];
    return 'Βλέπει μόνο ό,τι το αφορά${l.isEmpty ? '' : ', και στους λογαριασμούς: ${l.join(', ')}'}';
  }

  Future<void> _pickAccounts(Member m) async {
    final db = app.db!, sel = {...m.accounts}, name = app.memberPersons[m.userId] ?? m.name;
    final list = db.openAccounts;
    final ok = await showDialog<bool>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Ποιους λογαριασμούς βλέπει: ${m.name}'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Σε όσους διαλέξετε βλέπει μόνο τις κινήσεις που έχουν στο «Ποιος» το όνομα «$name» και τα λεφτά που του βάζετε. '
                    'Δεν βλέπει το υπόλοιπο, ούτε ότι υπάρχουν οι άλλοι λογαριασμοί.'),
                const SizedBox(height: 10),
                if (list.isEmpty) const Text('Δεν υπάρχουν λογαριασμοί σε αυτή τη συσκευή.'),
                for (final a in list)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
                    title: Text(db.accLabel(a)),
                    value: sel.contains(a['id']),
                    onChanged: (v) => set(() { if (v!) { sel.add(strOf(a['id'])); } else { sel.remove(a['id']); } }),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ακύρωση')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Αποθήκευση')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _do(() async {
      final err = await cloud.setAccounts(m, sel.toList()..sort(), name);
      return err ?? (m.seesAll ? await cloud.setSeesAll(m, false) : null);
    });
  }

  Future<void> _removeMember(Member m) async {
    if (!await _ask('Αφαίρεση μέλους', 'Ο λογαριασμός «${m.name}» δεν θα βλέπει πια την οικογένεια. Όσα έχει περάσει μένουν, και το όνομα μένει στα πρόσωπα χωρίς λογαριασμό.', 'Αφαίρεση')) return;
    final name = app.memberPersons[m.userId] ?? m.name;
    if (!await _do(() => cloud.remove(m)) || app.savedPersons.contains(name)) return;
    app.savePersons([...app.savedPersons, name]);
  }

  Widget _members(Hf c) {
    final iAmAdmin = cloud.me?.admin ?? false, names = app.memberPersons;
    final others = [for (final p in app.savedPersons) if (!names.containsValue(p)) p];
    return Panel(
      title: '👪 ${cloud.familyName}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(iAmAdmin ? 'Κάθε μέλος περνάει τα δικά του έσοδα και έξοδα. Εσείς μπορείτε να διαλέξετε και άλλον στο «Ποιος».' : 'Ό,τι περνάτε γράφεται στο όνομά σας. Άλλο όνομα στο «Ποιος» βάζει μόνο ο διαχειριστής.', style: TextStyle(color: c.ink3)),
        const SizedBox(height: 8),
        _message(c),
        for (final m in cloud.members)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.userId == cloud.userId ? '${m.name} (εσείς)' : m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${m.admin ? 'Διαχειριστής' : iAmAdmin ? _seesText(m) : _sees(m.seesAll)}${names[m.userId] == m.name ? '' : ' · στις κινήσεις: ${names[m.userId]}'}', style: TextStyle(color: c.ink3)),
              ])),
              if (iAmAdmin && (!m.admin || app.savedPersons.isNotEmpty))
                PopupMenuButton<String>(
                  tooltip: 'Επιλογές για ${m.name}',
                  enabled: !busy,
                  onSelected: (v) => switch (v) {
                    'name' => _pickName(m),
                    'accounts' => _pickAccounts(m),
                    'remove' => _removeMember(m),
                    _ => _do(() => cloud.setSeesAll(m, v == 'all')),
                  },
                  itemBuilder: (_) => [
                    if (!m.admin) ...[
                      for (final all in [true, false]) CheckedPopupMenuItem(value: all ? 'all' : 'own', checked: m.seesAll == all, child: Text(_sees(all))),
                      const PopupMenuItem(value: 'accounts', child: Text('Λογαριασμοί που βλέπει…')),
                      const PopupMenuDivider(),
                    ],
                    if (app.savedPersons.isNotEmpty) const PopupMenuItem(value: 'name', child: Text('Όνομα στις κινήσεις…')),
                    if (!m.admin) const PopupMenuItem(value: 'remove', child: Text('Αφαίρεση από την οικογένεια')),
                  ],
                ),
            ]),
          ),
        if (iAmAdmin || others.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Χωρίς λογαριασμό', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Π.χ. παιδιά ή παππούδες, για έσοδα και έξοδα που τους αφορούν.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 8),
          PersonsList(app: app, canEdit: iAmAdmin),
        ],
      ]),
    );
  }

  // ---------- προσκλήσεις ----------
  Widget _invites(Hf c) => Panel(
        title: 'Πρόσκληση',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Φτιάξτε έναν κωδικό και στείλτε τον στο μέλος που θέλετε. Ισχύει για ένα άτομο και για 7 μέρες.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 12),
          _two(_sees(false), _sees(true), !inviteAll, (v) => setState(() => inviteAll = !v)),
          FilledButton(
            onPressed: busy ? null : () => _do(() async {
              final r = await cloud.invite(seesAll: inviteAll);
              lastCode = r.code ?? lastCode;
              return r.error;
            }),
            child: const Text('Νέος κωδικός'),
          ),
          if (lastCode != null) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SelectableText(lastCode!, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 2)),
              OutlinedButton(onPressed: () { Clipboard.setData(ClipboardData(text: lastCode!)); widget.app.toast('Ο κωδικός αντιγράφηκε.'); }, child: const Text('Αντιγραφή')),
            ]),
            Text('Στείλτε τον τώρα, δεν θα ξαναφανεί.', style: TextStyle(color: c.ink3)),
          ],
          for (final i in cloud.invites)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                Expanded(child: Text('Ανοιχτή ως ${i.expires.day}/${i.expires.month} · ${_sees(i.seesAll)}')),
                TextButton(onPressed: busy ? null : () => _do(() async { lastCode = null; return cloud.cancelInvite(i); }), child: const Text('Ακύρωση')),
              ]),
            ),
        ]),
      );

  // ---------- ο λογαριασμός μου ----------
  Widget _signedIn(Hf c) {
    final me = cloud.me;
    return Panel(
      child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Συνδεδεμένος λογαριασμός: ${cloud.email ?? ''}', style: TextStyle(color: c.ink3)),
        OutlinedButton(onPressed: busy ? null : () => _do(cloud.signOut), child: const Text('Αποσύνδεση')),
        if (me != null && !me.admin)
          TextButton(
            onPressed: busy ? null : () async {
              if (await _ask('Αποχώρηση', 'Δεν θα βλέπετε πια την οικογένεια. Όσα έχετε περάσει μένουν σε αυτήν.', 'Αποχώρηση')) await _do(() => cloud.remove(me));
            },
            child: const Text('Αποχώρηση από την οικογένεια'),
          ),
      ]),
    );
  }
}
