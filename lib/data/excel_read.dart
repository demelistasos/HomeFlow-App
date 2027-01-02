// NIKOnomy · Διαβάζει αρχεία Excel: τα παλιά .xls (και όσα έχουν κωδικό) και τα .xlsx.
//
// Κρατάει μόνο ό,τι χρειάζεται η εισαγωγή: τιμές κελιών (όχι τύπους) και σχόλια.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

/// Μήνυμα για τον χρήστη όταν το αρχείο δεν διαβάζεται
class ExcelError implements Exception {
  const ExcelError(this.message, {this.password = false});
  final String message;
  /// Ανοίγει μόνο με κωδικό
  final bool password;
  @override
  String toString() => message;
}

class XlSheet {
  XlSheet(this.name);
  final String name;
  /// (γραμμή, στήλη) από το 0 → κείμενο ή αριθμός
  final cells = <(int, int), Object>{};
  final notes = <(int, int), String>{};
  int rows = 0, cols = 0;
  /// Οι ημερομηνίες μετράνε από το 1904 (παλιό Excel για Mac)
  bool date1904 = false;

  /// Οι γραμμές γίνονται στήλες
  XlSheet flipped() {
    final s = XlSheet(name)..date1904 = date1904;
    for (final e in cells.entries) { s.put(e.key.$2, e.key.$1, e.value); }
    for (final e in notes.entries) { s.notes[(e.key.$2, e.key.$1)] = e.value; }
    return s;
  }

  void put(int r, int c, Object v) {
    cells[(r, c)] = v;
    rows = math.max(rows, r + 1);
    cols = math.max(cols, c + 1);
  }

  String text(int r, int c) => switch (cells[(r, c)]) { null => '', final double d => d == d.roundToDouble() ? '${d.toInt()}' : '$d', final v => '$v'.trim() };
}

const _broken = ExcelError('Αυτό το αρχείο δεν είναι Excel ή είναι χαλασμένο.');

List<XlSheet> readExcel(Uint8List b, {String? password}) {
  try {
    if (b.length > 8 && b[0] == 0xD0 && b[1] == 0xCF) return _Xls(_ole(b), password).read();
    if (b.length > 4 && b[0] == 0x50 && b[1] == 0x4B) return _xlsx(b);
  } on ExcelError {
    rethrow;
  } catch (_) {
    throw _broken;
  }
  throw _broken;
}

// ======================= .xlsx =======================
List<XlSheet> _xlsx(Uint8List b) {
  final zip = ZipDecoder().decodeBytes(b);
  XmlDocument? doc(String path) {
    final f = zip.findFile(path);
    return f == null ? null : XmlDocument.parse(utf8.decode(f.readBytes()!));
  }
  Iterable<XmlElement> all(XmlNode n, String tag) => n.descendants.whereType<XmlElement>().where((e) => e.name.local == tag);
  String? attr(XmlElement e, String name) => e.attributes.where((a) => a.name.local == name).firstOrNull?.value;
  // κείμενο χωρίς τη φωνητική γραφή (rPh)
  String text(XmlElement e) => all(e, 't').where((t) => !t.ancestors.whereType<XmlElement>().any((a) => a.name.local == 'rPh')).map((t) => t.innerText).join();
  /// Σχέσεις ενός αρχείου: id → (είδος, διαδρομή)
  Map<String, (String, String)> rels(String path) {
    final at = path.lastIndexOf('/'), dir = path.substring(0, at);
    final d = doc('$dir/_rels/${path.substring(at + 1)}.rels');
    if (d == null) return const {};
    return {
      for (final e in all(d, 'Relationship'))
        attr(e, 'Id')!: (attr(e, 'Type')!, Uri.parse('/$dir/').resolve(attr(e, 'Target')!).path.substring(1)),
    };
  }

  final book = doc('xl/workbook.xml');
  if (book == null) throw _broken;
  final sst = doc('xl/sharedStrings.xml');
  final strings = [if (sst != null) for (final e in all(sst, 'si')) text(e)];
  final links = rels('xl/workbook.xml');
  final d1904 = all(book, 'workbookPr').any((e) => const {'1', 'true'}.contains(attr(e, 'date1904')));
  final out = <XlSheet>[];
  for (final e in all(book, 'sheet')) {
    final path = links[e.attributes.where((a) => a.name.local == 'id').firstOrNull?.value]?.$2;
    final d = path == null ? null : doc(path);
    if (d == null) continue;
    final s = XlSheet(attr(e, 'name') ?? '')..date1904 = d1904;
    for (final c in all(d, 'c')) {
      final at = _cellRef(attr(c, 'r') ?? '');
      if (at == null) continue;
      final v = all(c, 'v').firstOrNull?.innerText;
      final Object? x = switch (attr(c, 't')) {
        's' => strings[int.parse(v!)],
        'inlineStr' => text(c),
        'str' => v,
        'b' || 'e' => null,
        _ => v == null ? null : double.tryParse(v),
      };
      if (x != null && x != '') s.put(at.$1, at.$2, x);
    }
    for (final (type, p) in rels(path!).values) {
      final n = type.endsWith('/comments') ? doc(p) : null;
      if (n == null) continue;
      for (final c in all(n, 'comment')) {
        final at = _cellRef(attr(c, 'ref') ?? '');
        if (at != null) s.notes[at] = text(c);
      }
    }
    out.add(s);
  }
  return out;
}

(int, int)? _cellRef(String ref) {
  final m = RegExp(r'^([A-Z]+)(\d+)$').firstMatch(ref);
  if (m == null) return null;
  return (int.parse(m[2]!) - 1, m[1]!.codeUnits.fold(0, (a, c) => a * 26 + c - 64) - 1);
}

// ======================= .xls: το «κουτί» OLE =======================
const _endOfChain = 0xFFFFFFFA; // από εδώ και πάνω δεν είναι τομέας

Uint8List _ole(Uint8List b) {
  final d = ByteData.sublistView(b);
  int u16(int o) => d.getUint16(o, Endian.little);
  int u32(int o) => d.getUint32(o, Endian.little);
  final size = 1 << u16(30), mini = 1 << u16(32), cutoff = u32(56);
  int at(int s) => (s + 1) * size;

  final difat = <int>[for (var i = 0; i < 109; i++) u32(76 + i * 4)];
  for (var s = u32(68), n = 0; s < _endOfChain && n < u32(72); n++) {
    for (var i = 0; i < size ~/ 4 - 1; i++) { difat.add(u32(at(s) + i * 4)); }
    s = u32(at(s) + size - 4);
  }
  final fat = <int>[for (final s in difat) if (s < _endOfChain) for (var i = 0; i < size ~/ 4; i++) u32(at(s) + i * 4)];

  Uint8List chain(int start, List<int> table, int len, Uint8List src, int Function(int) pos) {
    final out = BytesBuilder(copy: false);
    for (var s = start, n = 0; s < _endOfChain; s = table[s]) {
      if (n++ > table.length) throw _broken; // κύκλος
      out.add(Uint8List.sublistView(src, pos(s), math.min(pos(s) + len, src.length)));
    }
    return out.takeBytes();
  }

  final dir = chain(u32(48), fat, size, b, at), dd = ByteData.sublistView(dir);
  (int, int)? root, book;
  var locked = false;
  for (var o = 0; o + 128 <= dir.length; o += 128) {
    final n = dd.getUint16(o + 64, Endian.little);
    if (n < 2 || n > 64) continue;
    final name = String.fromCharCodes([for (var i = 0; i < n - 2; i += 2) dd.getUint16(o + i, Endian.little)]);
    final entry = (dd.getUint32(o + 116, Endian.little), dd.getUint32(o + 120, Endian.little));
    if (dir[o + 66] == 5) root = entry;
    if (name == 'Workbook') book = entry;
    if (name == 'EncryptedPackage') locked = true;
  }
  if (locked) throw const ExcelError('Αυτό το αρχείο .xlsx έχει κωδικό. Ανοίξτε το στο Excel, αποθηκεύστε ένα αντίγραφο χωρίς κωδικό και διαλέξτε εκείνο.');
  if (book == null) throw const ExcelError('Αυτό το αρχείο είναι από πολύ παλιό Excel. Ανοίξτε το και αποθηκεύστε το ως .xlsx.');
  final (start, len) = book;
  if (len >= cutoff) return Uint8List.sublistView(chain(start, fat, size, b, at), 0, len);
  final small = chain(root!.$1, fat, size, b, at);
  final miniFat = Uint32List.sublistView(chain(u32(60), fat, size, b, at));
  return Uint8List.sublistView(chain(start, miniFat, mini, small, (s) => s * mini), 0, len);
}

// ======================= .xls: οι εγγραφές BIFF8 =======================
class _Rec {
  _Rec(this.id, this.pos, this.data);
  final int id, pos;
  final Uint8List data;
  late final d = ByteData.sublistView(data);
  int u16(int o) => d.getUint16(o, Endian.little);
  int u32(int o) => d.getUint32(o, Endian.little);
}

class _Xls {
  _Xls(Uint8List raw, this.password) : b = Uint8List.fromList(raw);
  final Uint8List b;
  final String? password;
  final recs = <_Rec>[];

  static const _bof = 0x809, _eof = 0x0A, _filePass = 0x2F, _boundSheet = 0x85, _continue = 0x3C;
  /// Μένουν ακρυπτογράφητες και σε αρχείο με κωδικό
  static const _plain = {_bof, _filePass, 0xE1, 0x194, 0x195, 0x196, 0x138};

  List<XlSheet> read() {
    final d = ByteData.sublistView(b);
    _Rc4File? key;
    for (var o = 0; o + 4 <= b.length;) {
      final id = d.getUint16(o, Endian.little), len = d.getUint16(o + 2, Endian.little);
      if (o + 4 + len > b.length) break;
      final data = Uint8List.sublistView(b, o + 4, o + 4 + len);
      if (key != null && !_plain.contains(id)) key.apply(data, o + 4, skip: id == _boundSheet ? 4 : 0);
      final r = _Rec(id, o, data);
      if (id == _filePass) key = _Rc4File.open(r, password);
      recs.add(r);
      o += 4 + len;
    }
    if (recs.isEmpty || recs.first.id != _bof || recs.first.u16(0) != 0x600) {
      throw const ExcelError('Αυτό το αρχείο είναι από πολύ παλιό Excel. Ανοίξτε το και αποθηκεύστε το ως .xlsx.');
    }
    final at = {for (final (i, r) in recs.indexed) r.pos: i};
    var strings = <String>[];
    final out = <XlSheet>[];
    for (var i = 0; i < recs.length && recs[i].id != _eof; i++) {
      final r = recs[i];
      if (r.id == 0xFC) strings = _sst(i);
      if (r.id == _boundSheet && r.data[5] == 0) {
        final n = r.data[6], wide = r.data[7] & 1 == 1;
        final s = XlSheet(_chars(r.data, 8, n, wide));
        out.add(s);
        // τα φύλλα έρχονται μετά το SST, άρα διαβάζονται στο τέλος
        _starts[s] = at[r.u32(0)]!;
      }
    }
    final d1904 = recs.any((r) => r.id == 0x22 && r.data.length >= 2 && r.u16(0) == 1);
    for (final s in out) { s.date1904 = d1904; _sheet(s, _starts[s]!, strings); }
    return out;
  }

  final _starts = <XlSheet, int>{};

  static String _chars(Uint8List d, int o, int n, bool wide) =>
      String.fromCharCodes([for (var i = 0; i < n; i++) wide ? d[o + i * 2] | d[o + i * 2 + 1] << 8 : d[o + i]]);

  /// Όλα τα κείμενα του βιβλίου. Ένα κείμενο μπορεί να συνεχίζεται στην επόμενη εγγραφή.
  List<String> _sst(int i) {
    var r = recs[i], o = 8;
    final n = r.u32(4), out = <String>[];
    bool next() {
      if (i + 1 >= recs.length || recs[i + 1].id != _continue) return false;
      r = recs[++i];
      o = 0;
      return true;
    }
    int byte() {
      while (o >= r.data.length) { if (!next()) throw _broken; }
      return r.data[o++];
    }
    int word() => byte() | byte() << 8;
    for (var k = 0; k < n; k++) {
      final len = word();
      var flags = byte();
      final rich = flags & 8 != 0 ? word() : 0;
      final ext = flags & 4 != 0 ? word() | word() << 16 : 0;
      final codes = <int>[];
      while (codes.length < len) {
        if (o >= r.data.length) { if (!next()) throw _broken; flags = byte(); }
        codes.add(flags & 1 == 1 ? word() : byte());
      }
      for (var skip = rich * 4 + ext; skip > 0; skip--) { byte(); }
      out.add(String.fromCharCodes(codes));
    }
    return out;
  }

  static double _rk(int v) {
    final double x;
    if (v & 2 != 0) {
      x = (v.toSigned(32) >> 2).toDouble();
    } else {
      x = (ByteData(8)..setUint32(4, v & 0xFFFFFFFC, Endian.little)).getFloat64(0, Endian.little);
    }
    return v & 1 != 0 ? x / 100 : x;
  }

  void _sheet(XlSheet s, int start, List<String> strings) {
    var depth = 0, obj = -1;
    (int, int)? formula; // τύπος που δίνει κείμενο: έρχεται στην επόμενη εγγραφή
    final texts = <int, String>{}, notes = <int, (int, int)>{};
    void put(int r, int c, Object v) { if (v != '') s.put(r, c, v); }
    for (var i = start; i < recs.length; i++) {
      final r = recs[i];
      if (r.id == _bof) { depth++; continue; }
      if (r.id == _eof) { if (--depth == 0) break; continue; }
      if (depth != 1) continue; // γράφημα μέσα στο φύλλο
      switch (r.id) {
        case 0xFD: put(r.u16(0), r.u16(2), strings[r.u32(6)]);
        case 0x204: put(r.u16(0), r.u16(2), _chars(r.data, 9, r.u16(6), r.data[8] & 1 == 1));
        case 0x203: put(r.u16(0), r.u16(2), r.d.getFloat64(6, Endian.little));
        case 0x27E: put(r.u16(0), r.u16(2), _rk(r.u32(6)));
        case 0xBD:
          for (var o = 4, c = r.u16(2); o + 6 < r.data.length; o += 6, c++) { put(r.u16(0), c, _rk(r.u32(o + 2))); }
        case 0x06:
          final at = (r.u16(0), r.u16(2));
          if (r.u16(12) != 0xFFFF) { put(at.$1, at.$2, r.d.getFloat64(6, Endian.little)); } else if (r.data[6] == 0) { formula = at; }
        case 0x207:
          if (formula case (final a, final c)) put(a, c, _chars(r.data, 3, r.u16(0), r.data[2] & 1 == 1));
          formula = null;
        case 0x5D: obj = r.u16(6);
        case 0x1B6:
          final n = r.u16(10), codes = StringBuffer();
          for (var k = i + 1; codes.length < n && k < recs.length && recs[k].id == _continue; k++) {
            final x = recs[k].data;
            if (x.isEmpty) continue;
            final wide = x[0] & 1 == 1;
            codes.write(_chars(x, 1, math.min(n - codes.length, (x.length - 1) ~/ (wide ? 2 : 1)), wide));
          }
          texts[obj] = '$codes';
        case 0x1C: notes[r.u16(6)] = (r.u16(0), r.u16(2));
      }
    }
    for (final e in notes.entries) { if (truthyText(texts[e.key])) s.notes[e.value] = texts[e.key]!; }
  }
}

bool truthyText(String? s) => s != null && s.trim().isNotEmpty;

// ======================= κωδικός στα .xls (RC4) =======================
/// Με αυτόν κλειδώνει το ίδιο το Excel όσα αρχεία ανοίγουν χωρίς να ρωτήσουν
const _excelDefault = 'VelvetSweatshop';

class _Rc4File {
  _Rc4File(this._keyOf);
  final Uint8List Function(int block) _keyOf;
  int _block = -1;
  Uint8List _stream = Uint8List(0);

  static _Rc4File open(_Rec r, String? password) {
    if (r.u16(0) != 1) throw const ExcelError('Αυτό το αρχείο έχει κωδικό παλιού τύπου. Ανοίξτε το στο Excel και αποθηκεύστε το ως .xlsx χωρίς κωδικό.');
    for (final p in [_excelDefault, ?password]) {
      final f = r.u16(2) == 1 ? _standard(r, p) : _crypto(r, p);
      if (f != null) return f;
    }
    throw ExcelError(password == null ? 'Το αρχείο ανοίγει με κωδικό.' : 'Ο κωδικός δεν είναι σωστός.', password: true);
  }

  static Uint8List _utf16(String s) => Uint8List.fromList([for (final c in s.codeUnits) ...[c & 255, c >> 8]]);
  static Uint8List _le32(int v) => Uint8List(4)..buffer.asByteData().setUint32(0, v, Endian.little);
  static bool _same(List<int> a, List<int> b) { for (var i = 0; i < b.length; i++) { if (a[i] != b[i]) return false; } return true; }

  static _Rc4File? _standard(_Rec r, String password) {
    final salt = r.data.sublist(6, 22), check = r.data.sublist(22, 54);
    final h = md5.convert(_utf16(password)).bytes.sublist(0, 5);
    final base = md5.convert([for (var i = 0; i < 16; i++) ...[...h, ...salt]]).bytes.sublist(0, 5);
    final f = _Rc4File((n) => Uint8List.fromList(md5.convert([...base, ..._le32(n)]).bytes));
    final plain = _xor(check, _rc4(f._keyOf(0), 32));
    return _same(md5.convert(plain.sublist(0, 16)).bytes, plain.sublist(16)) ? f : null;
  }

  static _Rc4File? _crypto(_Rec r, String password) {
    final head = r.u32(10), bits = r.u32(14 + 16), v = 14 + head;
    final size = bits == 0 ? 5 : bits ~/ 8;
    final salt = r.data.sublist(v + 4, v + 20), check = r.data.sublist(v + 20, v + 36), hash = r.data.sublist(v + 40, v + 60);
    final h = sha1.convert([...salt, ..._utf16(password)]).bytes;
    final f = _Rc4File((n) {
      final k = sha1.convert([...h, ..._le32(n)]).bytes.sublist(0, size);
      return Uint8List.fromList(size == 5 ? [...k, ...List.filled(11, 0)] : k);
    });
    final plain = _xor([...check, ...hash], _rc4(f._keyOf(0), 36));
    return _same(sha1.convert(plain.sublist(0, 16)).bytes, plain.sublist(16)) ? f : null;
  }

  /// Ξεκλειδώνει επί τόπου. Το κλειδί αλλάζει κάθε 1024 θέσεις του αρχείου.
  void apply(Uint8List data, int pos, {int skip = 0}) {
    for (var i = skip; i < data.length; i++) {
      final n = (pos + i) >> 10;
      if (n != _block) { _block = n; _stream = _rc4(_keyOf(n), 1024); }
      data[i] ^= _stream[(pos + i) & 1023];
    }
  }

  static List<int> _xor(List<int> a, List<int> b) => [for (var i = 0; i < a.length; i++) a[i] ^ b[i]];

  static Uint8List _rc4(Uint8List key, int n) {
    final s = Uint8List.fromList([for (var i = 0; i < 256; i++) i]);
    for (var i = 0, j = 0; i < 256; i++) {
      j = (j + s[i] + key[i % key.length]) & 255;
      final t = s[i]; s[i] = s[j]; s[j] = t;
    }
    final out = Uint8List(n);
    for (var k = 0, i = 0, j = 0; k < n; k++) {
      i = (i + 1) & 255;
      j = (j + s[i]) & 255;
      final t = s[i]; s[i] = s[j]; s[j] = t;
      out[k] = s[(s[i] + s[j]) & 255];
    }
    return out;
  }
}
