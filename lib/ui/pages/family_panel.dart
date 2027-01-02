// NIKOnomy · Ρυθμίσεις → Ομάδα: λογαριασμός, μέλη, προσκλήσεις
import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cloud.dart';
import '../../app/state.dart';
import '../../app/sync.dart';
import '../../core/credentials.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/phase4.dart';
import '../../data/storage.dart';
import '../../data/tx.dart';
import '../exports.dart';
import '../persons_list.dart';
import '../theme.dart';
import '../widgets.dart';

String _sees(bool all) => all ? 'Βλέπει όλα' : 'Βλέπει μόνο όσα περνάει';

/// «Μέλη», σε όποιον χρησιμοποιεί την εφαρμογή χωρίς λογαριασμό
class NoAccountPanel extends StatelessWidget {
  const NoAccountPanel({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) => Panel(
        title: '👤 Λογαριασμός',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Με λογαριασμό βλέπετε τα ίδια στοιχεία σε όλες τις συσκευές σας και προσκαλείτε και άλλους. Είναι προαιρετικός: χωρίς αυτόν, τα στοιχεία μένουν μόνο σε αυτή τη συσκευή.', style: TextStyle(color: context.hf.ink3)),
          const SizedBox(height: 12),
          FilledButton(onPressed: app.openAccounts, child: const Text('Σύνδεση ή εγγραφή')),
        ]),
      );
}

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

  /// Παράθυρο για νέο όνομα. null: δεν άλλαξε κάτι
  Future<String?> _newName(String title, String now, int max, {String? note, String? Function(String)? check}) async {
    final v = await showDialog<String>(context: context, animationStyle: motionStyle(context), builder: (_) => _NameDialog(title: title, now: now, max: max, note: note, check: check));
    return v == null || v == now ? null : v;
  }

  Future<void> _renameFamily() async {
    final v = await _newName('Όνομα ομάδας', cloud.familyName ?? '', 60);
    if (v != null && await _do(() => cloud.renameFamily(v))) app.toast('Το όνομα άλλαξε.');
  }

  Future<void> _renameMember(Member m) async {
    final v = await _newName(m.userId == cloud.userId ? 'Το όνομά σας' : 'Όνομα μέλους', m.name, 40, note: 'Αλλάζει και στις κινήσεις που έχουν ήδη αυτό το όνομα.');
    if (v != null && await _do(() => app.renameMember(m, v))) app.toast('Το όνομα άλλαξε.');
  }

  Widget _field(TextEditingController ctl, String label, {bool hide = false, TextInputType? type, List<String>? auto, int max = 60, String? hint, VoidCallback? onDone}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: ctl, obscureText: hide, keyboardType: type, autofillHints: auto, maxLength: max, enableSuggestions: !hide, autocorrect: false,
          decoration: InputDecoration(labelText: label, hintText: hint, counterText: ''),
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
            else if (cloud.familyId == null) ...[_start(c), PersonsPanel(app: app)]
            else ...[
              if (widget.app.sync case final sync?) ...[_sync(c, sync), if (sync.on) _activity(c, sync)],
              _members(c), if (cloud.me?.admin ?? false) _invites(c),
            ],
            if (cloud.signedIn) _account(c),
            if (cloud.me case final me? when !me.admin) _leave(me),
          ]);
        },
      );

  Widget _box(Widget child) => Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child));

  Widget _loading(Hf c) => Panel(
        title: '👥 Ομάδα',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _message(c),
          Text('Δεν έχουν έρθει ακόμα τα στοιχεία της ομάδας.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: busy ? null : () => _do(cloud.refresh), child: Text(busy ? 'Λίγο ακόμα…' : 'Δοκιμή ξανά')),
        ]),
      );

  // ---------- ο λογαριασμός μου ----------
  Future<void> _rename() async {
    final v = await _newName('Username', cloud.username ?? '', 30, note: 'Συνδέεστε με αυτό ή με το email σας.', check: usernameProblem);
    if (v != null && await _do(() => cloud.setUsername(v))) app.toast('Το username άλλαξε.');
  }

  Future<void> _password() async {
    final ok = await showDialog<bool>(context: context, animationStyle: motionStyle(context), builder: (_) => _PasswordDialog(cloud: cloud));
    if (ok ?? false) app.toast('Ο κωδικός άλλαξε. Οι άλλες συσκευές σας θα ζητήσουν ξανά σύνδεση.');
  }

  Future<void> _startSecond() async {
    if (busy) return;
    setState(() { busy = true; msg = null; });
    final r = await cloud.startSecondStep();
    if (!mounted) return;
    setState(() => busy = false);
    if (r.error != null || r.id == null) { app.toast(r.error ?? 'Κάτι δεν πήγε καλά. Ξαναδοκιμάστε σε λίγο.'); return; }
    final ok = await showDialog<bool>(context: context, animationStyle: motionStyle(context), barrierDismissible: false, builder: (_) => SecondStepDialog(cloud: cloud, id: r.id!, secret: r.key, uri: r.uri));
    if (ok ?? false) app.toast('Το δεύτερο βήμα άνοιξε. Οι άλλες συσκευές σας θα ζητήσουν ξανά σύνδεση, και τον κωδικό από το κινητό.');
  }

  Future<void> _stopSecond() async {
    final ok = await showDialog<bool>(
      context: context, animationStyle: motionStyle(context),
      builder: (_) => _DeleteDialog(
       second: cloud.secondStep,
        title: 'Κλείσιμο του δεύτερου βήματος', ok: 'Κλείσιμο',
        lines: const ['Από εδώ και πέρα η σύνδεση θα ζητάει μόνο τον κωδικό σας.'],
        run: (password, code, _) => cloud.stopSecondStep(password, code),
      ),
    );
    if (ok ?? false) app.toast('Το δεύτερο βήμα έκλεισε.');
  }

  Future<void> _deleteAccount() async {
    final own = app.storage.profile != null, group = cloud.familyId != null;
    await showDialog<bool>(
      context: context, animationStyle: motionStyle(context),
      builder: (_) => _DeleteDialog(
        second: cloud.secondStep,
        title: 'Διαγραφή λογαριασμού',
        lines: [
          'Σβήνονται το email, το username και ο κωδικός σας. <b>Δεν αναιρείται.</b>',
          if (group) 'Όσα έχετε περάσει <b>μένουν στην ομάδα</b>, με το όνομά σας στη «Δραστηριότητα».',
          if (own) 'Σβήνονται και όσα έχει αυτή η συσκευή για τον λογαριασμό σας. Αν θέλετε να τα κρατήσετε, ακυρώστε και πατήστε πρώτα «Αποθήκευση αντιγράφου» (Ρυθμίσεις → Τα δεδομένα μου).',
          if (!own) 'Όσα έχει αυτή η συσκευή μένουν. Για να τα ξανανοίξετε θα χρειαστεί νέος λογαριασμός.${isDesktop ? ' Αντίγραφα σε cloud ή USB μένουν ό,τι κι αν διαλέξετε.' : ''}',
        ],
        wipe: own ? null : 'Να σβηστούν οριστικά και όσα έχει αυτή η συσκευή, με τα αντίγραφα και τα συνημμένα',
        ok: 'Διαγραφή λογαριασμού',
        run: (password, code, wipe) => app.deleteAccount(password, wipe: wipe, code: code),
      ),
    );
  }

  Future<void> _deleteFamily() async {
    final sync = app.sync, name = cloud.familyName ?? '', others = cloud.members.length - 1;
    final here = sync != null && sync.on && sync.status == SyncStatus.ok;
    final done = await showDialog<bool>(
      context: context, animationStyle: motionStyle(context),
      builder: (_) => _DeleteDialog(
        second: cloud.secondStep,
        title: 'Διαγραφή ομάδας',
        lines: [
          'Σβήνονται από τον διακομιστή <b>όλα τα οικονομικά της ομάδας</b>, η «Δραστηριότητα» και οι προσκλήσεις. <b>Δεν αναιρείται.</b>',
          if (others > 0) '${others == 1 ? 'Το άλλο μέλος χάνει' : 'Τα άλλα $others μέλη χάνουν'} την πρόσβαση. Ό,τι έχει ήδη κατέβει στις συσκευές τους μένει εκεί.',
          here
              ? 'Σε αυτή τη συσκευή τα οικονομικά μένουν όπως τα βλέπετε. Για σιγουριά κρατήστε πρώτα και ένα αντίγραφο.'
              : '<b>Προσοχή:</b> αυτή η συσκευή δεν είναι συγχρονισμένη, άρα μπορεί να μην έχει όσα ανέβηκαν. Συγχρονίστε πρώτα, αν θέλετε να τα κρατήσετε.',
        ],
        copy: () => exportCopy(app),
        name: name,
        ok: 'Διαγραφή ομάδας',
        run: (password, code, _) async {
          final err = await cloud.deleteFamily(password, code: code);
          if (err == null) app.sync?.stop();
          return err;
        },
      ),
    );
    if (done ?? false) app.toast('Η ομάδα διαγράφηκε.');
  }

  Widget _account(Hf c) => Panel(
        title: 'Ο λογαριασμός μου',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (cloud.username case final u?) Text('Username: $u', style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('Email: ${cloud.email ?? ''}', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: busy ? null : _rename, child: const Text('Αλλαγή username')),
            OutlinedButton(onPressed: busy ? null : _password, child: const Text('Αλλαγή κωδικού')),
          ]),
          const SizedBox(height: 14),
          Text(cloud.secondStep ? '🔐 Το δεύτερο βήμα στη σύνδεση είναι ανοιχτό' : 'Δεύτερο βήμα στη σύνδεση', style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('Εκτός από τον κωδικό, ζητιέται και ένας 6ψήφιος από το κινητό σας. Όποιος μάθει τον κωδικό σας, δεν μπαίνει.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: busy ? null : cloud.secondStep ? _stopSecond : _startSecond, child: Text(cloud.secondStep ? 'Κλείσιμο…' : 'Άνοιγμα…')),
          const SizedBox(height: 14),
          if (cloud.me?.admin ?? false) ...[
            TextButton(onPressed: busy ? null : _deleteFamily, style: TextButton.styleFrom(foregroundColor: c.exp), child: const Text('Διαγραφή ομάδας και όλων των δεδομένων…')),
            Text('Για να διαγράψετε και τον λογαριασμό σας, διαγράψτε πρώτα την ομάδα.', style: TextStyle(color: c.ink3)),
          ] else if (cloud.loaded)
            TextButton(onPressed: busy ? null : _deleteAccount, style: TextButton.styleFrom(foregroundColor: c.exp), child: const Text('Διαγραφή λογαριασμού…')),
        ]),
      );

  // ---------- νέα ομάδα ή κωδικός ----------
  Widget _start(Hf c) {
    void go() {
      if (myName.text.trim().isEmpty) { setState(() => msg = 'Γράψτε το όνομά σας.'); return; }
      if ((joining ? code : family).text.trim().isEmpty) { setState(() => msg = joining ? 'Γράψτε τον κωδικό πρόσκλησης.' : 'Γράψτε ένα όνομα για την ομάδα.'); return; }
      _do(() => joining ? cloud.join(code.text, myName.text) : cloud.createFamily(family.text, myName.text));
    }
    return Panel(
      title: '👥 Ομάδα',
      child: _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _two('Νέα ομάδα', 'Έχω κωδικό πρόσκλησης', !joining, (v) => setState(() { joining = !v; msg = null; })),
        Text(joining ? 'Τον κωδικό τον δίνει ο διαχειριστής της ομάδας.' : 'Θα είστε ο διαχειριστής: βλέπετε όλα, προσκαλείτε μέλη και ορίζετε τι βλέπει το καθένα.', style: TextStyle(color: c.ink3)),
        const SizedBox(height: 12),
        _field(myName, 'Το όνομά σας', max: 40),
        if (joining) _field(code, 'Κωδικός πρόσκλησης', max: 20, onDone: go) else _field(family, 'Όνομα ομάδας', hint: 'π.χ. Οικογένεια Παπαδοπούλου, Συγκάτοικοι', onDone: go),
        _message(c),
        FilledButton(onPressed: busy ? null : go, child: Text(busy ? 'Λίγο ακόμα…' : joining ? 'Είσοδος στην ομάδα' : 'Δημιουργία ομάδας')),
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
          if (await _ask('Τα οικονομικά της ομάδας', 'Σε αυτή τη συσκευή θα φαίνονται πια τα οικονομικά της ομάδας.\n\nΌσα έχει τώρα η συσκευή ($mine) δεν ανεβαίνουν. Μένουν σε αντίγραφο και μπορείτε να τα ξαναφέρετε.', 'Συνέχεια')) await sync.startFrom(rows);
        } else if (!(cloud.me?.admin ?? false)) {
          return 'Ο διαχειριστής δεν έχει ξεκινήσει ακόμα τον συγχρονισμό. Ξαναδοκιμάστε μόλις τον ξεκινήσει.';
        } else if (await _ask('Ανέβασμα στην ομάδα', 'Τα οικονομικά αυτής της συσκευής ($mine) θα γίνουν τα κοινά της ομάδας. Θα αποθηκευτούν και στον διακομιστή, και κάθε μέλος θα βλέπει όσα ορίζετε.\n\nΤα συνημμένα αρχεία μένουν μόνο σε αυτή τη συσκευή.', 'Ανέβασμα')) {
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
      SyncStatus.off when sync.startsAlone => 'Ξεκινάει μόνος του, μόλις ο διαχειριστής ανεβάσει τα οικονομικά της ομάδας. Δεν χρειάζεται να πατήσετε κάτι.',
      SyncStatus.off when !(cloud.me?.admin ?? false) => 'Αυτή η συσκευή έχει ήδη στοιχεία ή τον σταματήσατε, γι’ αυτό δεν ξεκινάει μόνος του. Με την «Έναρξη» θα δείτε πρώτα τι θα γίνει με όσα έχει.',
      SyncStatus.off => 'Ξεκινήστε τον για να φαίνονται τα ίδια οικονομικά σε όλες τις συσκευές της ομάδας.',
      SyncStatus.ok => 'Όλα είναι ενημερωμένα${t == null ? '' : ' (${pad(t.hour)}:${pad(t.minute)})'}.',
      SyncStatus.working => 'Γίνεται συγχρονισμός…',
      SyncStatus.offline => 'Δεν υπάρχει ίντερνετ. Συνεχίστε κανονικά, θα συγχρονιστεί μόνο του.$waits',
      SyncStatus.error => 'Δεν ολοκληρώθηκε. Θα ξαναδοκιμάσει μόνο του.$waits',
      SyncStatus.signedOut => 'Η συσκευή συγχρονιζόταν με άλλον λογαριασμό. Διακόψτε τον συγχρονισμό για να ξεκινήσετε με αυτόν.',
      SyncStatus.manyDeletes => 'Από αυτή τη συσκευή λείπουν ${sync.deletes} εγγραφές. Να σβηστούν για όλη την ομάδα;',
    };
    return Panel(
      title: 'Συγχρονισμός',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: TextStyle(color: sync.status == SyncStatus.manyDeletes ? c.exp : c.ink3)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (sync.startsAlone) const SizedBox()
          else if (!sync.on) FilledButton(onPressed: busy ? null : () => _startSync(sync), child: Text(busy ? 'Λίγο ακόμα…' : 'Έναρξη σε αυτή τη συσκευή'))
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
    if (!m.admin && (m.accounts.isNotEmpty || m.items.isNotEmpty || m.person.isNotEmpty)) await _do(() => cloud.setView(m, accounts: m.accounts, items: m.items, person: v));
    if (mounted) setState(() {});
  }

  /// Τι βλέπει το μέλος, με ονόματα λογαριασμών
  /// Όσα μπορεί να ανοίξει ο admin σε ένα μέλος που δεν βλέπει όλα: ενότητα → (κλειδί, όνομα). Κλειδί χωρίς «/»: λογαριασμός.
  List<(String, String, List<(String, String)>)> _openable() {
    final db = app.db!;
    List<(String, String)> of(String section, Iterable<J> l, String Function(J) name) => [for (final x in l) ('$section/${Uri.encodeComponent(strOf(x['id']))}', name(x))];
    String two(dynamic a, dynamic b) => [strOf(a), strOf(b)].where((x) => x.isNotEmpty).join(' · ');
    final field = listOf(db.field['waterings']).isNotEmpty || listOf(db.field['payments']).isNotEmpty;
    return [
      ('💰', 'Λογαριασμοί', [for (final a in db.openAccounts) (strOf(a['id']), db.accLabel(a))]),
      ('🔑', 'Ενοίκια', of('tenants', db.tenants, (t) => two(t['name'], t['property']))),
      ('🤝', 'Οφειλές', of('people', db.people, (p) => strOf(p['name']))),
      ('🏛️', 'Εφορία', of('taxes', db.taxes, (t) => two(t['name'], t['person']))),
      ('🚗', 'Αυτοκίνητα', of('cars', db.cars, (x) => strOf(x['name']))),
      ('🌱', 'Χωράφι', [if (field) ('field/-', 'Ποτίσματα και πληρωμές')]),
      ('🔁', 'Πάγια', of('recurring', db.recurring, (r) => two(db.catName(r['categoryId']), r['note']))),
      ('🛡️', 'Ασφάλειες και τέλη', of('policies', db.policies, (p) => two(p['name'], p['what']))),
    ];
  }

  String _seesText(Member m) {
    if (m.full) return _sees(true);
    final sel = {...m.accounts, ...m.items};
    final l = [for (final (_, name, xs) in _openable()) if (xs.where((x) => sel.contains(x.$1)).toList() case final on when on.isNotEmpty) '$name (${on.map((x) => x.$2).join(', ')})'];
    return l.isEmpty ? _sees(false) : 'Βλέπει τα δικά του, και από: ${l.join(' · ')}';
  }

  Future<void> _pickView(Member m) async {
    final sel = {...m.accounts, ...m.items}, name = app.memberPersons[m.userId] ?? m.name;
    final groups = [for (final g in _openable()) if (g.$3.isNotEmpty) g];
    final ok = await showDialog<bool>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Τι βλέπει: ${m.name}'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Βλέπει πάντα όσα έχει περάσει. Για τα υπόλοιπα, βάλτε τικ σε όσα θέλετε. Ό,τι δεν έχει τικ, δεν ξέρει ότι υπάρχει.'),
                const SizedBox(height: 6),
                if (groups.isEmpty) const Text('Δεν υπάρχει ακόμα κάτι να διαλέξετε σε αυτή τη συσκευή.'),
                for (final (icon, label, xs) in groups)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero, expandedCrossAxisAlignment: CrossAxisAlignment.stretch, childrenPadding: const EdgeInsets.only(left: 8, bottom: 8), shape: const Border(), collapsedShape: const Border(),
                    initiallyExpanded: xs.any((x) => sel.contains(x.$1)),
                    title: GText('$icon $label', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(switch (xs.where((x) => sel.contains(x.$1)).length) { 0 => 'κανένα', final n => '$n από ${xs.length}' }),
                    children: [
                      Text(switch (label) {
                        'Λογαριασμοί' => 'Μόνο κινήσεις με το όνομα «$name» στο «Ποιος» και λεφτά που του βάζετε. Ποτέ το υπόλοιπο.',
                        'Ενοίκια' => 'Βλέπει ενοίκιο, πληρωμές και οφειλή, και περνάει πότε πλήρωσε ο ενοικιαστής.',
                        'Οφειλές' => 'Βλέπει το ποσό και περνάει πληρωμές και εισπράξεις.',
                        'Εφορία' => 'Βλέπει τις δόσεις και σημειώνει ποια πληρώθηκε.',
                        'Αυτοκίνητα' => 'Βλέπει χιλιόμετρα και σέρβις, και περνάει νέα.',
                        'Χωράφι' => 'Βλέπει ποτίσματα και πληρωμές, και περνάει νέα.',
                        _ => 'Μόνο τα βλέπει, δεν αλλάζει τίποτα.',
                      }, style: TextStyle(color: ctx.hf.ink3, fontSize: 14)),
                      for (final (k, text) in xs)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
                          title: Text(text),
                          value: sel.contains(k),
                          onChanged: (v) => set(() { if (v!) { sel.add(k); } else { sel.remove(k); } }),
                        ),
                    ],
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
    if (ok != true || groups.isEmpty) return;
    // όσα σβήστηκαν στο μεταξύ δεν τα κρατάμε
    final live = {for (final g in groups) for (final x in g.$3) x.$1};
    final keep = (sel.where(live.contains).toList()..sort());
    await _do(() async {
      final err = await cloud.setView(m, accounts: [for (final k in keep) if (!k.contains('/')) k], items: [for (final k in keep) if (k.contains('/')) k], person: name);
      return err ?? (m.seesAll ? await cloud.setSeesAll(m, false) : null);
    });
  }

  Future<void> _removeMember(Member m) async {
    if (!await _ask('Αφαίρεση μέλους', 'Ο λογαριασμός «${m.name}» δεν θα βλέπει πια την ομάδα. Όσα έχει περάσει μένουν, και το όνομα μένει στα πρόσωπα χωρίς λογαριασμό.', 'Αφαίρεση')) return;
    final name = app.memberPersons[m.userId] ?? m.name;
    if (!await _do(() => cloud.remove(m)) || app.savedPersons.contains(name)) return;
    app.savePersons([...app.savedPersons, name]);
  }

  Widget _members(Hf c) {
    final iAmAdmin = cloud.me?.admin ?? false, names = app.memberPersons;
    final others = [for (final p in app.savedPersons) if (!names.containsValue(p)) p];
    return Panel(
      title: '👥 ${cloud.familyName}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(iAmAdmin ? 'Κάθε μέλος περνάει τα δικά του έσοδα και έξοδα. Εσείς μπορείτε να διαλέξετε και άλλον στο «Ποιος».' : 'Ό,τι περνάτε γράφεται στο όνομά σας. Άλλο όνομα στο «Ποιος» βάζει μόνο ο διαχειριστής. Αν το όνομά σας είναι λάθος, το αλλάζει εκείνος.', style: TextStyle(color: c.ink3)),
        if (iAmAdmin) Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: busy ? null : _renameFamily, icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Αλλαγή ονόματος ομάδας'))),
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
              if (iAmAdmin)
                PopupMenuButton<String>(
                  tooltip: 'Επιλογές για ${m.name}',
                  enabled: !busy,
                  onSelected: (v) => switch (v) {
                    'rename' => _renameMember(m),
                    'name' => _pickName(m),
                    'view' => _pickView(m),
                    'remove' => _removeMember(m),
                    _ => _do(() => cloud.setSeesAll(m, v == 'all')),
                  },
                  itemBuilder: (_) => [
                    if (!m.admin) ...[
                      for (final all in [true, false]) CheckedPopupMenuItem(value: all ? 'all' : 'own', checked: m.seesAll == all, child: Text(_sees(all))),
                      const PopupMenuItem(value: 'view', child: Text('Τι βλέπει…')),
                      const PopupMenuDivider(),
                    ],
                    const PopupMenuItem(value: 'rename', child: Text('Αλλαγή ονόματος…')),
                    if (app.savedPersons.isNotEmpty) const PopupMenuItem(value: 'name', child: Text('Όνομα στις κινήσεις…')),
                    if (!m.admin) const PopupMenuItem(value: 'remove', child: Text('Αφαίρεση από την ομάδα')),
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

  Widget _leave(Member me) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: busy ? null : () async {
            if (await _ask('Αποχώρηση', 'Δεν θα βλέπετε πια την ομάδα. Όσα έχετε περάσει μένουν σε αυτήν.', 'Αποχώρηση')) await _do(() => cloud.remove(me));
          },
          child: const Text('Αποχώρηση από την ομάδα'),
        ),
      );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.now, required this.max, this.note, this.check});
  final String title, now;
  final int max;
  final String? note;
  final String? Function(String)? check;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final name = TextEditingController(text: widget.now);
  @override
  void dispose() { name.dispose(); super.dispose(); }
  String? error;
  void _ok() {
    final v = name.text.trim(), e = widget.check?.call(v);
    if (e != null) { setState(() => error = e); return; }
    if (v.isNotEmpty) Navigator.pop(context, v);
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: name, autofocus: true, maxLength: widget.max, decoration: InputDecoration(labelText: widget.check == null ? 'Όνομα' : 'Username', counterText: '', errorText: error, errorMaxLines: 4), onSubmitted: (_) => _ok()),
          if (widget.note case final n?) Padding(padding: const EdgeInsets.only(top: 10), child: Text(n, style: TextStyle(color: context.hf.ink3))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Ακύρωση')),
          FilledButton(onPressed: _ok, child: const Text('Αποθήκευση')),
        ],
      );
}

const _codeMissing = 'Γράψτε και τα 6 ψηφία από το κινητό σας.';

class _CodeField extends StatelessWidget {
  const _CodeField(this.code, this.onDone);
  final TextEditingController code;
  final VoidCallback onDone;
  @override
  Widget build(BuildContext context) => TextField(
        controller: code, keyboardType: TextInputType.number, autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        decoration: const InputDecoration(labelText: 'Κωδικός από το κινητό'), onSubmitted: (_) => onDone(),
      );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.cloud});
  final Cloud cloud;
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final now = TextEditingController(), next = TextEditingController(), again = TextEditingController(), code = TextEditingController();
  late final second = widget.cloud.secondStep;
  bool busy = false;
  String? error;
  @override
  void dispose() { for (final c in [now, next, again, code]) { c.dispose(); } super.dispose(); }

  Future<void> _ok() async {
    if (busy) return;
    final e = now.text.isEmpty ? 'Γράψτε τον τωρινό κωδικό.' : newPasswordProblem(next.text) ?? (next.text != again.text ? 'Οι δύο κωδικοί δεν είναι ίδιοι.' : second && code.text.length != 6 ? _codeMissing : null);
    if (e != null) { setState(() => error = e); return; }
    setState(() { busy = true; error = null; });
    final r = await widget.cloud.changePassword(now.text, next.text, code: code.text);
    if (!mounted) return;
    if (r == null) { Navigator.pop(context, true); return; }
    setState(() { busy = false; error = r; });
  }

  Widget _field(TextEditingController ctl, String label, String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: ctl, obscureText: true, enableSuggestions: false, autocorrect: false, maxLength: 72, autofillHints: [hint],
          decoration: InputDecoration(labelText: label, counterText: ''),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Αλλαγή κωδικού'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 6),
            _field(now, 'Τωρινός κωδικός', AutofillHints.password),
            _field(next, 'Νέος κωδικός', AutofillHints.newPassword),
            _field(again, 'Επανάληψη νέου κωδικού', AutofillHints.newPassword),
            if (second) Padding(padding: const EdgeInsets.only(bottom: 10), child: _CodeField(code, _ok)),
            Text(error ?? passwordHint, style: TextStyle(color: error == null ? context.hf.ink3 : context.hf.exp)),
          ]),
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Ακύρωση')),
          FilledButton(onPressed: busy ? null : _ok, child: Text(busy ? 'Λίγο ακόμα…' : 'Αποθήκευση')),
        ],
      );
}

/// Διαγραφή που δεν αναιρείται: εξήγηση, κωδικός και, για την ομάδα, το όνομά της
class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.title, required this.lines, required this.ok, required this.run, required this.second, this.name, this.wipe, this.copy});
  final String title, ok;
  final List<String> lines;
  final String? name, wipe;
  final VoidCallback? copy;
  final bool second;
  final Future<String?> Function(String password, String code, bool wipe) run;
  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final password = TextEditingController(), name = TextEditingController(), code = TextEditingController();
  bool busy = false, wipe = false;
  String? error;
  @override
  void dispose() { password.dispose(); name.dispose(); code.dispose(); super.dispose(); }

  Future<void> _ok() async {
    if (busy) return;
    final e = widget.name != null && name.text.trim() != widget.name!.trim() ? 'Γράψτε το όνομα της ομάδας όπως φαίνεται.' : password.text.isEmpty ? 'Γράψτε τον κωδικό σας.' : widget.second && code.text.length != 6 ? _codeMissing : null;
    if (e != null) { setState(() => error = e); return; }
    setState(() { busy = true; error = null; });
    final r = await widget.run(password.text, code.text, wipe);
    if (!mounted) return;
    if (r == null) { Navigator.pop(context, true); return; }
    setState(() { busy = false; error = r; });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final l in widget.lines) Padding(padding: const EdgeInsets.only(bottom: 10), child: BoldText(l)),
              if (widget.copy case final copy?) Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: busy ? null : copy, child: const GText('💾 Αποθήκευση αντιγράφου…'))),
              if (widget.wipe case final text?)
                CheckboxListTile(
                  value: wipe, onChanged: busy ? null : (v) => setState(() => wipe = v ?? false), contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading, title: Text(text),
                ),
              const SizedBox(height: 10),
              if (widget.name case final n?)
                Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(controller: name, autocorrect: false, decoration: InputDecoration(labelText: 'Γράψτε το όνομα της ομάδας', hintText: n))),
              TextField(
                controller: password, obscureText: true, enableSuggestions: false, autocorrect: false, maxLength: 72, autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Ο κωδικός σας', counterText: ''), onSubmitted: widget.second ? null : (_) => _ok(),
              ),
              if (widget.second) Padding(padding: const EdgeInsets.only(top: 10), child: _CodeField(code, _ok)),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: TextStyle(color: c.exp, fontWeight: FontWeight.w700))),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Ακύρωση')),
          FilledButton(onPressed: busy ? null : _ok, style: FilledButton.styleFrom(backgroundColor: c.exp), child: Text(busy ? 'Λίγο ακόμα…' : widget.ok)),
        ],
      ),
    );
  }
}

/// Άνοιγμα του δεύτερου βήματος: QR ή κλειδί για την εφαρμογή κωδικών, και ο πρώτος κωδικός
class SecondStepDialog extends StatefulWidget {
  const SecondStepDialog({super.key, required this.cloud, required this.id, required this.secret, required this.uri});
  final Cloud cloud;
  final String id, secret, uri;
  @override
  State<SecondStepDialog> createState() => _SecondStepDialogState();
}

class _SecondStepDialogState extends State<SecondStepDialog> {
  final code = TextEditingController();
  bool busy = false, copied = false;
  String? error;
  @override
  void dispose() { code.dispose(); super.dispose(); }

  Future<void> _ok() async {
    if (busy) return;
    if (code.text.length != 6) { setState(() => error = 'Γράψτε τα 6 ψηφία που δείχνει η εφαρμογή κωδικών.'); return; }
    setState(() { busy = true; error = null; });
    final r = await widget.cloud.finishSecondStep(widget.id, code.text);
    if (!mounted) return;
    if (r == null) { Navigator.pop(context, true); return; }
    setState(() { busy = false; error = r; code.clear(); });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    // ανά 4, για να γράφεται εύκολα με το χέρι
    final key = widget.secret.replaceAllMapped(RegExp('.{4}(?=.)'), (m) => '${m[0]} ');
    return AlertDialog(
      title: const Text('Δεύτερο βήμα στη σύνδεση'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const BoldText('<b>1.</b> Βάλτε στο κινητό σας μια εφαρμογή κωδικών, π.χ. Google Authenticator.'),
            const SizedBox(height: 10),
            const BoldText('<b>2.</b> Σκανάρετε από εκεί αυτή την εικόνα, ή γράψτε το κλειδί.'),
            const SizedBox(height: 12),
            Center(child: Container(color: Colors.white, padding: const EdgeInsets.all(12), child: CustomPaint(size: const Size.square(180), painter: _Qr(widget.uri)))),
            const SizedBox(height: 10),
            SelectableText(key, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
            Center(child: TextButton(
              onPressed: () async { await Clipboard.setData(ClipboardData(text: widget.secret)); if (mounted) setState(() => copied = true); },
              child: Text(copied ? 'Αντιγράφηκε' : 'Αντιγραφή κλειδιού'),
            )),
            BoldText('<b>Γράψτε το κλειδί και σε χαρτί.</b> Αν χάσετε το κινητό, με αυτό παίρνετε ξανά κωδικούς σε άλλο. Μην το δείξετε σε κανέναν.', style: TextStyle(color: c.ink2)),
            const SizedBox(height: 12),
            const BoldText('<b>3.</b> Γράψτε εδώ τα 6 ψηφία που δείχνει η εφαρμογή.'),
            const SizedBox(height: 10),
            _CodeField(code, _ok),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: TextStyle(color: c.exp, fontWeight: FontWeight.w700))),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Ακύρωση')),
        FilledButton(onPressed: busy ? null : _ok, child: Text(busy ? 'Λίγο ακόμα…' : 'Άνοιγμα')),
      ],
    );
  }
}

class _Qr extends CustomPainter {
  _Qr(this.text);
  final String text;
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = Colors.black..isAntiAlias = false;
    for (final e in Barcode.qrCode().make(text, width: size.width, height: size.height)) {
      if (e is BarcodeBar && e.black) canvas.drawRect(Rect.fromLTWH(e.left, e.top, e.width, e.height), ink);
    }
  }
  @override
  bool shouldRepaint(_Qr old) => old.text != text;
}
