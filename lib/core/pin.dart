// HomeFlow · PIN (ίδιος τρόπος με το παλιό HomeFlow: PBKDF2-SHA256, 150.000 επαναλήψεις)
// Έτσι ένα PIN που μπήκε στο παλιό HomeFlow δουλεύει και εδώ, και το αντίστροφο.
// Το PIN κλειδώνει την οθόνη. Δεν κρυπτογραφεί το αρχείο.
import 'dart:convert';
import 'dart:math';


import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

const pinIterations = 150000;

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// PBKDF2-HMAC-SHA256, 32 bytes. Το salt είναι το κείμενο του salt (hex) σε UTF-8, όπως στο παλιό.
String pbkdf2Hex(String pin, String salt, [int iterations = pinIterations]) {
  final hmac = Hmac(sha256, utf8.encode(pin));
  final block = Uint8List.fromList([...utf8.encode(salt), 0, 0, 0, 1]);
  var u = hmac.convert(block).bytes;
  final out = Uint8List.fromList(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) { out[j] ^= u[j]; }
  }
  return _hex(out);
}

/// Σε άλλο νήμα, για να μην «παγώνει» η οθόνη
Future<String> pinHash(String pin, String salt) => compute((List<String> a) => pbkdf2Hex(a[0], a[1]), [pin, salt]);

final _rnd = Random.secure();
String newSalt() => _hex(List.generate(16, (_) => _rnd.nextInt(256)));
String newRecoveryCode() => List.generate(8, (_) => _rnd.nextInt(10)).join();

Future<bool> checkPin(Map<String, dynamic>? p, String pin) async => p != null && await pinHash(pin, p['salt'] as String) == p['hash'];
Future<bool> checkRecovery(Map<String, dynamic>? p, String code) async =>
    p != null && await pinHash(code.replaceAll(RegExp(r'\D'), ''), p['rsalt'] as String) == p['rhash'];

const easyPins = ['0000', '1234', '1111', '4321'];
