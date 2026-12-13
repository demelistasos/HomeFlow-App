// HomeFlow · Μικρός δημιουργός αρχείων Excel (.xlsx) χωρίς εξωτερικές βιβλιοθήκες
// (μεταφορά του xlsx.js του παλιού HomeFlow: ίδια φύλλα, ίδια στυλ, ίδιο XML)
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/format.dart';
import 'phase5.dart';
import 'tx.dart';

const _style = {'head': 1, 'money': 2, 'moneyB': 3, 'bold': 4, 'title': 5, 'date': 6, 'num': 7, 'pct': 8, 'sub': 9, 'moneyR': 10, 'moneyG': 11, 'totalTxt': 12};

String _esc(String s) => s
    .replaceAllMapped(RegExp('[&<>"]'), (m) => const {'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'}[m[0]]!)
    .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '');

String colName(int i) {
  var s = '';
  i++;
  while (i > 0) {
    final m = (i - 1) % 26;
    s = String.fromCharCode(65 + m) + s;
    i = (i - 1) ~/ 26;
  }
  return s;
}

String _slice(String s, int n) => s.length <= n ? s : s.substring(0, n);

String sheetName(String n, Set<String> used) {
  var s = _slice(n.replaceAll(RegExp(r'[\\/?*[\]:]'), ' '), 31).trim();
  if (s.isEmpty) s = 'Φύλλο';
  var k = 2;
  final base = s;
  while (used.contains(s)) { s = '${_slice(base, 28)} ${k++}'; }
  used.add(s);
  return s;
}

/// Αριθμός όπως τον γράφει η JavaScript (π.χ. 12, 12.5, 0.1)
String _num(double v) {
  final r = (v * 100).roundToDouble() / 100 == v ? v : double.parse(v.toStringAsFixed(6));
  return jsNum(r);
}

String sheetXml(XSheet sh) {
  final cols = [for (var i = 0; i < sh.widths.length; i++) '<col min="${i + 1}" max="${i + 1}" width="${jsNum(sh.widths[i])}" customWidth="1"/>'].join();
  final pane = sh.freeze != 0 ? '<pane ySplit="${sh.freeze}" topLeftCell="A${sh.freeze + 1}" activePane="bottomLeft" state="frozen"/>' : '';
  final body = StringBuffer();
  for (var r = 0; r < sh.rows.length; r++) {
    final cells = StringBuffer();
    final row = sh.rows[r];
    for (var i = 0; i < row.length; i++) {
      final c = row[i];
      if (c == null || c == '') continue;
      final o = c is XC ? c : XC(c);
      final ref = '${colName(i)}${r + 1}';
      if (o.v == null || o.v == '') {
        if (o.s != null) cells.write('<c r="$ref" s="${_style[o.s] ?? 0}"/>');
        continue;
      }
      final s = o.s != null ? ' s="${_style[o.s] ?? 0}"' : '';
      final v = o.v;
      if (v is num && v.isFinite) {
        cells.write('<c r="$ref"$s><v>${_num(v.toDouble())}</v></c>');
      } else {
        cells.write('<c r="$ref"$s t="inlineStr"><is><t xml:space="preserve">${_esc(v is num ? jsNum(v) : '$v')}</t></is></c>');
      }
    }
    body.write('<row r="${r + 1}">$cells</row>');
  }
  return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>
<sheetViews><sheetView workbookViewId="0" zoomScale="110"${sh.active ? ' tabSelected="1"' : ''}>$pane</sheetView></sheetViews>
<sheetFormatPr defaultRowHeight="18"/>
${cols.isNotEmpty ? '<cols>$cols</cols>' : ''}
<sheetData>$body</sheetData>
<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/>
<pageSetup paperSize="9" orientation="${sh.landscape ? 'landscape' : 'portrait'}" fitToWidth="1" fitToHeight="0"/>
</worksheet>''';
}

const _styles = r'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<numFmts count="3"><numFmt numFmtId="164" formatCode="#,##0.00\ &quot;€&quot;;[Red]\-#,##0.00\ &quot;€&quot;"/><numFmt numFmtId="165" formatCode="dd/mm/yyyy"/><numFmt numFmtId="166" formatCode="#,##0.##"/></numFmts>
<fonts count="6">
<font><sz val="11"/><name val="Calibri"/><family val="2"/></font>
<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/><family val="2"/></font>
<font><b/><sz val="11"/><name val="Calibri"/><family val="2"/></font>
<font><b/><sz val="16"/><color rgb="FF0E2A47"/><name val="Calibri"/><family val="2"/></font>
<font><i/><sz val="10"/><color rgb="FF66798D"/><name val="Calibri"/><family val="2"/></font>
<font><sz val="11"/><color rgb="FF1E8E5A"/><name val="Calibri"/><family val="2"/></font>
</fonts>
<fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FF0B7A8A"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFE3F1F3"/><bgColor indexed="64"/></patternFill></fill></fills>
<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>
<border><left/><right/><top style="thin"><color rgb="FF0B7A8A"/></top><bottom style="thin"><color rgb="FF0B7A8A"/></bottom><diagonal/></border></borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="13">
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>
<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
<xf numFmtId="164" fontId="2" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>
<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
<xf numFmtId="9" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
<xf numFmtId="0" fontId="4" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="164" fontId="2" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>
<xf numFmtId="164" fontId="5" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>
<xf numFmtId="0" fontId="2" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>''';

/// Τα αρχεία μέσα στο .xlsx (όνομα → κείμενο)
List<(String, String)> xlsxFiles(XBook book) {
  final used = <String>{};
  final names = [for (final s in book.sheets) sheetName(s.name, used)];
  var activeIdx = book.sheets.indexWhere((s) => s.active);
  if (activeIdx < 0) {
    activeIdx = 0;
    if (book.sheets.isNotEmpty) book.sheets[0].active = true;
  }
  final n = book.sheets.length;
  final created = '${DateTime.now().toUtc().toIso8601String().substring(0, 19)}Z';
  return [
    ('[Content_Types].xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
${[for (var i = 0; i < n; i++) '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}</Types>'''),
    ('_rels/.rels', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/></Relationships>'''),
    ('docProps/core.xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><dc:title>${_esc(book.title.isEmpty ? 'HomeFlow' : book.title)}</dc:title><dc:creator>HomeFlow</dc:creator><dcterms:created xsi:type="dcterms:W3CDTF">$created</dcterms:created></cp:coreProperties>'''),
    ('xl/workbook.xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><bookViews><workbookView activeTab="$activeIdx"/></bookViews><sheets>${[for (var i = 0; i < n; i++) '<sheet name="${_esc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}</sheets></workbook>'''),
    ('xl/_rels/workbook.xml.rels', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${[for (var i = 0; i < n; i++) '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}<Relationship Id="rId${n + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>'''),
    ('xl/styles.xml', _styles),
    for (var i = 0; i < n; i++) ('xl/worksheets/sheet${i + 1}.xml', sheetXml(book.sheets[i])),
  ];
}

// ---------- zip ----------
final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) { c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1; }
  return c;
});
int _crc32(List<int> buf) {
  var c = 0xFFFFFFFF;
  for (final b in buf) { c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8); }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

Uint8List zipFiles(List<(String, String)> files) {
  final out = BytesBuilder(copy: false), central = BytesBuilder(copy: false);
  var off = 0;
  final d = DateTime.now();
  final dt = ((d.year - 1980) << 25) | (d.month << 21) | (d.day << 16) | (d.hour << 11) | (d.minute << 5) | (d.second >> 1);
  for (final (name, text) in files) {
    final data = utf8.encode(text), comp = ZLibEncoder(raw: true).convert(data), nm = utf8.encode(name), crc = _crc32(data);
    final lh = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 0x0800, Endian.little)
      ..setUint16(8, 8, Endian.little)
      ..setUint32(10, dt, Endian.little)
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, comp.length, Endian.little)
      ..setUint32(22, data.length, Endian.little)
      ..setUint16(26, nm.length, Endian.little);
    out..add(lh.buffer.asUint8List())..add(nm)..add(comp);
    final ch = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, 0x0800, Endian.little)
      ..setUint16(10, 8, Endian.little)
      ..setUint32(12, dt, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, comp.length, Endian.little)
      ..setUint32(24, data.length, Endian.little)
      ..setUint16(28, nm.length, Endian.little)
      ..setUint32(42, off, Endian.little);
    central..add(ch.buffer.asUint8List())..add(nm);
    off += 30 + nm.length + comp.length;
  }
  final cd = central.takeBytes();
  final end = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(8, files.length, Endian.little)
    ..setUint16(10, files.length, Endian.little)
    ..setUint32(12, cd.length, Endian.little)
    ..setUint32(16, off, Endian.little);
  out..add(cd)..add(end.buffer.asUint8List());
  return out.takeBytes();
}

/// Ανάγνωση των αρχείων ενός zip (για τον έλεγχο)
Map<String, String> unzipText(Uint8List buf) {
  final bd = ByteData.sublistView(buf);
  final files = <String, String>{};
  var o = 0;
  while (o + 4 <= buf.length && bd.getUint32(o, Endian.little) == 0x04034b50) {
    final comp = bd.getUint32(o + 18, Endian.little), nl = bd.getUint16(o + 26, Endian.little), xl = bd.getUint16(o + 28, Endian.little);
    final name = utf8.decode(buf.sublist(o + 30, o + 30 + nl));
    final data = buf.sublist(o + 30 + nl + xl, o + 30 + nl + xl + comp);
    files[name] = utf8.decode(ZLibDecoder(raw: true).convert(data));
    o += 30 + nl + xl + comp;
  }
  return files;
}

Uint8List buildXlsx(XBook book) => zipFiles(xlsxFiles(book));

/// Όνομα αρχείου για το συγκεντρωτικό Excel, όπως στο παλιό
String xlsxName(int year) => 'HomeFlow-$year-${todayStr()}.xlsx';
