// NIKOnomy · Σύνδεση: βγαίνει πριν από την εφαρμογή, όπου είναι ανοιχτοί οι λογαριασμοί (όπως στο OBOLOS)
import 'package:flutter/material.dart';

import '../../app/cloud.dart';
import '../../app/state.dart';
import '../../app/updater.dart';
import '../../core/credentials.dart';
import '../theme.dart';
import '../update_ui.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.app, required this.cloud});
  final AppState app;
  final Cloud cloud;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController(), username = TextEditingController(), pass = TextEditingController(), again = TextEditingController();
  late bool remember = widget.cloud.remember;
  bool signUp = false, hide = true, busy = false;
  String? msg;

  @override
  void dispose() { for (final c in [email, username, pass, again]) { c.dispose(); } super.dispose(); }

  String? _problem() {
    final who = email.text.trim();
    if (signUp || who.contains('@') ? !RegExp(r'^\S+@\S+\.\S+$').hasMatch(who) : who.isEmpty) return signUp || who.contains('@') ? 'Γράψτε σωστά το email σας.' : 'Γράψτε το email ή το username σας.';
    if (signUp) { if (usernameProblem(username.text) case final p?) return p; }
    if (pass.text.isEmpty) return 'Γράψτε τον κωδικό σας.';
    if (signUp) { if (newPasswordProblem(pass.text) case final p?) return p; }
    if (signUp && pass.text != again.text) return 'Οι δύο κωδικοί δεν είναι ίδιοι.';
    return null;
  }

  Future<void> _go() async {
    if (busy) return;
    if (_problem() case final p?) { setState(() => msg = p); return; }
    setState(() { busy = true; msg = null; });
    final app = widget.app, cloud = widget.cloud;
    cloud.remember = remember;
    final err = await (signUp ? cloud.signUp(email.text, username.text, pass.text) : cloud.signIn(email.text, pass.text));
    await app.follow();
    // χωρίς οικογένεια ακόμα: κατευθείαν εκεί που τη φτιάχνει ή γράφει τον κωδικό πρόσκλησης
    if (err == null && app.db != null && cloud.loaded && cloud.familyId == null) app.go('settings', tab: 'family');
    // στην εγγραφή δεν λέμε ποια υπάρχουν· αν ήταν πιασμένο, η βάση έδωσε το κοντινότερο ελεύθερο
    final got = cloud.username;
    if (signUp && err == null && got != null && got != username.text.trim().toLowerCase()) app.toast('Το username που γράψατε το έχει άλλος. Πήρατε το «$got» και αλλάζει από τα «Μέλη».');
    if (!mounted) return;
    setState(() { busy = false; msg = err; if (cloud.waitsForEmail) signUp = false; });
  }

  Future<void> _forgot() => showDialog<void>(
        context: context, animationStyle: motionStyle(context),
        builder: (ctx) => AlertDialog(
          title: const Text('Ξέχασα τον κωδικό'),
          content: const Text('Η αλλαγή κωδικού με email δεν είναι έτοιμη ακόμα. Όσα έχετε περάσει μένουν σε αυτή τη συσκευή.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Εντάξει'))],
        ),
      );

  Widget _secret(TextEditingController ctl, String label, {bool last = false}) => TextField(
        controller: ctl, obscureText: hide, enableSuggestions: false, autocorrect: false, maxLength: 72,
        autofillHints: [signUp ? AutofillHints.newPassword : AutofillHints.password],
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        decoration: InputDecoration(
          labelText: label, counterText: '', prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(tooltip: hide ? 'Εμφάνιση κωδικού' : 'Απόκρυψη κωδικού', icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setState(() => hide = !hide)),
        ),
        onSubmitted: last ? (_) => _go() : null,
      );

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.asset('assets/logo.png', width: 76, height: 76))),
                const SizedBox(height: 10),
                const Center(child: Wordmark(size: 32)),
                Text('Όλα τα οικονομικά σας σε τάξη', textAlign: TextAlign.center, style: TextStyle(color: c.ink3)),
                const SizedBox(height: 16),
                Panel(
                  child: AutofillGroup(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [ButtonSegment(value: false, label: Text('Σύνδεση')), ButtonSegment(value: true, label: Text('Εγγραφή'))],
                        selected: {signUp},
                        onSelectionChanged: busy ? null : (s) => setState(() { signUp = s.first; msg = null; }),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.username, AutofillHints.email],
                        autocorrect: false, maxLength: 200, textInputAction: TextInputAction.next,
                        decoration: InputDecoration(labelText: signUp ? 'Email' : 'Email ή username', counterText: '', prefixIcon: const Icon(Icons.person_outline)),
                      ),
                      if (signUp) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: username, autocorrect: false, enableSuggestions: false, maxLength: 30, textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(labelText: 'Username', hintText: 'π.χ. maria.p', counterText: '', prefixIcon: Icon(Icons.alternate_email_rounded)),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _secret(pass, 'Κωδικός', last: !signUp),
                      if (signUp) Padding(padding: const EdgeInsets.only(top: 6), child: Text(passwordHint, style: TextStyle(color: c.ink3))),
                      if (signUp) ...[const SizedBox(height: 12), _secret(again, 'Επανάληψη κωδικού', last: true)],
                      Material(
                        type: MaterialType.transparency,
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
                          title: const Text('Να με θυμάσαι'), value: remember, onChanged: busy ? null : (v) => setState(() => remember = v!),
                        ),
                      ),
                      if (msg != null) Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(msg!, style: TextStyle(color: widget.cloud.waitsForEmail ? c.ink : c.exp, fontWeight: FontWeight.w700)),
                      ),
                      FilledButton(
                        onPressed: busy ? null : _go,
                        style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
                        child: Text(busy ? 'Λίγο ακόμα…' : signUp ? 'Δημιουργία λογαριασμού' : 'Είσοδος', style: const TextStyle(fontSize: 17)),
                      ),
                      if (!signUp) TextButton(onPressed: busy ? null : _forgot, child: const Text('Ξέχασα τον κωδικό')),
                    ]),
                  ),
                ),
                Center(child: FamilySwitch(app: widget.app, child: Padding(padding: const EdgeInsets.all(10), child: Text('έκδοση $appVersion', style: TextStyle(color: c.ink3))))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ανάμεσα στη σύνδεση και στην εφαρμογή: ποια στοιχεία ανοίγει αυτός ο λογαριασμός
class OpeningProfile extends StatefulWidget {
  const OpeningProfile({super.key, required this.app, required this.cloud});
  final AppState app;
  final Cloud cloud;
  @override
  State<OpeningProfile> createState() => _OpeningProfileState();
}

class _OpeningProfileState extends State<OpeningProfile> {
  bool busy = false;
  AppState get app => widget.app;

  Future<void> _do(Future<Object?> Function() f) async {
    setState(() => busy = true);
    await f();
    if (mounted) setState(() => busy = false);
  }

  Future<void> _claim(bool mine) async {
    await app.claimDevice(mine);
    if (app.db != null && widget.cloud.familyId == null) app.go('settings', tab: 'family');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app, widget.cloud]),
        builder: (context, _) {
          final c = context.hf, ask = app.asksWhose;
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Panel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text(ask ? 'Αυτή η συσκευή έχει ήδη στοιχεία. Είναι δικά σας;' : 'Ανοίγουν τα στοιχεία σας…', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        Text(ask ? 'Αν είναι, από εδώ και πέρα θα τα ανοίγει μόνο ο δικός σας λογαριασμός. Αλλιώς ξεκινάτε με άδεια, δικά σας στοιχεία, και αυτά μένουν όπως είναι.'
                            : 'Την πρώτη φορά σε κάθε συσκευή χρειάζεται ίντερνετ.', style: TextStyle(color: c.ink3)),
                        const SizedBox(height: 16),
                        if (ask) ...[
                          FilledButton(onPressed: busy ? null : () => _do(() => _claim(false)), child: const Text('Όχι, δεν είναι δικά μου')),
                          const SizedBox(height: 8),
                          OutlinedButton(onPressed: busy ? null : () => _do(() => _claim(true)), child: const Text('Ναι, είναι δικά μου')),
                        ] else
                          OutlinedButton(onPressed: busy ? null : () => _do(() async { await widget.cloud.restore(); await app.follow(); return null; }), child: Text(busy ? 'Λίγο ακόμα…' : 'Δοκιμή ξανά')),
                        TextButton(onPressed: busy ? null : () => _do(widget.cloud.signOut), child: const Text('Αποσύνδεση')),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
