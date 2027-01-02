// HomeFlow · Εξαγωγές: συγκεντρωτικό Excel, κινήσεις σε Excel, PDF του μήνα
// και η αυτόματη σύνοψη στον φάκελο «Μηνιαίες συνόψεις» (κλείσιμο μήνα)
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../app/state.dart';
import '../core/format.dart';
import '../data/db.dart';
import '../data/phase5.dart';
import '../data/storage.dart';
import '../data/xlsx.dart';
import 'files.dart';
import 'report_pdf.dart';

/// Ποια χρονιά βγαίνει στο Excel, ανάλογα με τη σελίδα (όπως στο παλιό)
int excelYearFor(AppState app) => switch (app.page) {
      'home' => app.year,
      'year' => app.yearView,
      'list' => app.listFilter.year != 0 ? app.listFilter.year : now.year,
      'tax' => app.taxYear,
      'rent' => app.declYear,
      _ => now.year,
    };

void _report(AppState app, SaveResult r, String okMsg) {
  if (r.ok) {
    app.toast(isDesktop ? okMsg : 'Έτοιμο ✓');
  } else if (r.error != null) {
    app.toast(r.error!);
  }
}

/// «📊 Excel»: όλη η χρονιά σε ένα αρχείο, ανοίγει στο φύλλο της σελίδας όπου είστε
Future<void> exportSummary(AppState app) async {
  final db = app.db;
  if (db == null) return;
  final year = excelYearFor(app);
  final book = db.summaryBook(year, app.page, declTab: app.tabs['rent'] == 'decl', backup: app.backup);
  final r = await saveAndOpen(buildXlsx(book), xlsxName(year), ext: 'xlsx', dialogTitle: 'Αποθήκευση Excel');
  _report(app, r, 'Το Excel αποθηκεύτηκε και ανοίγει…');
}

/// Μία λίστα κινήσεων σε Excel
Future<void> exportTx(AppState app, List<J> list, String title, String name) async {
  final db = app.db;
  if (db == null) return;
  final sorted = [...list]..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
  final r = await saveAndOpen(buildXlsx(db.txBook(sorted, title)), name, ext: 'xlsx', dialogTitle: 'Αποθήκευση Excel');
  _report(app, r, 'Το Excel αποθηκεύτηκε και ανοίγει…');
}

/// «📄 PDF μήνα»: μία σελίδα με τη σύνοψη του μήνα, για αρχείο ή για τον λογιστή
Future<void> exportMonthPdf(AppState app, [int? year, int? month]) async {
  final db = app.db;
  if (db == null) return;
  final y = year ?? app.year, m = month ?? app.month;
  final Uint8List bytes;
  try {
    bytes = await monthReportPdf(db, db.monthReport(y, m, backup: app.backup));
  } catch (e) {
    app.toast('Δεν φτιάχτηκε το PDF: $e');
    return;
  }
  final r = await saveAndOpen(bytes, 'NIKOnomy ${months[m - 1]} $y.pdf', ext: 'pdf', dialogTitle: 'Αποθήκευση PDF');
  _report(app, r, 'Αποθηκεύτηκε: ${r.path}');
}

/// Κλείσιμο μήνα: το PDF μπαίνει μόνο του στον φάκελο «Μηνιαίες συνόψεις» (και στα δεύτερα αντίγραφα)
Future<({String? path, String? error, List<String> copies})> archiveMonthPdf(AppState app, String s) async {
  final db = app.db;
  if (db == null) return (path: null, error: 'Δεν υπάρχουν δεδομένα.', copies: const <String>[]);
  try {
    final y = int.parse(s.substring(0, 4)), m = int.parse(s.substring(5));
    final bytes = await monthReportPdf(db, db.monthReport(y, m, backup: app.backup));
    return app.storage.archiveMonth(bytes, monthPdfName(s));
  } catch (e) {
    return (path: null, error: 'Δεν φτιάχτηκε το PDF: $e', copies: const <String>[]);
  }
}

/// Ολόκληρο αντίγραφο των στοιχείων, όπου διαλέξει ο χρήστης
Future<void> exportCopy(AppState app) async {
  final bytes = Uint8List.fromList(utf8.encode(jsonEncode(app.db!.data)));
  try {
    final uri = await FilePicker.saveFile(fileName: 'NIKOnomy-αντίγραφο-${todayStr()}.json', bytes: bytes, mimeType: 'application/json', dialogTitle: 'Αποθήκευση αντιγράφου');
    if (uri != null) app.toast('Το αντίγραφο αποθηκεύτηκε ✓');
  } catch (e) {
    app.toast('Δεν αποθηκεύτηκε: $e');
  }
}
