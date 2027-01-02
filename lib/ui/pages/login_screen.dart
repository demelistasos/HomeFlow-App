// NIKOnomy · Σύνδεση: βγαίνει πριν από την εφαρμογή, σε όποιον έχει λογαριασμό ή θέλει να φτιάξει
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cloud.dart';
import '../../app/state.dart';
import '../../app/updater.dart';
import '../../core/credentials.dart';
import '../theme.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.app, required this.cloud});
  final AppState app;
  final Cloud cloud;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

/// [confirm]: περιμένει τον κωδικό της εγγραφής, [forgot]: ζητάει το email, [reset]: κωδικός από το email και νέος κωδικός πρόσβασης,
/// [second]: ο κωδικός από το κινητό, σε όποιον έχει ανοίξει το δεύτερο βήμα
enum _Step { login, confirm, forgot, reset, second }

class _LoginScreenState extends State<LoginScreen> {
  final code = TextEditingController(), email = TextEditingController(), username = TextEditingController(), pass = TextEditingController(), again = TextEditingController();
  late bool remember = widget.cloud.remember;
  bool signUp = false, hide = true, busy = false;
  String? msg;
  late _Step step = widget.cloud.needsCode ? _Step.second : _Step.login;
  Timer? _pause;

  @override
  void dispose() { _pause?.cancel(); for (final c in [code, email, username, pass, again]) { c.dispose(); } super.dispose(); }

  bool get _newPass => signUp || step == _Step.reset;
  bool get _emailOnly => signUp || step != _Step.login || email.text.contains('@');

  String? _problem() {
    if (step == _Step.second) return code.text.length == 6 ? null : 'Γράψτε τα 6 ψηφία από το κινητό σας.';
    final who = email.text.trim();
    if (_emailOnly ? !RegExp(r'^\S+@\S+\.\S+$').hasMatch(who) : who.isEmpty) return _emailOnly ? 'Γράψτε σωστά το email σας.' : 'Γράψτε το email ή το username σας.';
    if (step == _Step.forgot) return null;
    if (step != _Step.login && code.text.length != 6) return 'Γράψτε τα 6 ψηφία από το email.';
    if (step == _Step.confirm) return null;
    if (signUp) { if (usernameProblem(username.text) case final p?) return p; }
    if (pass.text.isEmpty) return 'Γράψτε τον κωδικό σας.';
    if (_newPass) { if (newPasswordProblem(pass.text) case final p?) return p; }
    if (_newPass && pass.text != again.text) return 'Οι δύο κωδικοί δεν είναι ίδιοι.';
    return null;
  }

  void _show(_Step s) => setState(() {
        step = s;
        msg = null;
        code.clear();
        if (s == _Step.login) signUp = false;
        if (s == _Step.confirm) return; // ο κωδικός πρόσβασης χρειάζεται ακόμα
        pass.clear();
        again.clear();
      });

  /// Η Supabase δέχεται ένα email το λεπτό για κάθε διεύθυνση
  void _sent() { _pause?.cancel(); _pause = Timer(const Duration(seconds: 60), () { if (mounted) setState(() => _pause = null); }); }

  Future<void> _go() async {
    if (busy) return;
    if (_problem() case final p?) { setState(() => msg = p); return; }
    setState(() { busy = true; msg = null; });
    final app = widget.app, cloud = widget.cloud, isNew = signUp;
    cloud.remember = remember;
    final err = await switch (step) {
      _Step.login => signUp ? cloud.signUp(email.text, username.text, pass.text) : cloud.signIn(email.text, pass.text),
      _Step.forgot => cloud.sendCode(email.text, signUp: false),
      _Step.second => cloud.enterCode(code.text),
      _ => cloud.useCode(email.text, code.text, pass.text, signUp: step == _Step.confirm),
    };
    if (err == null && (step == _Step.forgot || cloud.waitsForEmail)) {
      if (!mounted) return;
      _sent();
      _show(step == _Step.forgot ? _Step.reset : _Step.confirm);
      setState(() => busy = false);
      return;
    }
    if (err == null && cloud.needsCode) {
      if (!mounted) return;
      setState(() { busy = false; code.clear(); step = _Step.second; });
      return;
    }
    await app.follow();
    // χωρίς οικογένεια ακόμα: κατευθείαν εκεί που τη φτιάχνει ή γράφει τον κωδικό πρόσκλησης
    if (err == null && app.db != null && cloud.loaded && cloud.familyId == null) app.go('settings', tab: 'family');
    // στην εγγραφή δεν λέμε ποια υπάρχουν· αν ήταν πιασμένο, η βάση έδωσε το κοντινότερο ελεύθερο
    final got = cloud.username;
    if (isNew && err == null && got != null && got != username.text.trim().toLowerCase()) app.toast('Το username που γράψατε το έχει άλλος. Πήρατε το «$got» και αλλάζει από τα «Μέλη».');
    if (!mounted) return;
    setState(() { busy = false; msg = err; if (step == _Step.second) code.clear(); }); // ο 6ψήφιος αλλάζει κάθε μισό λεπτό
  }

  Future<void> _back() async {
    if (step == _Step.second) await widget.cloud.signOut();
    if (mounted) _show(_Step.login);
  }

  Future<void> _resend() async {
    setState(() { busy = true; msg = null; });
    final err = await widget.cloud.sendCode(email.text, signUp: step == _Step.confirm);
    if (!mounted) return;
    if (err == null) _sent();
    setState(() { busy = false; msg = err; if (err == null) code.clear(); });
  }

  Widget _secret(TextEditingController ctl, String label, {bool last = false}) => TextField(
        controller: ctl, obscureText: hide, enableSuggestions: false, autocorrect: false, maxLength: 72,
        autofillHints: [_newPass ? AutofillHints.newPassword : AutofillHints.password],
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
                      if (step == _Step.login) SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [ButtonSegment(value: false, label: Text('Σύνδεση')), ButtonSegment(value: true, label: Text('Εγγραφή'))],
                        selected: {signUp},
                        onSelectionChanged: busy ? null : (s) => setState(() { signUp = s.first; msg = null; }),
                      ) else ...[
                        Text(step == _Step.confirm ? 'Επιβεβαίωση email' : step == _Step.second ? 'Δεύτερο βήμα' : 'Νέος κωδικός', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Text(switch (step) {
                          _Step.forgot => 'Γράψτε το email του λογαριασμού σας και θα σας στείλουμε έναν κωδικό με 6 ψηφία.',
                          _Step.confirm => 'Στείλαμε έναν κωδικό με 6 ψηφία στο ${email.text.trim()}. Κοιτάξτε και στα ανεπιθύμητα. Αν είχατε ήδη λογαριασμό με αυτό το email, δεν θα έρθει: γυρίστε στη σύνδεση και πατήστε «Ξέχασα τον κωδικό».',
                          _Step.second => 'Ανοίξτε την εφαρμογή κωδικών στο κινητό σας και γράψτε τα 6 ψηφία που δείχνει για το NIKOnomy.',
                          _ => 'Αν υπάρχει λογαριασμός με το ${email.text.trim()}, στείλαμε εκεί έναν κωδικό με 6 ψηφία. Κοιτάξτε και στα ανεπιθύμητα.',
                        }, style: TextStyle(color: c.ink3)),
                      ],
                      const SizedBox(height: 18),
                      if (step == _Step.login || step == _Step.forgot) TextField(
                        controller: email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.username, AutofillHints.email],
                        autocorrect: false, maxLength: 200, textInputAction: step == _Step.forgot ? TextInputAction.done : TextInputAction.next,
                        decoration: InputDecoration(labelText: signUp || step == _Step.forgot ? 'Email' : 'Email ή username', counterText: '', prefixIcon: const Icon(Icons.person_outline)),
                        onSubmitted: step == _Step.forgot ? (_) => _go() : null,
                      ) else TextField(
                        controller: code, autofocus: true, keyboardType: TextInputType.number, autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                        textInputAction: step == _Step.reset ? TextInputAction.next : TextInputAction.done,
                        style: const TextStyle(fontSize: 22, letterSpacing: 6, fontWeight: FontWeight.w700),
                        decoration: step == _Step.second ? const InputDecoration(labelText: 'Κωδικός από το κινητό', prefixIcon: Icon(Icons.phonelink_lock_rounded)) : const InputDecoration(labelText: 'Κωδικός από το email', prefixIcon: Icon(Icons.mark_email_read_outlined)),
                        onSubmitted: step == _Step.reset ? null : (_) => _go(),
                      ),
                      if (signUp && step == _Step.login) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: username, autocorrect: false, enableSuggestions: false, maxLength: 30, textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(labelText: 'Username', hintText: 'π.χ. maria.p', counterText: '', prefixIcon: Icon(Icons.alternate_email_rounded)),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (step == _Step.login || step == _Step.reset) ...[
                        _secret(pass, step == _Step.reset ? 'Νέος κωδικός πρόσβασης' : 'Κωδικός', last: !_newPass),
                        if (_newPass) Padding(padding: const EdgeInsets.only(top: 6), child: Text(passwordHint, style: TextStyle(color: c.ink3))),
                        if (_newPass) ...[const SizedBox(height: 12), _secret(again, 'Επανάληψη κωδικού', last: true)],
                      ],
                      if (step == _Step.login) Material(
                        type: MaterialType.transparency,
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
                          title: const Text('Να με θυμάσαι'), value: remember, onChanged: busy ? null : (v) => setState(() => remember = v!),
                        ),
                      ),
                      if (msg != null) Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(msg!, style: TextStyle(color: c.exp, fontWeight: FontWeight.w700)),
                      ),
                      FilledButton(
                        onPressed: busy ? null : _go,
                        style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
                        child: Text(busy ? 'Λίγο ακόμα…' : switch (step) {
                          _Step.login => signUp ? 'Δημιουργία λογαριασμού' : 'Είσοδος',
                          _Step.confirm => 'Επιβεβαίωση',
                          _Step.second => 'Είσοδος',
                          _Step.forgot => 'Στείλτε μου κωδικό',
                          _Step.reset => 'Αλλαγή και είσοδος',
                        }, style: const TextStyle(fontSize: 17)),
                      ),
                      if (step == _Step.confirm || step == _Step.reset)
                        TextButton(onPressed: busy || _pause != null ? null : _resend, child: Text(_pause == null ? 'Στείλτε μου άλλον κωδικό' : 'Άλλος κωδικός: σε ένα λεπτό')),
                      if (step != _Step.login) TextButton(onPressed: busy ? null : _back, child: const Text('Πίσω στη σύνδεση'))
                      else if (!signUp) TextButton(onPressed: busy ? null : () => _show(_Step.forgot), child: const Text('Ξέχασα τον κωδικό')),
                    ]),
                  ),
                ),
                if (!widget.app.needsAccount) ...[
                  TextButton(onPressed: busy ? null : widget.app.withoutAccount, child: const Text('Συνέχεια χωρίς λογαριασμό')),
                  Text('Τα στοιχεία σας μένουν τότε μόνο σε αυτή τη συσκευή. Λογαριασμό φτιάχνετε και αργότερα.', textAlign: TextAlign.center, style: TextStyle(color: c.ink3, fontSize: 14)),
                ],
                Padding(padding: const EdgeInsets.all(10), child: Text('έκδοση $appVersion', textAlign: TextAlign.center, style: TextStyle(color: c.ink3))),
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
