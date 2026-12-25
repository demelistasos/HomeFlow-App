// HomeFlow · Συντομεύσεις πληκτρολογίου: Ctrl στα Windows, ⌘ στο Mac
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

SingleActivator cmdKey(LogicalKeyboardKey key, {bool? mac}) {
  final m = mac ?? Platform.isMacOS;
  return SingleActivator(key, control: !m, meta: m);
}

/// Τα κείμενα γράφονται με «Ctrl+K»· στο Mac φαίνονται ως «⌘K»
String keyText(String s, {bool? mac}) => mac ?? Platform.isMacOS ? s.replaceAll(RegExp(r'Ctrl[+ ]'), '⌘') : s;
