// HomeFlow · Ημερολόγιο σφαλμάτων
// Στις κανονικές εκδόσεις, όταν «σκάσει» κάτι στη σχεδίαση, το Flutter δείχνει γκρι οθόνη χωρίς εξήγηση.
// Εδώ: (1) το λάθος γράφεται στο «σφάλματα.log» (Ρυθμίσεις → Έκδοση), (2) αντί για γκρι φαίνεται μήνυμα.
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'updater.dart' show appVersion;

String? _logFile;

String errorLogFile(String configDir) => '$configDir${Platform.pathSeparator}σφάλματα.log';

/// Το ημερολόγιο μπορεί να σταλεί σε άλλον: τα λάθη ανάγνωσης γράφονται χωρίς το κομμάτι του αρχείου που δεν διαβάστηκε (έχει ποσά και ονόματα)
String logText(Object e) => e is FormatException ? 'FormatException: ${e.message.split('\n').first}' : '$e';

void logError(Object e, StackTrace? st, [String where = '']) {
  final f = _logFile;
  if (f == null) return;
  try {
    final file = File(f);
    // κρατάμε μόνο τα τελευταία (~200 KB)
    if (file.existsSync() && file.lengthSync() > 200 * 1024) {
      final t = file.readAsStringSync();
      file.writeAsStringSync(t.substring(t.length - 100 * 1024));
    }
    final now = DateTime.now().toIso8601String().substring(0, 19);
    final stack = '${st ?? ''}'.split('\n').where((l) => l.trim().isNotEmpty).take(14).join('\n');
    file.writeAsStringSync('$now [$appVersion · ${Platform.operatingSystem}]${where.isEmpty ? '' : ' $where'}\n${logText(e)}\n$stack\n\n', mode: FileMode.append);
  } catch (_) {}
}

/// Ξεκινά την καταγραφή λαθών (στο main, πριν από το runApp)
void installErrorLog(String configDir) {
  _logFile = errorLogFile(configDir);
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
    logError(d.exception is FormatException ? d.exception : d.exceptionAsString(), d.stack, d.context?.toString() ?? '');
  };
  PlatformDispatcher.instance.onError = (e, st) {
    logError(e, st, 'εκτός σχεδίασης');
    return true;
  };
  if (kReleaseMode) {
    ErrorWidget.builder = (d) => Material(
          color: Colors.transparent,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                '⚠️ Κάτι δεν εμφανίστηκε σωστά εδώ.\n'
                'Πατήστε μια άλλη καρτέλα και ξαναγυρίστε. Το λάθος γράφτηκε στο ημερολόγιο σφαλμάτων '
                '(Ρυθμίσεις → Έκδοση), για να διορθωθεί.\n\n${d.exceptionAsString().split('\n').first}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: Color(0xFF6B5B3E)),
              ),
            ),
          ),
        );
  }
}
