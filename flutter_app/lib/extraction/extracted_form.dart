import 'dart:convert';
import '../core/utils/safe_number.dart';

/// Columns of the paper "Daily process monitoring — packing report".
/// Order matches the printed sheet so the review grid reads like the paper.
enum FormColumn {
  sr('sr', 'Sr#', numeric: true),
  machine('machine', 'Mach#', numeric: true),
  price('price', 'Rs', numeric: true),
  time('time', 'Time'),
  dateCoding('dateCoding', 'Date coding'),
  w1('w1', 'Wt 1', numeric: true),
  w2('w2', 'Wt 2', numeric: true),
  w3('w3', 'Wt 3', numeric: true),
  w4('w4', 'Wt 4', numeric: true),
  recheck('recheck', 'Recheck'),
  product('product', 'Product'),
  qcSign('qcSign', 'QC sig'),
  moisture('moisture', 'Moisture', numeric: true),
  printing('printing', 'Printing'),
  remarks('remarks', 'Remarks');

  const FormColumn(this.key, this.label, {this.numeric = false});
  final String key;
  final String label;
  final bool numeric;

  /// Columns where a handwritten ditto (") is common and OCR often reads it
  /// as "11". Numbers are never forward-filled from "11".
  bool get textDitto =>
      !numeric && this != FormColumn.time && this != FormColumn.remarks;
}

/// Where a cell value came from, for review highlighting.
enum CellOrigin { read, ditto, edited }

class ExtractedRow {
  ExtractedRow(
    Map<FormColumn, String> cells, {
    Map<FormColumn, CellOrigin>? origin,
  }) : cells = {for (final c in FormColumn.values) c: (cells[c] ?? '').trim()},
       origin = origin ?? {};

  final Map<FormColumn, String> cells;
  final Map<FormColumn, CellOrigin> origin;

  String operator [](FormColumn c) => cells[c] ?? '';

  void set(FormColumn c, String v) {
    cells[c] = v.trim();
    origin[c] = CellOrigin.edited;
  }

  bool get isBlank => cells.values.every((v) => v.isEmpty);

  /// Numeric pouch weights read on this row.
  List<double> get weights => [
    for (final c in const [
      FormColumn.w1,
      FormColumn.w2,
      FormColumn.w3,
      FormColumn.w4,
    ])
      ?parseFinite(cells[c] ?? ''),
  ];

  /// Problems the reviewer must look at before saving.
  List<String> issues() {
    final out = <String>[];
    for (final c in FormColumn.values) {
      final v = cells[c] ?? '';
      if (v.isEmpty || !c.numeric) continue;
      if (parseFinite(v) == null) out.add('${c.label} "$v" is not a number');
    }
    if ((cells[FormColumn.machine] ?? '').isEmpty) {
      out.add('Machine number missing');
    }
    if (weights.isEmpty) out.add('No pouch weight');
    return out;
  }

  Map<String, String> toJson() => {
    for (final c in FormColumn.values)
      if ((cells[c] ?? '').isNotEmpty) c.key: cells[c]!,
    for (final c in FormColumn.values)
      if (origin[c] != null && origin[c] != CellOrigin.read)
        '_${c.key}': origin[c]!.name,
  };

  static ExtractedRow fromJson(Map<String, Object?> m) {
    final cells = <FormColumn, String>{};
    final origin = <FormColumn, CellOrigin>{};
    for (final c in FormColumn.values) {
      final v = m[c.key];
      if (v != null) cells[c] = v is num ? _num(v) : '$v';
      final o = m['_${c.key}'];
      if (o is String) {
        origin[c] = CellOrigin.values.firstWhere(
          (x) => x.name == o,
          orElse: () => CellOrigin.read,
        );
      }
    }
    return ExtractedRow(cells, origin: origin);
  }

  static String _num(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

/// One scanned page: header fields plus table rows.
class ExtractedPage {
  ExtractedPage({
    required this.page,
    this.date = '',
    this.product = '',
    this.shift = '',
    List<ExtractedRow>? rows,
  }) : rows = rows ?? [];

  final int page;
  String date;
  String product;
  String shift;
  final List<ExtractedRow> rows;

  Map<String, Object?> toJson() => {
    'page': page,
    'date': date,
    'product': product,
    'shift': shift,
    'rows': [for (final r in rows) r.toJson()],
  };

  static ExtractedPage fromJson(Map<String, Object?> m) => ExtractedPage(
    page: (m['page'] as num?)?.toInt() ?? 0,
    date: '${m['date'] ?? ''}',
    product: '${m['product'] ?? ''}',
    shift: '${m['shift'] ?? ''}',
    rows: [
      for (final r in (m['rows'] as List? ?? const []))
        if (r is Map) ExtractedRow.fromJson(Map<String, Object?>.from(r)),
    ],
  );

  /// Reads the model's JSON for one page. Tolerates code fences and prose
  /// around the object; returns null when there is no usable table.
  static ExtractedPage? parseModel(String raw, int page) {
    try {
      final start = raw.indexOf('{');
      final end = raw.lastIndexOf('}');
      if (start < 0 || end <= start) return null;
      final m = jsonDecode(raw.substring(start, end + 1));
      if (m is! Map) return null;
      final p = ExtractedPage.fromJson({
        ...Map<String, Object?>.from(m),
        'page': page,
      });
      p.rows.removeWhere((r) => r.isBlank);
      ColumnShift.repair(p.rows);
      ColumnShift.repairTail(p.rows);
      WeightCells.clean(p.rows);
      return p;
    } catch (_) {
      return null;
    }
  }
}

/// Forward-fills handwritten ditto marks (" 〃 ” ,, do -do-, and "11" in text
/// columns where OCR reads a ditto as eleven) from the row above, and marks
/// those cells so the review grid can show them.
class DittoFill {
  const DittoFill._();

  static final _ditto = RegExp(
    r'''^\s*(["“”″〃'`]{1,2}|,,|-?\s*do\s*-?|same|ditto)\s*$''',
    caseSensitive: false,
  );

  static bool isDitto(String v, FormColumn c) {
    if (_ditto.hasMatch(v)) return true;
    // OCR often reads a hand-drawn ditto as one of these. Like the original
    // Azure extractor (extractor.py), they count only in text columns, where
    // they cannot be a real value.
    return c.textDitto &&
        RegExp(r'^\s*(11|ll|\|\||1|M|of|C|c|O)\s*$').hasMatch(v);
  }

  /// Returns how many cells were filled.
  static int apply(List<ExtractedRow> rows) {
    var filled = 0;
    for (var i = 0; i < rows.length; i++) {
      for (final c in FormColumn.values) {
        final v = rows[i][c];
        if (v.isEmpty || !isDitto(v, c)) continue;
        // Walk up to the nearest real value (a ditto under a ditto is common).
        String? above;
        for (var j = i - 1; j >= 0; j--) {
          final a = rows[j][c];
          if (a.isNotEmpty && !isDitto(a, c)) {
            above = a;
            break;
          }
        }
        if (above == null) continue;
        rows[i].cells[c] = above;
        rows[i].origin[c] = CellOrigin.ditto;
        filled++;
      }
    }
    return filled;
  }
}

/// Prompt shared by the PDF (cloud, page image) and photo (on-device OCR
/// text) extractors.
const formExtractionInstructions =
    'You read a scanned handwritten "Daily process monitoring packing report" from a snack '
    'factory. Return JSON only: {"date":"as written","product":"section/product in the header",'
    '"shift":"A/B/morning/night as written","rows":[{"sr":"","machine":"","price":"","time":"",'
    '"dateCoding":"","w1":"","w2":"","w3":"","w4":"","recheck":"","product":"","qcSign":"",'
    '"moisture":"","printing":"","remarks":""}]}. One object per filled table row, top to bottom. '
    'Copy what is written; never invent values. If a cell holds a ditto mark (" or 〃 or a mark '
    'meaning "same as above"), output exactly " (a double quote) — do not resolve it. '
    'Leave unreadable or empty cells as "". Weights are the "Wt of pouches" columns, left to right.';

/// Operators often write one column to the right of the printed headings
/// (machine under "Sr#", price under "Mach#", time under "Rs", dates under
/// "Time"). The model copies by heading, so a whole page arrives shifted.
/// Tested on real scans: the values are right, only their columns are off.
/// This moves them back when the page clearly shows the pattern.
class ColumnShift {
  const ColumnShift._();

  static final _clock = RegExp(r'^\s*\d{1,2}:\d{2}\s*$');
  static final _date = RegExp(r'\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}');

  static bool _shiftedRow(ExtractedRow r) =>
      _clock.hasMatch(r[FormColumn.price]) ||
      _date.hasMatch(r[FormColumn.time]);

  static bool _normalRow(ExtractedRow r) =>
      _clock.hasMatch(r[FormColumn.time]) ||
      _date.hasMatch(r[FormColumn.dateCoding]);

  /// True when the page should be shifted back one column.
  static bool detect(List<ExtractedRow> rows) {
    final shifted = rows.where(_shiftedRow).length;
    final normal = rows.where(_normalRow).length;
    return shifted > 0 && shifted > normal;
  }

  /// The other misalignment seen on real scans: the date code lands in Wt 1
  /// and every weight one column right of its own (Wt 4 in Recheck). When
  /// most rows that carry a date code have it in Wt 1, every row's date code
  /// and weights move back one column. Returns true when it did.
  static bool repairTail(List<ExtractedRow> rows) {
    final datesInW1 = rows
        .where(
          (r) =>
              _date.hasMatch(r[FormColumn.w1]) &&
              !_date.hasMatch(r[FormColumn.dateCoding]),
        )
        .length;
    final datesInPlace = rows
        .where((r) => _date.hasMatch(r[FormColumn.dateCoding]))
        .length;
    if (datesInW1 == 0 || datesInW1 <= datesInPlace) return false;
    const chain = [
      FormColumn.dateCoding,
      FormColumn.w1,
      FormColumn.w2,
      FormColumn.w3,
      FormColumn.w4,
      FormColumn.recheck,
    ];
    for (final r in rows) {
      if (_date.hasMatch(r[FormColumn.dateCoding])) continue;
      // Row-specific evidence: Wt 1 must hold the date code or a ditto of it.
      // A row whose Wt 1 is a real weight is aligned and stays as it is.
      final w1 = r[FormColumn.w1];
      if (!_date.hasMatch(w1) && !DittoFill.isDitto(w1, FormColumn.w1)) {
        continue;
      }
      final old = {for (final c in chain) c: r[c]};
      if (old[FormColumn.dateCoding]!.isNotEmpty &&
          parseFinite(old[FormColumn.dateCoding]) == null &&
          !DittoFill.isDitto(
            old[FormColumn.dateCoding]!,
            FormColumn.dateCoding,
          )) {
        continue; // something unexpected sits in Date coding; leave the row for review
      }
      for (var i = 0; i < chain.length - 1; i++) {
        r.cells[chain[i]] = old[chain[i + 1]]!;
        final o = r.origin.remove(chain[i + 1]);
        if (o != null) r.origin[chain[i]] = o;
      }
      // Recheck keeps only a tick or note; the weight that was there moved left.
      r.cells[FormColumn.recheck] = '';
    }
    return true;
  }

  /// Shifts every row one column to the left. Returns true when it did.
  static bool repair(List<ExtractedRow> rows) {
    if (!detect(rows)) return false;
    const chain = [
      FormColumn.sr,
      FormColumn.machine,
      FormColumn.price,
      FormColumn.time,
      FormColumn.dateCoding,
      FormColumn.w1,
      FormColumn.w2,
      FormColumn.w3,
      FormColumn.w4,
      FormColumn.recheck,
    ];
    for (final r in rows) {
      // A row that is clearly aligned already stays as it is; rows with no
      // evidence either way (ditto-only rows) follow the page.
      if (_normalRow(r) && !_shiftedRow(r)) continue;
      final old = {for (final c in chain) c: r[c]};
      r.cells[FormColumn.sr] = '';
      for (var i = 1; i < chain.length; i++) {
        r.cells[chain[i]] = old[chain[i - 1]]!;
      }
      // The last weight moves into recheck. If recheck already held a value,
      // keep both (recheck is text) so the reviewer sees nothing was dropped.
      final w4 = old[FormColumn.w4]!, recheck = old[FormColumn.recheck]!;
      if (recheck.isNotEmpty) {
        r.cells[FormColumn.recheck] = w4.isEmpty ? recheck : '$w4 / $recheck';
      }
    }
    return true;
  }
}

/// The packing sheet's first weight cell is often written as two stacked
/// numbers ("21/20", or "21/" when the second line is unreadable), and a tick
/// from the recheck column can land next to a weight ("22 / ✓"). Models copy
/// these as written, which no weight parser accepts. This keeps the first
/// number and highlights the cell (like a filled ditto) so the reviewer sees
/// it was cleaned. Anything else is left for the review grid to flag.
class WeightCells {
  const WeightCells._();

  static final _stacked = RegExp(
    r'^\s*(\d+(?:\.\d+)?)\s*(?:/\s*(?:\d+(?:\.\d+)?)?)?\s*(?:/?\s*[✓✔√])?\s*$',
  );

  static const _columns = [
    FormColumn.w1,
    FormColumn.w2,
    FormColumn.w3,
    FormColumn.w4,
  ];

  /// Returns how many cells were cleaned.
  static int clean(List<ExtractedRow> rows) {
    var cleaned = 0;
    for (final r in rows) {
      for (final c in _columns) {
        final v = r[c];
        if (v.isEmpty || parseFinite(v) != null) continue;
        final m = _stacked.firstMatch(v);
        if (m == null) continue;
        r.cells[c] = m.group(1)!;
        r.origin[c] = CellOrigin.ditto;
        cleaned++;
      }
    }
    return cleaned;
  }
}
