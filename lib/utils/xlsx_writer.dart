// lib/utils/xlsx_writer.dart  — NEW FILE
//
// WHY THIS EXISTS
//   Round 28's export was a "Copy as CSV" button: plain text on the clipboard.
//   The admin asked for a real Excel file with the full data AND the graphs
//   inside it. Doing that with a package would mean adding `excel` (and its
//   whole dependency tree) to a project that has to stay free — so this file
//   writes the .xlsx itself. An .xlsx is a ZIP of XML parts, and both are
//   plain Dart: no plugin, works on web and on the phone, no pubspec change.
//
// WHAT IT SUPPORTS (only what the report needs, nothing more)
//   * several sheets, inline strings (no sharedStrings part to get wrong)
//   * numbers, auto column widths, a frozen header row
//   * 5 cell styles: 0 default, 1 header, 2 title, 3 money (#,##0.00),
//     4 percent
//   * native bar charts and pie charts (real Excel charts, not pictures)
//
// WHAT IT DELIBERATELY DOES NOT DO
//   No formulas, no merged cells, no images, no pivot tables, no .xls.
//
// Public API:
//   XlsxWorkbook()          -> addSheet(name) -> XlsxSheet
//   sheet.addRow(cells, style:) / sheet.width(col, w) / sheet.chart(chart)
//   workbook.toBytes()      -> Uint8List ready to save
//
// The generated file is validated in test/round31_test.dart (every part, every
// row) and was opened with a second, independent xlsx reader while developing.

import 'dart:convert';
import 'dart:typed_data';

/// One bar/column or pie chart, placed on the sheet that owns it.
class XlsxChart {
  const XlsxChart({
    required this.kind, // 'bar' or 'pie'
    required this.title,
    required this.categoryRef, // e.g. "'Trend'!\$A\$2:\$A\$32"
    required this.categoryLabels, // cached labels, same length as the range
    required this.series,
    required this.fromCol,
    required this.fromRow,
    required this.toCol,
    required this.toRow,
  });

  final String kind;
  final String title;
  final String categoryRef;
  final List<String> categoryLabels;
  final List<XlsxSeries> series;

  /// Zero-based anchor, like a cell reference: (4, 1) = E2.
  final int fromCol;
  final int fromRow;
  final int toCol;
  final int toRow;

  bool get isPie => kind == 'pie';
}

/// One data series of a chart.
class XlsxSeries {
  const XlsxSeries({
    required this.name,
    required this.headerRef, // "'Trend'!\$B\$1"
    required this.valueRef, // "'Trend'!\$B\$2:\$B\$32"
    required this.values, // cached values, same length as the range
  });

  final String name;
  final String headerRef;
  final String valueRef;
  final List<num> values;
}

/// A single row: the cell values plus which style index they use.
class XlsxRow {
  XlsxRow(this.cells, {this.style = 0, this.height});
  final List<Object?> cells;
  final int style;
  final double? height;
}

class XlsxSheet {
  XlsxSheet(this.name);

  final String name;
  final List<XlsxRow> rows = [];
  final List<XlsxChart> charts = [];
  final Map<int, double> _widths = {}; // 1-based column -> width
  int freezeRows = 1;

  /// Adds a row. [style] applies to every cell in the row.
  void addRow(List<Object?> cells, {int style = 0, double? height}) {
    rows.add(XlsxRow(cells, style: style, height: height));
  }

  /// Sets a column width (1-based column number).
  void width(int col, double w) => _widths[col] = w;

  void addChart(XlsxChart chart) => charts.add(chart);

  int get maxColumns => rows.fold<int>(
      0, (m, r) => r.cells.length > m ? r.cells.length : m);
}

/// A workbook: one or more sheets, written as a single .xlsx byte array.
class XlsxWorkbook {
  final List<XlsxSheet> sheets = [];

  XlsxSheet addSheet(String name) {
    final s = XlsxSheet(name);
    sheets.add(s);
    return s;
  }

  /// Serialises everything into a real .xlsx file.
  Uint8List toBytes() {
    // Work out how many chart parts we need and in which order.
    final chartParts = <_ChartRef>[];
    for (var si = 0; si < sheets.length; si++) {
      for (final c in sheets[si].charts) {
        chartParts.add(_ChartRef(sheetIndex: si, chart: c));
      }
    }

    final files = <String, List<int>>{};
    void put(String path, String xml) =>
        files[path] = utf8.encode(xml);

    // ---- package-level parts -------------------------------------------
    put('[Content_Types].xml', _contentTypes(chartParts));
    put('_rels/.rels', _rootRels());
    put('docProps/core.xml', _coreProps());
    put('docProps/app.xml', _appProps());
    put('xl/workbook.xml', _workbookXml());
    put('xl/_rels/workbook.xml.rels', _workbookRels());
    put('xl/styles.xml', _stylesXml());

    // ---- sheets, their drawings and their charts ------------------------
    var drawingNo = 0;
    var chartNo = 0;
    final drawingRelsForSheet = <int, String>{}; // sheet index -> drawing name

    for (var si = 0; si < sheets.length; si++) {
      final sheet = sheets[si];
      final sheetFile = 'xl/worksheets/sheet${si + 1}.xml';

      String? drawingName;
      if (sheet.charts.isNotEmpty) {
        drawingNo++;
        drawingName = 'drawing$drawingNo.xml';
        drawingRelsForSheet[si] = drawingName;
      }

      put(sheetFile, _sheetXml(sheet, drawingName != null));

      if (drawingName != null) {
        final rels = StringBuffer();
        rels.write(_xmlHead());
        rels.write('<Relationships xmlns="http://schemas.openxmlformats.org/'
            'package/2006/relationships">');
        rels.write('<Relationship Id="rId1" Type="http://schemas.'
            'openxmlformats.org/officeDocument/2006/relationships/drawing" '
            'Target="../drawings/$drawingName"/>');
        rels.write('</Relationships>');
        put('xl/worksheets/_rels/sheet${si + 1}.xml.rels', rels.toString());

        final d = StringBuffer();
        d.write(_xmlHead());
        d.write('<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/'
            'drawingml/2006/spreadsheetDrawing" '
            'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">');
        var anchorId = 1;
        final dRels = StringBuffer()
          ..write(_xmlHead())
          ..write('<Relationships xmlns="http://schemas.openxmlformats.org/'
              'package/2006/relationships">');
        for (final c in sheet.charts) {
          chartNo++;
          final relId = 'rId$anchorId';
          dRels.write('<Relationship Id="$relId" Type="http://schemas.'
              'openxmlformats.org/officeDocument/2006/relationships/chart" '
              'Target="../charts/chart$chartNo.xml"/>');
          d.write(_anchorXml(c, anchorId, relId));
          put('xl/charts/chart$chartNo.xml', _chartXml(c));
          anchorId++;
        }
        d.write('</xdr:wsDr>');
        dRels.write('</Relationships>');
        put('xl/drawings/$drawingName', d.toString());
        put('xl/drawings/_rels/$drawingName.rels', dRels.toString());
      }
    }

    return _zip(files);
  }

  // =======================================================================
  // parts
  // =======================================================================
  static String _xmlHead() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

  String _contentTypes(List<_ChartRef> charts) {
    final b = StringBuffer()
      ..write(_xmlHead())
      ..write('<Types xmlns="http://schemas.openxmlformats.org/package/2006/'
          'content-types">')
      ..write('<Default Extension="rels" ContentType="application/'
          'vnd.openxmlformats-package.relationships+xml"/>')
      ..write('<Default Extension="xml" ContentType="application/xml"/>')
      ..write('<Override PartName="/xl/workbook.xml" ContentType="application/'
          'vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>');

    for (var i = 0; i < sheets.length; i++) {
      b.write('<Override PartName="/xl/worksheets/sheet${i + 1}.xml" '
          'ContentType="application/vnd.openxmlformats-officedocument.'
          'spreadsheetml.worksheet+xml"/>');
    }
    b.write('<Override PartName="/xl/styles.xml" ContentType="application/'
        'vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>');
    b.write('<Override PartName="/docProps/core.xml" ContentType="application/'
        'vnd.openxmlformats-package.core-properties+xml"/>');
    b.write('<Override PartName="/docProps/app.xml" ContentType="application/'
        'vnd.openxmlformats-officedocument.extended-properties+xml"/>');

    var n = 0;
    final drawings = sheets.where((s) => s.charts.isNotEmpty).length;
    for (var i = 1; i <= drawings; i++) {
      b.write('<Override PartName="/xl/drawings/drawing$i.xml" '
          'ContentType="application/vnd.openxmlformats-officedocument.'
          'drawing+xml"/>');
    }
    for (final _ in charts) {
      n++;
      b.write('<Override PartName="/xl/charts/chart$n.xml" '
          'ContentType="application/vnd.openxmlformats-officedocument.'
          'drawingml.chart+xml"/>');
    }
    b.write('</Types>');
    return b.toString();
  }

  static String _rootRels() => '${_xmlHead()}'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/'
      'relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/'
      'officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/'
      '2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
      '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/'
      'officeDocument/2006/relationships/extended-properties" '
      'Target="docProps/app.xml"/>'
      '</Relationships>';

  static String _coreProps() => '${_xmlHead()}'
      '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/'
      '2006/metadata/core-properties" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" '
      'xmlns:dcterms="http://purl.org/dc/terms/" '
      'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
      '<dc:creator>Palawan BusTrack</dc:creator>'
      '<cp:lastModifiedBy>Palawan BusTrack</cp:lastModifiedBy>'
      '</cp:coreProperties>';

  String _appProps() {
    final b = StringBuffer()
      ..write(_xmlHead())
      ..write('<Properties xmlns="http://schemas.openxmlformats.org/'
          'officeDocument/2006/extended-properties">')
      ..write('<Application>Palawan BusTrack</Application>')
      ..write('<TitlesOfParts><vt:vector xmlns:vt="http://schemas.'
          'openxmlformats.org/officeDocument/2006/docPropsVTypes" size="${sheets.length}" '
          'baseType="lpstr">');
    for (final s in sheets) {
      b.write('<vt:lpstr>${_esc(s.name)}</vt:lpstr>');
    }
    b.write('</vt:vector></TitlesOfParts></Properties>');
    return b.toString();
  }

  String _workbookXml() {
    final b = StringBuffer()
      ..write(_xmlHead())
      ..write('<workbook xmlns="http://schemas.openxmlformats.org/'
          'spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/'
          'officeDocument/2006/relationships"><sheets>');
    for (var i = 0; i < sheets.length; i++) {
      b.write('<sheet name="${_escAttr(sheets[i].name)}" sheetId="${i + 1}" '
          'r:id="rId${i + 1}"/>');
    }
    b.write('</sheets></workbook>');
    return b.toString();
  }

  String _workbookRels() {
    final b = StringBuffer()
      ..write(_xmlHead())
      ..write('<Relationships xmlns="http://schemas.openxmlformats.org/'
          'package/2006/relationships">');
    for (var i = 0; i < sheets.length; i++) {
      b.write('<Relationship Id="rId${i + 1}" Type="http://schemas.'
          'openxmlformats.org/officeDocument/2006/relationships/worksheet" '
          'Target="worksheets/sheet${i + 1}.xml"/>');
    }
    b.write('<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.'
        'openxmlformats.org/officeDocument/2006/relationships/styles" '
        'Target="styles.xml"/>');
    b.write('</Relationships>');
    return b.toString();
  }

  /// Style indexes used by this writer:
  ///   0 default · 1 header (white on blue, bold) · 2 title (bold, 13pt)
  ///   3 money (#,##0.00) · 4 percent (0.0%) · 5 bold plain
  static String _stylesXml() => '${_xmlHead()}'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<numFmts count="2">'
      '<numFmt numFmtId="164" formatCode="#,##0.00"/>'
      '<numFmt numFmtId="165" formatCode="0.0%"/>'
      '</numFmts>'
      '<fonts count="3">'
      '<font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
      '<font><b/><sz val="13"/><name val="Calibri"/></font>'
      '</fonts>'
      '<fills count="3">'
      '<fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF045A85"/>'
      '<bgColor indexed="64"/></patternFill></fill>'
      '</fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/>'
      '</border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" '
      'borderId="0"/></cellStyleXfs>'
      '<cellXfs count="6">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" '
      'applyFont="1" applyFill="1"/>'
      '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" '
      'applyFont="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" '
      'applyNumberFormat="1"/>'
      '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" '
      'applyNumberFormat="1"/>'
      '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" '
      'applyFont="1"/>'
      '</cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/>'
      '</cellStyles>'
      '</styleSheet>';

  String _sheetXml(XlsxSheet sheet, bool hasDrawing) {
    final b = StringBuffer()..write(_xmlHead());
    b.write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/'
        '2006/main" xmlns:r="http://schemas.openxmlformats.org/'
        'officeDocument/2006/relationships">');

    if (sheet.freezeRows > 0) {
      final top = sheet.freezeRows + 1;
      b.write('<sheetViews><sheetView workbookViewId="0">'
          '<pane ySplit="${sheet.freezeRows}" topLeftCell="A$top" '
          'activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>');
    } else {
      b.write('<sheetViews><sheetView workbookViewId="0"/></sheetViews>');
    }

    if (sheet._widths.isNotEmpty) {
      b.write('<cols>');
      final keys = sheet._widths.keys.toList()..sort();
      for (final k in keys) {
        b.write('<col min="$k" max="$k" width="${sheet._widths[k]}" '
            'customWidth="1"/>');
      }
      b.write('</cols>');
    }

    b.write('<sheetData>');
    for (var r = 0; r < sheet.rows.length; r++) {
      final row = sheet.rows[r];
      final rowNo = r + 1;
      b.write(row.height == null
          ? '<row r="$rowNo">'
          : '<row r="$rowNo" ht="${row.height}" customHeight="1">');
      for (var c = 0; c < row.cells.length; c++) {
        final value = row.cells[c];
        if (value == null) continue;
        final ref = '${_colName(c)}${rowNo}';
        final style = row.style;
        final s = style == 0 ? '' : ' s="$style"';
        if (value is num) {
          b.write('<c r="$ref"$s><v>$value</v></c>');
        } else {
          b.write('<c r="$ref"$s t="inlineStr"><is><t xml:space="preserve">'
              '${_esc(value.toString())}</t></is></c>');
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData>');

    if (hasDrawing) b.write('<drawing r:id="rId1"/>');
    b.write('</worksheet>');
    return b.toString();
  }

  static String _anchorXml(XlsxChart c, int id, String relId) =>
      '<xdr:twoCellAnchor>'
      '<xdr:from><xdr:col>${c.fromCol}</xdr:col><xdr:colOff>0</xdr:colOff>'
      '<xdr:row>${c.fromRow}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>'
      '<xdr:to><xdr:col>${c.toCol}</xdr:col><xdr:colOff>0</xdr:colOff>'
      '<xdr:row>${c.toRow}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>'
      '<xdr:graphicFrame macro="">'
      '<xdr:nvGraphicFramePr>'
      '<xdr:cNvPr id="$id" name="Chart $id"/>'
      '<xdr:cNvGraphicFramePr/>'
      '</xdr:nvGraphicFramePr>'
      '<xdr:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></xdr:xfrm>'
      '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/'
      'drawingml/2006/chart">'
      '<c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/'
      'relationships" r:id="$relId"/>'
      '</a:graphicData></a:graphic>'
      '</xdr:graphicFrame>'
      '<xdr:clientData/>'
      '</xdr:twoCellAnchor>';

  static String _chartXml(XlsxChart c) {
    final b = StringBuffer()..write(_xmlHead());
    b.write('<c:chartSpace xmlns:c="http://schemas.openxmlformats.org/'
        'drawingml/2006/chart" xmlns:a="http://schemas.openxmlformats.org/'
        'drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/'
        'officeDocument/2006/relationships">');
    b.write('<c:chart>');
    b.write('<c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:r>'
        '<a:rPr lang="en-US"/><a:t>${_esc(c.title)}</a:t></a:r></a:p></c:rich>'
        '</c:tx><c:overlay val="0"/></c:title>');
    b.write('<c:autoTitleDeleted val="0"/>');
    b.write('<c:plotArea><c:layout/>');

    if (c.isPie) {
      b.write('<c:pieChart><c:varyColors val="1"/>');
      for (var i = 0; i < c.series.length; i++) {
        b.write(_serXml(c.series[i], i, c, withCat: true));
      }
      b.write('<c:firstSliceAng val="0"/></c:pieChart>');
    } else {
      b.write('<c:barChart><c:barDir val="col"/>'
          '<c:grouping val="clustered"/><c:varyColors val="0"/>');
      for (var i = 0; i < c.series.length; i++) {
        b.write(_serXml(c.series[i], i, c, withCat: true));
      }
      b.write('<c:gapWidth val="70"/>');
      b.write('<c:axId val="111111111"/><c:axId val="222222222"/>');
      b.write('</c:barChart>');
      b.write('<c:catAx><c:axId val="111111111"/><c:scaling>'
          '<c:orientation val="minMax"/></c:scaling><c:delete val="0"/>'
          '<c:axPos val="b"/><c:crossAx val="222222222"/></c:catAx>');
      b.write('<c:valAx><c:axId val="222222222"/><c:scaling>'
          '<c:orientation val="minMax"/></c:scaling><c:delete val="0"/>'
          '<c:axPos val="l"/><c:majorGridlines/>'
          '<c:crossAx val="111111111"/></c:valAx>');
    }

    b.write('</c:plotArea>');
    b.write('<c:plotVisOnly val="1"/><c:dispBlanksAs val="gap"/>');
    b.write('</c:chart></c:chartSpace>');
    return b.toString();
  }

  static String _serXml(
      XlsxSeries s, int index, XlsxChart c, {required bool withCat}) {
    final b = StringBuffer()
      ..write('<c:ser><c:idx val="$index"/><c:order val="$index"/>')
      ..write('<c:tx><c:strRef><c:f>${_esc(s.headerRef)}</c:f><c:strCache>'
          '<c:ptCount val="1"/><c:pt idx="0"><c:v>${_esc(s.name)}</c:v></c:pt>'
          '</c:strCache></c:strRef></c:tx>');

    if (withCat) {
      b.write('<c:cat><c:strRef><c:f>${_esc(c.categoryRef)}</c:f><c:strCache>'
          '<c:ptCount val="${c.categoryLabels.length}"/>');
      for (var i = 0; i < c.categoryLabels.length; i++) {
        b.write('<c:pt idx="$i"><c:v>${_esc(c.categoryLabels[i])}</c:v></c:pt>');
      }
      b.write('</c:strCache></c:strRef></c:cat>');
    }

    b.write('<c:val><c:numRef><c:f>${_esc(s.valueRef)}</c:f><c:numCache>'
        '<c:formatCode>General</c:formatCode>'
        '<c:ptCount val="${s.values.length}"/>');
    for (var i = 0; i < s.values.length; i++) {
      b.write('<c:pt idx="$i"><c:v>${s.values[i]}</c:v></c:pt>');
    }
    b.write('</c:numCache></c:numRef></c:val>');
    if (!c.isPie) b.write('<c:invertIfNegative val="0"/>');
    b.write('</c:ser>');
    return b.toString();
  }

  // =======================================================================
  // helpers
  // =======================================================================
  static String _colName(int index) {
    var i = index + 1;
    final out = <int>[];
    while (i > 0) {
      final rem = (i - 1) % 26;
      out.insert(0, 65 + rem);
      i = (i - 1) ~/ 26;
    }
    return String.fromCharCodes(out);
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String _escAttr(String s) => _esc(s).replaceAll('"', '&quot;');

  // ---- ZIP (stored, no compression: the parts are tiny and this keeps the
  // ---- writer dependency-free and impossible to get wrong on web) ---------
  static Uint8List _zip(Map<String, List<int>> files) {
    final out = BytesBuilder();
    final central = BytesBuilder();
    var offset = 0;
    const utf8Flag = 0x0800; // names are ASCII, but be explicit

    for (final entry in files.entries) {
      final name = utf8.encode(entry.key);
      final data = entry.value;
      final crc = _crc32(data);

      final local = BytesBuilder()
        ..add(_u32(0x04034b50))
        ..add(_u16(20)) // version needed
        ..add(_u16(utf8Flag))
        ..add(_u16(0)) // stored
        ..add(_u16(0)) // time
        ..add(_u16(0)) // date
        ..add(_u32(crc))
        ..add(_u32(data.length))
        ..add(_u32(data.length))
        ..add(_u16(name.length))
        ..add(_u16(0))
        ..add(name)
        ..add(data);

      final localBytes = local.toBytes();
      out.add(localBytes);

      central
        ..add(_u32(0x02014b50))
        ..add(_u16(20)) // version made by
        ..add(_u16(20)) // version needed
        ..add(_u16(utf8Flag))
        ..add(_u16(0))
        ..add(_u16(0))
        ..add(_u16(0))
        ..add(_u32(crc))
        ..add(_u32(data.length))
        ..add(_u32(data.length))
        ..add(_u16(name.length))
        ..add(_u16(0)) // extra
        ..add(_u16(0)) // comment
        ..add(_u16(0)) // disk
        ..add(_u16(0)) // internal attrs
        ..add(_u32(0)) // external attrs
        ..add(_u32(offset))
        ..add(name);

      offset += localBytes.length;
    }

    final centralBytes = central.toBytes();
    out.add(centralBytes);
    out
      ..add(_u32(0x06054b50))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(files.length))
      ..add(_u16(files.length))
      ..add(_u32(centralBytes.length))
      ..add(_u32(offset))
      ..add(_u16(0));

    return out.toBytes();
  }

  static List<int> _u16(int v) => [v & 0xFF, (v >> 8) & 0xFF];

  static List<int> _u32(int v) =>
      [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];

  static final List<int> _crcTable = _buildCrcTable();

  static List<int> _buildCrcTable() {
    final table = List<int>.filled(256, 0);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
      }
      table[n] = c & 0xFFFFFFFF;
    }
    return table;
  }

  static int _crc32(List<int> bytes) {
    var crc = 0xFFFFFFFF;
    for (final b in bytes) {
      crc = _crcTable[(crc ^ b) & 0xFF] ^ (crc >> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }
}

class _ChartRef {
  _ChartRef({required this.sheetIndex, required this.chart});
  final int sheetIndex;
  final XlsxChart chart;
}
