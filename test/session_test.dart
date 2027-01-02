// Η σύνδεση μένει στον ασφαλή χώρο της συσκευής, ποτέ σε αρχείο
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/data/secrets.dart';
import 'package:homeflow/data/storage.dart';
import 'package:path/path.dart' as p;

class Broken extends MemorySecrets {
  @override
  Future<String?> read(String key) async => throw 'κλειδωμένο';
  @override
  Future<void> write(String key, String value) async => throw 'κλειδωμένο';
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('nk-session-'));
  tearDown(() => dir.deleteSync(recursive: true));
  File config() => File(p.join(dir.path, 'config.json'));

  test('γράφεται, ανανεώνεται, ξαναδιαβάζεται και σβήνεται', () async {
    final box = MemorySecrets(), a = Storage.at(dir.path, secrets: box);
    a.session = null;
    expect(config().existsSync(), isFalse); // χωρίς λογαριασμό δεν αγγίζει τίποτα
    a.session = 'mystiko-1';
    a.session = 'mystiko-2';
    await a.sessionSaved;
    expect(box.values.values, ['mystiko-2']);
    expect(config().readAsStringSync(), isNot(contains('mystiko')));
    final b = Storage.at(dir.path, secrets: box);
    expect(b.session, isNull);
    await b.openSession();
    expect(b.session, 'mystiko-2');
    b.session = null;
    await b.sessionSaved;
    expect((box.values.length, b.cfg('sessionKey')), (0, null));
    // έξοδος και νέα σύνδεση αμέσως μετά
    b.session = 'x';
    b.session = null;
    b.session = 'y';
    await b.sessionSaved;
    expect(box.values, {b.cfg('sessionKey'): 'y'});
  });

  test('από παλιά έκδοση: φεύγει από το config.json χωρίς νέα σύνδεση', () async {
    config().writeAsStringSync('{"family": true, "cloudSession": "mystiko"}');
    final box = MemorySecrets(), a = Storage.at(dir.path, secrets: box);
    await a.openSession();
    expect((a.session, a.cfg('family'), box.values.values.single), ('mystiko', true, 'mystiko'));
    expect(config().readAsStringSync(), isNot(contains('mystiko')));
  });

  test('δύο αντίγραφα της εφαρμογής με τον ίδιο ασφαλή χώρο δεν μπλέκονται', () async {
    final box = MemorySecrets(), a = Storage.at(p.join(dir.path, 'a'), secrets: box), b = Storage.at(p.join(dir.path, 'b'), secrets: box);
    a.session = 'a';
    b.session = 'b';
    b.session = null;
    await Future.wait([a.sessionSaved, b.sessionSaved]);
    expect(box.values.values, ['a']);
  });

  test('αν ο ασφαλής χώρος δεν ανοίγει, δεν γράφεται πουθενά και ζητάει σύνδεση', () async {
    config().writeAsStringSync('{"cloudSession": "mystiko"}');
    final a = Storage.at(dir.path, secrets: Broken());
    await a.openSession();
    expect(a.session, 'mystiko'); // ως να κλείσει
    expect(config().readAsStringSync(), isNot(contains('mystiko')));
    final b = Storage.at(dir.path, secrets: Broken());
    await b.openSession();
    expect(b.session, isNull);
  });
}
