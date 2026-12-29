// HomeFlow · Καλωσόρισμα (πρώτο άνοιγμα) και οθόνη κλειδώματος (PIN)
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/storage.dart';
import '../theme.dart';
import '../widgets.dart';

/// Ο φάκελος των δεδομένων είναι μέσα σε OneDrive κ.λπ.: ο χρήστης πρέπει να το ξέρει
String syncedText(String cloud) => '☁️ Αυτός ο φάκελος είναι μέσα στο $cloud του υπολογιστή σας, άρα τα στοιχεία ανεβαίνουν και στον δικό σας λογαριασμό $cloud. '
    'Αν δεν το θέλετε, αλλάξτε φάκελο από τις Ρυθμίσεις → Τα δεδομένα μου.';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.app});
  final AppState app;
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  AppState get app => widget.app;
  /// «Νέο αρχείο»: πρώτα διαλέγει ενότητες
  bool picking = false;

  @override
  Widget build(BuildContext context) {
    if (picking) return SectionsScreen(app: app, onBack: () => setState(() => picking = false));
    final c = context.hf;
    Widget big(String label, VoidCallback onTap, {bool primary = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: primary
              ? FilledButton(onPressed: onTap, style: FilledButton.styleFrom(padding: const EdgeInsets.all(18)), child: GText(label, style: const TextStyle(fontSize: 17)))
              : OutlinedButton(onPressed: onTap, style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(18)), child: GText(label, style: const TextStyle(fontSize: 17))),
        );
    // τα στοιχεία δεν διαβάζονται, αλλά υπάρχουν αντίγραφα: πρώτα προτείνουμε αυτά
    final backups = app.loadError != null ? app.storage.listBackups().take(3).toList() : const <File>[];
    // μόλις άδειασε με το «Ξεκίνημα από την αρχή»: επιστροφή σε όσα είχε
    final reset = app.loadError == null ? app.storage.listResets().firstOrNull : null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.asset('assets/logo.png', width: 84, height: 84))),
                const SizedBox(height: 14),
                const Text('Καλώς ήρθατε στο', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const Center(child: Wordmark(size: 34)),
                Text('Όλα τα οικονομικά σας σε τάξη', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: c.ink3)),
                const SizedBox(height: 16),
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('Για ένα άτομο ή για όλη την οικογένεια: έσοδα, έξοδα, σπίτι και όλα τα υπόλοιπα. Επιλέξτε πώς θα ξεκινήσετε.', style: TextStyle(fontSize: 17)),
                    if (app.loadError != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(app.loadError!, style: TextStyle(color: c.exp, fontWeight: FontWeight.w700))),
                    const SizedBox(height: 16),
                    for (final f in backups)
                      big('🛟 Επαναφορά από το αντίγραφο της ${shortDate(p.basename(f.path).substring(9, 19))}', () async {
                        final err = await app.restoreFrom(f);
                        if (err != null) app.toast(err);
                      }, primary: f == backups.first),
                    if (reset != null) big('✨ Νέο αρχείο', () => setState(() => picking = true), primary: true),
                    big('📂 Άνοιγμα αρχείου NIKOnomy', () => _import(context), primary: backups.isEmpty && reset == null),
                    big('🧪 Δοκιμή με ενδεικτικά δεδομένα', app.loadDemo),
                    if (reset == null)
                      big('✨ Νέο αρχείο', () => setState(() => picking = true))
                    else
                      big('🛟 Επιστροφή σε όσα είχατε (${reset.label})', () async {
                        final err = await app.restoreFrom(reset.file);
                        if (err != null) app.toast(err);
                      }),
                    const SizedBox(height: 6),
                    Text(
                      isDesktop
                          ? 'Το αρχείο που θα ανοίξετε αντιγράφεται στον φάκελο «$desktopDefaultFolder» στα Έγγραφα. Το αρχικό αρχείο, και το παλιό HomeFlow, δεν αλλάζουν.'
                          : 'Το αρχείο που θα ανοίξετε αντιγράφεται μέσα στην εφαρμογή. Το αρχικό αρχείο δεν αλλάζει.',
                      style: TextStyle(color: c.ink3, fontSize: 14),
                    ),
                    if (app.storage.syncedBy case final cloud?) ...[const SizedBox(height: 6), Text(syncedText(cloud), style: TextStyle(color: c.ink3, fontSize: 14))],
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _import(BuildContext context) async {
    final f = await FilePicker.pickFile(dialogTitle: 'Επιλέξτε αρχείο NIKOnomy', type: FileType.custom, allowedExtensions: ['json']);
    if (f == null) return;
    final err = await app.importBytes(await f.readAsBytes(), f.name);
    if (err != null) app.toast(err);
  }
}

/// Νέο αρχείο: ποιες ενότητες θέλει να βλέπει. Οι υπόλοιπες απλώς κρύβονται από το μενού.
class SectionsScreen extends StatefulWidget {
  const SectionsScreen({super.key, required this.app, required this.onBack});
  final AppState app;
  final VoidCallback onBack;
  @override
  State<SectionsScreen> createState() => _SectionsScreenState();
}

class _SectionsScreenState extends State<SectionsScreen> {
  final on = {for (final (k, _, start) in AppState.sections) if (start) k};
  bool busy = false;

  Future<void> _start() async {
    if (busy) return;
    setState(() => busy = true);
    await widget.app.startFresh(hidden: [for (final (k, _, _) in AppState.sections) if (!on.contains(k)) k]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) { if (!did) widget.onBack(); },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('Τι θέλετε να παρακολουθείτε;', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text('Τα έσοδα και τα έξοδα υπάρχουν πάντα. Ό,τι δεν επιλέξετε δεν εμφανίζεται στο μενού, και το προσθέτετε όποτε θέλετε από τις Ρυθμίσεις.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: c.ink2)),
                  const SizedBox(height: 16),
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(children: [
                        for (final (k, about, _) in AppState.sections)
                          () {
                            final p = pages.firstWhere((x) => x.key == k);
                            return CheckboxListTile(
                              value: on.contains(k),
                              onChanged: (v) => setState(() => v == true ? on.add(k) : on.remove(k)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              secondary: Icon(p.icon, color: on.contains(k) ? c.brand : c.ink3),
                              title: Text(p.label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                              subtitle: Text(about, style: TextStyle(color: c.ink3)),
                            );
                          }(),
                      ]),
                    ),
                  ),
                  FilledButton(
                    onPressed: busy ? null : _start,
                    style: FilledButton.styleFrom(padding: const EdgeInsets.all(18)),
                    child: const Text('Ξεκινάμε', style: TextStyle(fontSize: 17)),
                  ),
                  const SizedBox(height: 8),
                  TextButton(onPressed: busy ? null : widget.onBack, child: const GText('◀ Πίσω')),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.app});
  final AppState app;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String digits = '', error = '';
  bool codeMode = false, busy = false;
  final codeCtl = TextEditingController();
  final keys = FocusNode();

  @override
  void dispose() { codeCtl.dispose(); keys.dispose(); super.dispose(); }

  Future<void> _key(String k) async {
    if (busy) return;
    if (k == '⌫') { setState(() { digits = digits.isEmpty ? '' : digits.substring(0, digits.length - 1); error = ''; }); return; }
    if (digits.length >= 4) return;
    setState(() { digits += k; error = ''; });
    if (digits.length == 4) {
      setState(() => busy = true);
      final ok = await widget.app.unlock(digits);
      if (!mounted) return;
      setState(() { busy = false; if (!ok) { error = widget.app.tooManyFails('pin') ? AppState.tooManyText : 'Λάθος PIN. Δοκιμάστε ξανά.'; digits = ''; } });
    }
  }

  Future<void> _recover() async {
    setState(() => busy = true);
    final ok = await widget.app.recover(codeCtl.text);
    if (!mounted) return;
    setState(() { busy = false; if (!ok) error = widget.app.tooManyFails('code') ? AppState.tooManyText : 'Ο κωδικός δεν είναι σωστός.'; });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return Scaffold(
      body: KeyboardListener(
        focusNode: keys,
        autofocus: true,
        onKeyEvent: (e) {
          if (codeMode || e is! KeyDownEvent) return;
          final ch = e.character;
          if (ch != null && RegExp(r'^\d$').hasMatch(ch)) _key(ch);
          if (e.logicalKey == LogicalKeyboardKey.backspace) _key('⌫');
        },
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.asset('assets/logo.png', width: 76, height: 76)),
                const SizedBox(height: 10),
                const Wordmark(size: 30),
                const SizedBox(height: 10),
                if (!codeMode) ...[
                  Text(busy ? 'Έλεγχος…' : 'Γράψτε το PIN σας', style: const TextStyle(fontSize: 18)),
                  const SizedBox(height: 16),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < 4; i++)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        width: 18, height: 18,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: i < digits.length ? (error.isNotEmpty ? c.exp : c.brand) : Colors.transparent, border: Border.all(color: error.isNotEmpty ? c.exp : c.ink3, width: 2)),
                      ),
                  ]),
                  ConstrainedBox(constraints: const BoxConstraints(minHeight: 30), child: Center(heightFactor: 1.3, child: Text(error, textAlign: TextAlign.center, style: TextStyle(color: c.exp, fontWeight: FontWeight.w700)))),
                  SizedBox(
                    width: 280,
                    child: GridView.count(
                      crossAxisCount: 3, shrinkWrap: true, mainAxisSpacing: 12, crossAxisSpacing: 12, physics: const NeverScrollableScrollPhysics(),
                      children: [
                        for (final k in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', '⌫'])
                          k.isEmpty
                              ? const SizedBox.shrink()
                              : Material(
                                  color: c.paper, shape: const CircleBorder(),
                                  child: InkWell(customBorder: const CircleBorder(), onTap: () => _key(k), child: Center(child: Text(k, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)))),
                                ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(onPressed: () => setState(() { codeMode = true; error = ''; digits = ''; }), child: const Text('Ξέχασα το PIN')),
                ] else ...[
                  const Text('Γράψτε τον κωδικό επαναφοράς', style: TextStyle(fontSize: 18)),
                  Text('(τον 8ψήφιο κωδικό που γράψατε σε χαρτί όταν ορίσατε το PIN)', style: TextStyle(color: c.ink3)),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 260,
                    child: TextField(controller: codeCtl, autofocus: true, maxLength: 9, keyboardType: TextInputType.number, textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 26, letterSpacing: 4), decoration: const InputDecoration(counterText: ''), onSubmitted: (_) => _recover()),
                  ),
                  ConstrainedBox(constraints: const BoxConstraints(minHeight: 30), child: Center(heightFactor: 1.3, child: Text(error, textAlign: TextAlign.center, style: TextStyle(color: c.exp, fontWeight: FontWeight.w700)))),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    OutlinedButton(onPressed: () => setState(() { codeMode = false; error = ''; keys.requestFocus(); }), child: const GText('◀ Πίσω')),
                    const SizedBox(width: 10),
                    FilledButton(onPressed: busy ? null : _recover, child: Text(busy ? 'Έλεγχος…' : 'Ξεκλείδωμα')),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
