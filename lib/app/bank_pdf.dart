// NIKOnomy · Οι γραμμές κειμένου ενός PDF (PDFium, ίδιο σε όλες τις συσκευές). Το PDF μένει στη συσκευή.
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../data/bank_statement.dart';

/// [askPassword]: ζητά τον κωδικό αν το PDF είναι κλειδωμένο· null = «Ακύρωση» (επιστρέφει null)
Future<List<String>?> pdfLines(Uint8List bytes, {Future<String?> Function()? askPassword, String? tmpPath}) async {
  await pdfrxInitialize(tmpPath: tmpPath ?? (await getTemporaryDirectory()).path);
  var canceled = false;
  final PdfDocument doc;
  try {
    doc = await PdfDocument.openData(bytes, passwordProvider: () async {
      final p = await askPassword?.call();
      canceled = p == null;
      return p;
    });
  } catch (_) {
    if (canceled) return null;
    throw BankPdfError('Αυτό το αρχείο δεν είναι PDF ή είναι χαλασμένο.');
  }
  try {
    return [
      for (final p in doc.pages) ...?(await p.loadText())?.fullText.split(RegExp(r'\r?\n')),
    ];
  } finally {
    await doc.dispose();
  }
}
