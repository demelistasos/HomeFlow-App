// NIKOnomy · Λογαριασμός και ομάδα (Supabase)
// Σύνδεση, δημιουργία ομάδας, προσκλήσεις, μέλη. Οι κανόνες για το ποιος βλέπει τι
// είναι στη βάση (supabase/migrations), όχι εδώ: η εφαρμογή απλώς ρωτάει.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase/supabase.dart';

import '../core/credentials.dart';
import '../data/activity.dart';
import '../data/storage.dart';

/// Ζητάει σύνδεση από το πρώτο άνοιγμα. Αλλιώς τη διαλέγει ο χρήστης (AppState.openAccounts).
const cloudEnabled = bool.fromEnvironment('CLOUD');
/// Δημόσια στοιχεία: μόνα τους δεν δίνουν πρόσβαση σε τίποτα (προστατεύουν οι κανόνες της βάσης).
const cloudUrl = String.fromEnvironment('CLOUD_URL', defaultValue: 'https://oqiglulrsqnxcdkqmuxo.supabase.co');
const cloudKey = String.fromEnvironment('CLOUD_KEY', defaultValue: 'sb_publishable_isl-PenifHyrjz5dwc1cdQ_mW3AxQ7r');

class Member {
  const Member({required this.userId, required this.name, required this.admin, required this.seesAll, this.accounts = const [], this.items = const [], this.person = ''});
  Member.of(Map<String, dynamic> r, [Map<String, dynamic>? view])
      : this(userId: '${r['user_id']}', name: '${r['name']}', admin: r['role'] == 'admin', seesAll: r['access'] == 'all',
            accounts: [for (final a in (view?['accounts'] as List?) ?? const []) '$a'], items: [for (final a in (view?['items'] as List?) ?? const []) '$a'], person: '${view?['person'] ?? ''}');
  final String userId, name;
  final bool admin, seesAll;
  bool get full => admin || seesAll;
  /// Όποιος δεν βλέπει όλα: σε ποιους λογαριασμούς βλέπει ό,τι τον αφορά, και με ποιο όνομα είναι στις κινήσεις.
  /// Τα ορίζει ο admin. Τα υπόλοιπα μέλη δεν τα μαθαίνουν.
  final List<String> accounts;
  /// Τι άλλο βλέπει, με το κλειδί της εγγραφής: «tenants/t1», «cars/c2», «field/-»
  final List<String> items;
  final String person;
  /// Αλλάζει όταν αλλάζει το τι επιτρέπεται να βλέπει
  String get scope => full ? 'all' : jsonEncode({'accounts': [...accounts]..sort(), if (items.isNotEmpty) 'items': [...items]..sort(), 'person': person});
}

class Invite {
  const Invite({required this.id, required this.seesAll, required this.expires});
  final String id;
  final bool seesAll;
  final DateTime expires;
}

/// Μια εγγραφή όπως την έχει η βάση. [rev]: μεγαλώνει σε κάθε αλλαγή.
typedef CloudRecord = ({String key, Object? data, bool deleted, int rev});

/// Μια αλλαγή που δεν πέρασε. [why]: kept, forbidden, invalid (δες push_records στη βάση).
typedef Refused = ({String key, String why});

class Cloud extends ChangeNotifier {
  Cloud(this.storage, {String url = cloudUrl, String key = cloudKey})
      : _url = url, _key = key, _db = SupabaseClient(url, key, authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit)) {
    _sub = _db.auth.onAuthStateChange.listen((s) {
      // όσο λείπει το δεύτερο βήμα η σύνδεση δεν γράφεται: αλλιώς το επόμενο άνοιγμα θα το προσπερνούσε
      if (s.session != null) { storage.setCfg(_cfgKey, remember && !needsCode ? jsonEncode(s.session!.toJson()) : null); }
      if (s.event == AuthChangeEvent.signedOut) { storage.setCfg(_cfgKey, null); username = null; _clear(); }
      notifyListeners();
    }, onError: (Object _) {/* χωρίς ίντερνετ: ξαναδοκιμάζει μόνο του */});
  }

  static const _cfgKey = 'cloudSession';
  /// «Να με θυμάσαι»: αλλιώς η σύνδεση δεν γράφεται στη συσκευή και ζητιέται σε κάθε άνοιγμα
  bool get remember => storage.cfg('remember') != false;
  set remember(bool v) => storage.setCfg('remember', v ? null : false);
  final Storage storage;
  final String _url, _key;
  final SupabaseClient _db;
  late final StreamSubscription<AuthState> _sub;

  String? username, familyId, familyName;
  List<Member> members = [];
  List<Invite> invites = [];
  /// Έχει διαβαστεί η ομάδα (αλλιώς δεν ξέρουμε αν υπάρχει)
  bool loaded = false;
  /// Ο λογαριασμός υπάρχει και περιμένει τον κωδικό από το email
  bool waitsForEmail = false;

  String? get userId => _db.auth.currentUser?.id;
  String? get email => _db.auth.currentUser?.email;
  bool get signedIn => _db.auth.currentSession != null && !needsCode;
  /// Μπήκε ο κωδικός πρόσβασης και λείπει ο 6ψήφιος από το κινητό (δεύτερο βήμα)
  bool get needsCode => _lacksCode(_db) || _lacksCode(_byCode);
  static bool _lacksCode(SupabaseClient? c) {
    if (c == null || c.auth.currentSession == null) return false;
    final l = c.auth.mfa.getAuthenticatorAssuranceLevel();
    return l.nextLevel == AuthenticatorAssuranceLevels.aal2 && l.currentLevel != AuthenticatorAssuranceLevels.aal2;
  }
  /// Έχει ανοίξει το δεύτερο βήμα
  bool get secondStep => _factors(_db).any((f) => f.status == FactorStatus.verified);
  static List<Factor> _factors(SupabaseClient c) => c.auth.currentUser?.factors ?? const [];
  /// Έχει γίνει σύνδεση, αλλά χωρίς ίντερνετ μπορεί να μην έχει ανανεωθεί ακόμα
  bool get hasSession => signedIn || storage.cfg(_cfgKey) is String;
  /// Ο λογαριασμός που θυμάται η συσκευή, και χωρίς ίντερνετ
  String? get sessionUser {
    if (_lacksCode(_db)) return null;
    if (userId case final u?) return u;
    try { return ((jsonDecode(storage.cfg(_cfgKey) as String) as Map)['user'] as Map)['id'] as String?; } catch (_) { return null; }
  }
  Member? get me => members.where((m) => m.userId == userId).firstOrNull;

  static const _namesKey = 'familyNames';
  /// Ποιος είμαι και τα ονόματα των μελών. Χωρίς ίντερνετ, όπως ήταν την τελευταία φορά.
  ({String? me, bool admin, Map<String, String> names}) get people {
    if (members.isNotEmpty) return (me: userId, admin: me?.admin ?? false, names: {for (final m in members) m.userId: m.name});
    final c = storage.cfg(_namesKey);
    return c is! Map || !hasSession ? (me: null, admin: false, names: const {}) : (me: c['me'] as String?, admin: c['admin'] == true, names: (c['names'] as Map).cast<String, String>());
  }
  /// Το ιστορικό κρατάει το όνομα που είχε τότε το μέλος· δείχνουμε το τωρινό, αν είναι ακόμα στην ομάδα
  String nameNow(String? id, String then) => people.names[id] ?? then;
  void _keepNames() {
    final p = people, now = members.isEmpty ? null : {'me': p.me, 'admin': p.admin, 'names': p.names};
    if (jsonEncode(storage.cfg(_namesKey)) != jsonEncode(now)) storage.setCfg(_namesKey, now);
  }

  void _clear() { familyId = null; familyName = null; members = []; invites = []; loaded = false; _keepNames(); }

  @override
  void dispose() { _sub.cancel(); _db.dispose(); _byCode?.dispose(); super.dispose(); }

  /// Στο άνοιγμα: συνεχίζει με την προηγούμενη σύνδεση
  Future<void> restore() async {
    final s = storage.cfg(_cfgKey);
    if (s is! String) return;
    try { await _db.auth.recoverSession(s); await load(); } catch (e) { debugPrint('cloud: $e'); }
    notifyListeners();
  }

  /// Τρέχει μια ενέργεια. Επιστρέφει μήνυμα λάθους ή null.
  Future<String?> _try(Future<String?> Function() f) async {
    String? err;
    waitsForEmail = false;
    try { err = await f(); } catch (e) { debugPrint('cloud: $e'); err = cloudError(e); }
    notifyListeners();
    return err;
  }

  // ---------- λογαριασμός ----------
  Future<String?> signUp(String email, String username, String password) => _try(() async {
        final r = await _db.auth.signUp(email: email.trim(), password: password, data: {'username': username.trim().toLowerCase()});
        _dropCode();
        waitsForEmail = r.session == null;
        if (!waitsForEmail) await load();
        return null;
      });

  SupabaseClient? _byCode;
  void _dropCode() { _byCode?.dispose(); _byCode = null; _afterCode = null; }

  /// Στέλνει εξαψήφιο κωδικό. Δεν λέει αν υπάρχει λογαριασμός με αυτό το email. [signUp]: για νέο λογαριασμό, αλλιώς για νέο κωδικό πρόσβασης.
  Future<String?> sendCode(String email, {required bool signUp}) => _try(() async {
        _dropCode();
        signUp ? await _db.auth.resend(type: OtpType.signup, email: email.trim()) : await _db.auth.resetPasswordForEmail(email.trim());
        return null;
      });

  /// Ο κωδικός από το email δείχνει ότι το email είναι δικό του, και τότε μπαίνει ο κωδικός πρόσβασης που έγραψε τώρα.
  /// Και στην εγγραφή: αλλιώς, αν είχε προλάβει άλλος να γραφτεί με ξένο email, θα ίσχυε ο κωδικός εκείνου.
  /// Σε χωριστή σύνδεση, για να μην ανοίξει η εφαρμογή πριν τελειώσει. Ο κωδικός από το email ισχύει μία φορά: αν
  /// κάτι δεν πάει καλά μετά, η σύνδεση μένει για την επόμενη προσπάθεια.
  Future<String?> useCode(String email, String code, String password, {required bool signUp}) => _try(() async {
        var c = _byCode;
        if (c == null) {
          c = _separate();
          try {
            await c.auth.verifyOTP(email: email.trim(), token: code.trim(), type: signUp ? OtpType.signup : OtpType.recovery);
          } catch (_) { await c.dispose(); rethrow; }
          _byCode = c;
        }
        _afterCode = (c) => _finishCode(c, password);
        return _lacksCode(c) ? null : await _afterCode!(c);
      });

  /// Τι συνεχίζει μόλις μπει και ο 6ψήφιος από το κινητό, στη χωριστή σύνδεση
  Future<String?> Function(SupabaseClient c)? _afterCode;

  Future<String?> _finishCode(SupabaseClient c, String password) async {
    try { await c.auth.updateUser(UserAttributes(password: password)); } on AuthException catch (e) { if (e.code != 'same_password') rethrow; }
    await c.auth.signOut(scope: SignOutScope.others); // οι άλλες συσκευές ζητούν πια τον νέο κωδικό
    await _take(c);
    _dropCode();
    await load();
    return null;
  }

  /// Η σύνδεση της εφαρμογής συνεχίζει από τη χωριστή [c]
  Future<void> _take(SupabaseClient c) async {
    final s = c.auth.currentSession!;
    await _db.auth.setSession(s.refreshToken!, accessToken: s.accessToken);
  }

  /// Δεύτερο βήμα της σύνδεσης: ο 6ψήφιος από την εφαρμογή κωδικών του κινητού
  Future<String?> enterCode(String code) => _try(() async {
        final c = _byCode;
        if (c != null) { if (_lacksCode(c)) await _verify(c, code); return _afterCode!(c); }
        await _verify(_db, code);
        await load();
        return null;
      });

  static Future<void> _verify(SupabaseClient c, String code) => code.trim().isEmpty ? throw const AuthException('', code: 'second_step_needed') : c.auth.mfa.challengeAndVerify(factorId: _factors(c).firstWhere((f) => f.status == FactorStatus.verified).id, code: code.trim());

  // ---------- δεύτερο βήμα ----------
  /// Ξεκινάει το άνοιγμά του: [key] το κλειδί για το χέρι, [uri] το ίδιο για το QR. Ισχύει μόνο αφού μπει ο πρώτος κωδικός.
  Future<({String? id, String key, String uri, String? error})> startSecondStep() async {
    String? id;
    var key = '', uri = '';
    final err = await _try(() async {
      for (final f in _factors(_db)) { if (f.status != FactorStatus.verified) await _db.auth.mfa.unenroll(f.id); } // όσα έμειναν στη μέση
      final r = await _db.auth.mfa.enroll(issuer: 'NIKOnomy');
      id = r.id;
      key = r.totp!.secret;
      uri = r.totp!.uri;
      await _db.auth.refreshSession(); // για να ξέρουμε και το μισό, αν το αφήσει εδώ
      return null;
    });
    return (id: id, key: key, uri: uri, error: err);
  }

  Future<String?> finishSecondStep(String id, String code) => _try(() async { await _db.auth.mfa.challengeAndVerify(factorId: id, code: code.trim()); return null; });

  Future<String?> stopSecondStep(String password, String code) => _try(() async {
        if (!await _checkPassword(password, code)) return 'Ο κωδικός δεν είναι σωστός.';
        for (final f in _factors(_db)) { await _db.auth.mfa.unenroll(f.id); }
        await _db.auth.refreshSession();
        return null;
      });

  /// Με email κατευθείαν. Με username μέσα από τη συνάρτηση login: ποιο email έχει δεν το μαθαίνει κανείς χωρίς τον κωδικό.
  Future<String?> signIn(String emailOrUsername, String password) => _try(() async {
        final who = emailOrUsername.trim();
        _dropCode();
        if (who.contains('@')) {
          try {
            await _db.auth.signInWithPassword(email: who, password: password);
          } on AuthException catch (e) {
            if (e.code != 'email_not_confirmed') rethrow;
            try { await _db.auth.resend(type: OtpType.signup, email: who); } on AuthException catch (e) { if (e.code != 'over_email_send_rate_limit') rethrow; } // μόλις στάλθηκε
            _dropCode();
            waitsForEmail = true;
            return null;
          }
        } else {
          final r = (await _db.functions.invoke('login', body: {'username': who.toLowerCase(), 'password': password})).data as Map;
          await _db.auth.setSession('${r['refresh_token']}', accessToken: '${r['access_token']}');
        }
        if (!needsCode) await load();
        return null;
      });

  Future<String?> setUsername(String name) => _try(() async { username = '${await _db.rpc<dynamic>('set_username', params: {'p_name': name})}'; return null; });

  /// Ξαναμπαίνει με τον κωδικό πρόσβασης, και με τον 6ψήφιο όπου υπάρχει δεύτερο βήμα. Σε χωριστή σύνδεση:
  /// με λάθος κωδικό η εφαρμογή μένει όπως ήταν.
  Future<bool> _checkPassword(String password, String code) async {
    final c = _separate();
    try {
      await c.auth.signInWithPassword(email: email!, password: password);
      if (_lacksCode(c)) await _verify(c, code);
      await _take(c);
      return true;
    } on AuthException catch (e) {
      if (e.code == 'invalid_credentials') return false;
      rethrow;
    } finally {
      await c.dispose();
    }
  }
  SupabaseClient _separate() => SupabaseClient(_url, _key, authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit, autoRefreshToken: false));

  /// Ζητάει πρώτα τον τωρινό: ένα ξεκλείδωτο κινητό δεν φτάνει για να αλλάξει ο κωδικός. Οι άλλες συσκευές αποσυνδέονται.
  /// [code]: ο 6ψήφιος από το κινητό, όπου υπάρχει δεύτερο βήμα.
  Future<String?> changePassword(String now, String next, {String code = ''}) => _try(() async {
        if (!await _checkPassword(now, code)) return 'Ο τωρινός κωδικός δεν είναι σωστός.';
        await _db.auth.updateUser(UserAttributes(password: next));
        await _db.auth.signOut(scope: SignOutScope.others);
        return null;
      });

  /// Διαγράφει τον λογαριασμό από τη βάση. Δεν αναιρείται. Η αποσύνδεση γίνεται μετά, από το AppState.deleteAccount.
  Future<String?> deleteAccount(String password, {String code = ''}) => _try(() async {
        if (!await _checkPassword(password, code)) return 'Ο κωδικός δεν είναι σωστός.';
        await _db.rpc<dynamic>('delete_account');
        return null;
      });

  /// Μόνο ο admin: σβήνει από τη βάση την ομάδα και ό,τι έχει ανέβει. Δεν αναιρείται. Οι συσκευές κρατούν όσα έχουν.
  Future<String?> deleteFamily(String password, {String code = ''}) => _try(() async {
        if (!await _checkPassword(password, code)) return 'Ο κωδικός δεν είναι σωστός.';
        await _db.rpc<dynamic>('delete_household');
        await load();
        return null;
      });

  Future<String?> signOut() => _try(() async { _dropCode(); await _db.auth.signOut(scope: SignOutScope.local); return null; });

  // ---------- ομάδα ----------
  Future<void> load() async {
    try { await _load(); } on PostgrestException catch (e) {
      // το δεύτερο βήμα άνοιξε από άλλη συσκευή και η Supabase έκλεισε αυτή τη σύνδεση: η ανανέωση το φέρνει εδώ,
      // και η εφαρμογή ζητάει σύνδεση από την αρχή
      if (_lacksStep(e)) { try { await _db.auth.refreshSession(); } catch (x) { debugPrint('cloud: $x'); } }
      rethrow;
    }
  }
  /// Σε ερώτηση μιας γραμμής η βιβλιοθήκη δίνει όλη την απάντηση ως κείμενο, όχι σκέτο το μήνυμα
  static bool _lacksStep(PostgrestException e) => e.message.contains('second_step_needed');
  Future<void> _load() async {
    if (username == null && signedIn) username = (await _db.from('profiles').select('username').maybeSingle())?['username'] as String?;
    final h = await _db.from('households').select('id, name').maybeSingle();
    if (h == null) { _clear(); loaded = true; return; }
    final m = await _db.from('members').select('user_id, name, role, access').order('joined_at');
    final v = {for (final r in await _db.from('member_views').select('user_id, accounts, items, person')) '${r['user_id']}': r};
    // μόνο ο admin παίρνει προσκλήσεις· για τα μέλη η λίστα έρχεται άδεια
    final i = await _db.from('invites').select('id, access, expires_at').isFilter('used_at', null).gt('expires_at', DateTime.now().toUtc().toIso8601String()).order('created_at');
    familyId = '${h['id']}';
    familyName = '${h['name']}';
    members = [for (final r in m) Member.of(r, v['${r['user_id']}'])]..sort((a, b) => (b.admin ? 1 : 0) - (a.admin ? 1 : 0));
    invites = [for (final r in i) Invite(id: '${r['id']}', seesAll: r['access'] == 'all', expires: DateTime.parse('${r['expires_at']}').toLocal())];
    loaded = true;
    _keepNames();
  }

  Future<String?> refresh() => _try(() async { await load(); return null; });

  Future<String?> createFamily(String name, String myName) => _try(() async {
        await _db.rpc<dynamic>('create_household', params: {'p_name': name.trim(), 'p_my_name': myName.trim()});
        await load();
        return null;
      });

  Future<String?> join(String code, String myName) => _try(() async {
        await _db.rpc<dynamic>('join_household', params: {'p_code': code, 'p_my_name': myName.trim()});
        await load();
        return null;
      });

  /// Νέος κωδικός πρόσκλησης, π.χ. «ABCDE-FGH23». Φαίνεται μόνο τώρα.
  Future<({String? code, String? error})> invite({required bool seesAll}) async {
    String? code;
    final err = await _try(() async {
      final c = '${await _db.rpc<dynamic>('create_invite', params: {'p_access': seesAll ? 'all' : 'own'})}';
      code = '${c.substring(0, 5)}-${c.substring(5)}';
      await load();
      return null;
    });
    return (code: code, error: code == null ? err : null);
  }

  Future<String?> cancelInvite(Invite i) => _try(() async { await _db.from('invites').delete().eq('id', i.id); await load(); return null; });

  Future<String?> setSeesAll(Member m, bool all) => _try(() async {
        await _db.from('members').update({'access': all ? 'all' : 'own'}).eq('user_id', m.userId);
        await load();
        return null;
      });

  Future<String?> renameFamily(String name) => _try(() async {
        await _db.from('households').update({'name': name.trim()}).eq('id', familyId!);
        await load();
        return null;
      });

  /// Μόνο ο admin. [person]: πώς λέγεται πια στις κινήσεις.
  Future<String?> renameMember(Member m, String name, {required String person}) => _try(() async {
        await _db.rpc<dynamic>('rename_member', params: {'p_user': m.userId, 'p_name': name.trim(), 'p_person': person});
        await load();
        return null;
      });

  /// Τι βλέπει ένα μέλος που δεν βλέπει όλα
  Future<String?> setView(Member m, {required List<String> accounts, required List<String> items, required String person}) => _try(() async {
        await _db.from('member_views').upsert({'household_id': familyId, 'user_id': m.userId, 'accounts': accounts, 'items': items, 'person': person});
        await load();
        return null;
      });

  /// Ο admin αφαιρεί μέλος, ή ένα μέλος αποχωρεί
  Future<String?> remove(Member m) => _try(() async { await _db.from('members').delete().eq('user_id', m.userId); await load(); return null; });

  // ---------- εγγραφές (για τον συγχρονισμό, sync.dart) ----------
  static const _page = 500;

  /// Ό,τι άλλαξε μετά το [after], με τη σειρά που άλλαξε
  Future<List<CloudRecord>> pull(String family, int after) async {
    final out = <CloudRecord>[];
    while (true) {
      final rows = await _db.rpc<dynamic>('pull_records', params: {'p_household': family, 'p_after': after, 'p_limit': _page}) as List;
      for (final r in rows.cast<Map>()) { out.add((key: '${r['key']}', data: r['data'], deleted: r['deleted'] == true, rev: (r['rev'] as num).toInt())); }
      if (rows.length < _page) return out;
      after = out.last.rev;
    }
  }

  /// Ποια από αυτά δεν μου επιτρέπονται πια, π.χ. κίνηση που ο admin την έγραψε σε άλλον
  Future<List<String>> hidden(String family, List<String> keys) async =>
      [for (final k in await _db.rpc<dynamic>('hidden_records', params: {'p_household': family, 'p_keys': keys}) as List) '$k'];

  /// Δραστηριότητα. [after]: τα νεότερα, με τη σειρά που έγιναν. Αλλιώς τα τελευταία, από το πιο πρόσφατο ([before]: τα παλαιότερα από αυτό).
  /// Όσα μπήκαν με το πρώτο ανέβασμα δεν είναι κινήσεις κανενός.
  Future<List<Activity>> activity(String family, {int? after, int? before, String? user, int limit = 50}) async {
    var q = _db.from('history').select('id, key, kind, before, after, user_id, user_name, origin, at').eq('household_id', family).neq('origin', 'import');
    if (after != null) q = q.gt('id', after);
    if (before != null) q = q.lt('id', before);
    if (user != null) q = q.eq('user_id', user);
    return [for (final r in await q.order('id', ascending: after != null).limit(limit)) Activity.of(r)];
  }

  /// Στέλνει αλλαγές: {key, data (null για διαγραφή), new}. Επιστρέφει όσες δεν πέρασαν.
  Future<List<Refused>> push(String family, List<Map<String, dynamic>> changes, {bool import = false}) async {
    final r = await _db.rpc<dynamic>('push_records', params: {'p_household': family, 'p_changes': changes, 'p_import': import});
    return [for (final x in r as List) (key: '${(x as Map)['key']}', why: '${x['why']}')];
  }
}

bool isOffline(Object e) => e is SocketException || e is HandshakeException || e is TimeoutException || e is AuthRetryableFetchException || '$e'.contains('ClientException');

/// Τα λάθη σε απλά ελληνικά
String cloudError(Object e) {
  // έφτασε στον server και απέτυχε εκεί: η βιβλιοθήκη δίνει το ίδιο είδος λάθους και όταν λείπει το ίντερνετ, αλλά χωρίς αριθμό
  if (e is AuthRetryableFetchException && e.statusCode != null) {
    return e.message.contains(RegExp(r'sending .*email', caseSensitive: false))
        ? 'Το email δεν στάλθηκε. Δεν φταίει η σύνδεσή σας, το πρόβλημα είναι στην αποστολή. Ξαναδοκιμάστε αργότερα.'
        : 'Η υπηρεσία δεν απαντάει σωστά αυτή τη στιγμή. Δεν φταίει η σύνδεσή σας. Ξαναδοκιμάστε σε λίγο.';
  }
  if (isOffline(e)) {
    return 'Δεν υπάρχει σύνδεση στο ίντερνετ. Ξαναδοκιμάστε σε λίγο.';
  }
  if (e is FunctionException) {
    return switch (e.status) {
      400 || 401 => 'Το username ή ο κωδικός δεν είναι σωστά. Αν δεν έχετε επιβεβαιώσει ακόμα το email σας, συνδεθείτε με αυτό.',
      429 => 'Έγιναν πολλές προσπάθειες. Ξαναδοκιμάστε σε 15 λεπτά, ή συνδεθείτε με το email σας.',
      _ => 'Η σύνδεση με username δεν λειτουργεί αυτή τη στιγμή. Συνδεθείτε με το email σας.',
    };
  }
  final code = e is AuthException ? e.code : e is PostgrestException ? (Cloud._lacksStep(e) ? 'second_step_needed' : e.message) : null;
  return switch (code) {
    'invalid_credentials' => 'Το email ή ο κωδικός δεν είναι σωστά.',
    'email_not_confirmed' => 'Δεν έχει επιβεβαιωθεί το email. Συνδεθείτε με αυτό, για να σας στείλουμε κωδικό.',
    'second_step_needed' || 'insufficient_aal' => 'Χρειάζεται και ο κωδικός από την εφαρμογή κωδικών του κινητού σας.',
    'mfa_verification_failed' || 'mfa_challenge_expired' => 'Ο 6ψήφιος κωδικός δεν είναι σωστός. Γράψτε αυτόν που δείχνει τώρα η εφαρμογή κωδικών.',
    'otp_expired' => 'Ο κωδικός από το email δεν είναι σωστός ή έχει λήξει.',
    'user_already_exists' || 'email_exists' => 'Υπάρχει ήδη λογαριασμός με αυτό το email. Πατήστε «Σύνδεση».',
    'weak_password' => 'Ο κωδικός είναι πολύ εύκολος. $passwordHint',
    'email_address_invalid' || 'validation_failed' => 'Το email δεν είναι σωστό.',
    'email_address_not_authorized' => 'Δεν μπορεί να σταλεί email σε αυτή τη διεύθυνση ακόμα.',
    'over_email_send_rate_limit' || 'over_request_rate_limit' => 'Έγιναν πολλές προσπάθειες. Ξαναδοκιμάστε σε λίγο.',
    'same_password' => 'Ο νέος κωδικός είναι ίδιος με τον τωρινό.',
    'username_taken' => 'Αυτό το username το έχει ήδη άλλος.',
    'bad_code' => 'Ο κωδικός πρόσκλησης δεν ισχύει. Ζητήστε νέον από τον διαχειριστή.',
    'delete_group_first' => 'Είστε διαχειριστής ομάδας. Διαγράψτε πρώτα την ομάδα.',
    'already_member' => 'Είστε ήδη σε μια ομάδα.',
    'too_many_invites' => 'Υπάρχουν ήδη 10 ανοιχτές προσκλήσεις. Ακυρώστε κάποια πρώτα.',
    _ => 'Κάτι δεν πήγε καλά. Ξαναδοκιμάστε σε λίγο.',
  };
}
