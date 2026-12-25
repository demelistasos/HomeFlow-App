// Συντομεύσεις: Ctrl στα Windows, ⌘ στο Mac
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/keys.dart';

void main() {
  test('στο Mac οι συντομεύσεις είναι με ⌘', () {
    final m = cmdKey(LogicalKeyboardKey.keyK, mac: true), w = cmdKey(LogicalKeyboardKey.keyK, mac: false);
    expect((m.meta, m.control), (true, false));
    expect((w.meta, w.control), (false, true));
    expect(keyText('ή Ctrl+K και Ctrl K', mac: true), 'ή ⌘K και ⌘K');
    expect(keyText('Ctrl+K', mac: false), 'Ctrl+K');
  });
}
