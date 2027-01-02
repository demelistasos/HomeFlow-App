// NIKOnomy · Ο ασφαλής χώρος της συσκευής, για τη σύνδεση του λογαριασμού
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class Secrets {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  /// Ό,τι έμεινε από παλιά εγκατάσταση: στο iPhone ο ασφαλής χώρος δεν σβήνεται μαζί με την εφαρμογή
  Future<void> clear();
}

/// iPhone, iPad και Mac: Keychain. Android: Keystore. Windows: κρυπτογράφηση με τον λογαριασμό του χρήστη (DPAPI).
class DeviceSecrets implements Secrets {
  const DeviceSecrets();
  static const _store = FlutterSecureStorage(
    // μένει σε αυτή τη συσκευή: όχι στο iCloud, όχι σε αντίγραφο που ανοίγει σε άλλη
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
    // το νεότερο Keychain θέλει υπογραφή από λογαριασμό Apple, που η εφαρμογή του Mac δεν έχει ακόμα
    mOptions: MacOsOptions(accessibility: KeychainAccessibility.first_unlock_this_device, usesDataProtectionKeychain: false),
  );
  @override
  Future<String?> read(String key) => _store.read(key: key);
  @override
  Future<void> write(String key, String value) => _store.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _store.delete(key: key);
  @override
  Future<void> clear() => _store.deleteAll();
}

/// Για τις δοκιμές: στη μνήμη
class MemorySecrets implements Secrets {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async { values[key] = value; }
  @override
  Future<void> delete(String key) async { values.remove(key); }
  @override
  Future<void> clear() async { values.clear(); }
}
