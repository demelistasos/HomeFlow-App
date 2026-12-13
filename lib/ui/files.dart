// HomeFlow · Αποθήκευση, άνοιγμα και κοινοποίηση αρχείων (PDF, Excel, συνημμένα)
// Στον υπολογιστή: «Αποθήκευση ως…» και μετά ανοίγει μόνο του. Στο κινητό: κοινοποίηση (αποθήκευση,
// email, Drive, εκτύπωση από την εφαρμογή που θα διαλέξετε).
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/storage.dart';

/// Ασφαλές όνομα αρχείου (χωρίς χαρακτήρες που δεν επιτρέπουν τα Windows)
String safeFileName(String n) => n.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

/// Ανοίγει ένα αρχείο με το πρόγραμμα του συστήματος (PDF, Excel, φωτογραφία…).
/// Επιστρέφει μήνυμα λάθους ή null.
Future<String?> openFile(String path) async {
  if (!File(path).existsSync()) return 'Το αρχείο δεν βρέθηκε.';
  try {
    if (isDesktop) {
      final ok = await launchUrl(Uri.file(path));
      return ok ? null : 'Δεν βρέθηκε πρόγραμμα για να ανοίξει αυτό το αρχείο.';
    }
    await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    return null;
  } catch (e) {
    return 'Δεν άνοιξε: $e';
  }
}

/// Ανοίγει έναν φάκελο (μόνο στον υπολογιστή)
Future<void> openDir(String dir) async {
  Directory(dir).createSync(recursive: true);
  await launchUrl(Uri.directory(dir));
}

/// Αποτέλεσμα αποθήκευσης: πού γράφτηκε, ή το λάθος. canceled = πατήθηκε «Άκυρο».
class SaveResult {
  SaveResult({this.path, this.error, this.canceled = false});
  final String? path, error;
  final bool canceled;
  bool get ok => path != null;
}

String _busy(Object e) => e is FileSystemException
    ? 'Το αρχείο είναι ανοιχτό σε άλλο πρόγραμμα ή ο φάκελος δεν επιτρέπει αποθήκευση. Κλείστε το ή διαλέξτε άλλο φάκελο.'
    : 'Δεν αποθηκεύτηκε: $e';

/// Στον υπολογιστή ρωτάει πού θα αποθηκευτεί και το ανοίγει. Στο κινητό το κοινοποιεί.
Future<SaveResult> saveAndOpen(Uint8List bytes, String name, {required String ext, String? dialogTitle}) async {
  name = safeFileName(name);
  if (!isDesktop) {
    try {
      final dir = await getTemporaryDirectory();
      final f = File(p.join(dir.path, name))..writeAsBytesSync(bytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: name));
      return SaveResult(path: f.path);
    } catch (e) {
      return SaveResult(error: _busy(e));
    }
  }
  String path;
  try {
    final uri = await FilePicker.saveFile(dialogTitle: dialogTitle ?? 'Αποθήκευση', fileName: name, bytes: bytes, windowsOptions: WindowsOptions(saveExtensions: [ext]));
    if (uri == null) return SaveResult(canceled: true);
    path = uri.toFilePath();
    // για σιγουριά: αν για κάποιο λόγο δεν γράφτηκε, το γράφουμε εμείς
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() != bytes.length) file.writeAsBytesSync(bytes);
  } catch (e) {
    return SaveResult(error: _busy(e));
  }
  await openFile(path);
  return SaveResult(path: path);
}
