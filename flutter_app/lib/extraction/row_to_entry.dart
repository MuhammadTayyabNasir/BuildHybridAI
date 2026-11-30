import '../core/utils/status_utils.dart';
import '../models/machine_model.dart';
import '../models/packing_entry_model.dart';
import '../models/product_model.dart';
import 'extracted_form.dart';
import '../core/utils/safe_number.dart';

/// Turns reviewed rows into normal packing entries. Statuses are computed
/// with the same [StatusUtils] rules as the manual form, never by the model.
class RowToEntry {
  RowToEntry({
    required this.sectionId,
    required this.shift,
    required this.products,
    required this.machines,
    required this.operatorId,
    required this.operatorName,
    required this.sourceLabel,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final String sectionId;

  /// 'morning' | 'night'
  final String shift;
  final List<ProductModel> products;
  final List<MachineModel> machines;
  final String operatorId;
  final String operatorName;

  /// e.g. 'pdf:cloud' or 'photo:on-device'
  final String sourceLabel;
  final DateTime Function() _clock;
  static const _weightColumns = [
    FormColumn.w1,
    FormColumn.w2,
    FormColumn.w3,
    FormColumn.w4,
  ];

  static String normShift(String raw) {
    final l = raw.trim().toLowerCase();
    if (l == 'b' ||
        l.contains('night') ||
        l.contains('raat') ||
        l.contains('even')) {
      return 'night';
    }
    return 'morning';
  }

  static final _writtenDate = RegExp(
    r'(\d{1,2})\s*[-./]\s*(\d{1,2})\s*[-./]\s*(\d{2,4})',
  );
  static final _dateSeparator = RegExp(r'^(?:\s+|\s*[/,;–-]\s*)$');
  static const _invalidDateCode =
      'Enter a valid date for each part of the date code.';

  /// Dates as written on the sheet: 30-5-26, 30.05.2026, 30/5/26.
  /// Header OCR can contain a label, so it can opt out of strict validation.
  static List<DateTime> parseDates(String raw, {bool strict = true}) {
    raw = raw.trim();
    final out = <DateTime>[];
    var end = 0;
    for (final m in _writtenDate.allMatches(raw)) {
      final separated = end == 0
          ? m.start == 0
          : _dateSeparator.hasMatch(raw.substring(end, m.start));
      if (strict && !separated) {
        return [];
      }
      end = m.end;
      final d = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      var y = int.parse(m.group(3)!);
      if (y < 100) y += 2000;
      final date = DateTime(y, mo, d);
      if (date.year == y && date.month == mo && date.day == d) {
        out.add(date);
      } else if (strict) {
        return [];
      }
    }
    return strict && end != raw.length ? [] : out;
  }

  ProductModel? matchProduct(String name, double? price) {
    final inSection = products.where(
      (p) => p.section == sectionId && p.isActive,
    );
    final candidates = price == null
        ? inSection
        : inSection.where((p) => p.price == price);
    String key(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final k = key(name);
    if (k.length >= 3) {
      final byName = candidates.where((p) {
        final pk = key(p.name);
        return pk.isNotEmpty && (pk.contains(k) || k.contains(pk));
      }).toList();
      if (byName.length == 1) return byName.single;
      if (byName.length > 1) return null;
    }
    if (price != null && candidates.length == 1) return candidates.single;
    return null;
  }

  String _productName(ExtractedPage header, ExtractedRow row) =>
      row[FormColumn.product].isNotEmpty
      ? row[FormColumn.product]
      : header.product;

  MachineModel? _matchMachine(int? number) => machines
      .where((m) => m.section == sectionId && m.isActive && m.number == number)
      .firstOrNull;

  /// Only product, machine and at least one pouch weight are required here.
  /// Optional measurements may be blank, but a supplied value must be valid.
  List<String> issues(ExtractedPage header, ExtractedRow row) {
    final price = parseFinite(row[FormColumn.price]);
    final machine = int.tryParse(row[FormColumn.machine], radix: 10);
    final moisture = parseFinite(row[FormColumn.moisture]);
    return [
      if (row[FormColumn.machine].isEmpty)
        'Enter a machine number.'
      else if (machine == null || machine <= 0)
        'Enter a positive whole machine number.'
      else if (_matchMachine(machine) == null)
        'Machine $machine is not registered in this section.',
      if (row[FormColumn.price].isNotEmpty && !_positive(price))
        'Enter a valid positive price.'
      else if (matchProduct(_productName(header, row), price) == null)
        'Match the product and price to the catalogue for this section.',
      if (_weightColumns.every((c) => row[c].isEmpty))
        'Enter at least one pouch weight.',
      for (final c in _weightColumns)
        if (row[c].isNotEmpty && !_positive(parseFinite(row[c])))
          '${c.label} must be a finite number greater than zero.',
      if (row[FormColumn.moisture].isNotEmpty &&
          (moisture == null ||
              !moisture.isFinite ||
              moisture < 0 ||
              moisture > 100))
        'Moisture must be between 0 and 100.',
      if (row[FormColumn.dateCoding].isNotEmpty &&
          parseDates(row[FormColumn.dateCoding]).isEmpty)
        _invalidDateCode,
    ];
  }

  static bool _positive(double? value) =>
      value != null && value.isFinite && value > 0;

  PackingEntryModel convert(ExtractedPage header, ExtractedRow row) {
    final now = _clock();
    final price = parseFinite(row[FormColumn.price]);
    final productName = _productName(header, row);
    final product = matchProduct(productName, price);
    final machineNo = int.tryParse(row[FormColumn.machine], radix: 10) ?? 0;
    final machine = _matchMachine(machineNo);

    final sheetDay = parseDates(header.date, strict: false).firstOrNull;
    final rawCoding = row[FormColumn.dateCoding];
    final coding = parseDates(rawCoding);
    if (rawCoding.trim().isNotEmpty && coding.isEmpty) {
      throw FormatException(_invalidDateCode, rawCoding);
    }
    final mfg = coding.isNotEmpty ? coding.first : (sheetDay ?? now);
    final exp = coding.length > 1
        ? coding[1]
        : mfg.add(Duration(days: product?.expiryDays ?? 120));

    // A blank pouch stays in its own column rather than shifting later weights.
    double? pw(int i) => parseFinite(row[_weightColumns[i]]);
    final w = row.weights;
    final moisture = parseFinite(row[FormColumn.moisture]);
    final printing = row[FormColumn.printing].toLowerCase();
    final printingStatus = switch (printing) {
      _
          when RegExp(
            r'^(ok|okay|o\.?k\.?|✓|√|good|theek)$',
          ).hasMatch(printing) =>
        'okay',
      'not okay' ||
      'not ok' ||
      'not_okay' ||
      'bad' ||
      'fail' ||
      'failed' ||
      'smudged' ||
      'illegible' => 'not_okay',
      _ => 'na',
    };

    final created = sheetDay == null
        ? now
        : DateTime(
            sheetDay.year,
            sheetDay.month,
            sheetDay.day,
            now.hour,
            now.minute,
          );
    return PackingEntryModel(
      id: '',
      machineId: machine?.id ?? '',
      machineNumber: machineNo,
      section: sectionId,
      productId: product?.id ?? '',
      productName: product?.name ?? productName,
      price: price ?? product?.price ?? 0,
      shift: shift,
      operatorId: operatorId,
      operatorName: operatorName,
      dateCodingManufacture: mfg,
      dateCodingExpiry: exp,
      grossWeight:
          product?.weightGrams ??
          (w.isEmpty ? 0 : w.reduce((a, b) => a + b) / w.length),
      pouch1Weight: pw(0),
      pouch2Weight: pw(1),
      pouch3Weight: pw(2),
      pouch4Weight: pw(3),
      moistureIdeal: product?.moistureMax,
      moistureActual: moisture,
      weightStatus: product == null
          ? 'na'
          : StatusUtils.weightStatusOfPouches(
              [pw(0), pw(1), pw(2), pw(3)],
              product.weightGrams,
              toleranceGreen: product.weightToleranceGreen,
              toleranceYellow: product.weightToleranceYellow,
            ),
      printingStatus: printingStatus,
      printingRemarks: printingStatus == 'okay' || printing.isEmpty
          ? null
          : row[FormColumn.printing],
      // The paper form has no leakage column.
      leakageStatus: 'na',
      moistureStatus: moisture != null && product != null
          ? StatusUtils.moistureStatus(
              moisture,
              product.moistureMax,
              product.moistureYellowMax,
            )
          : 'na',
      createdAt: created,
      updatedAt: now,
      customFields: {
        'source': sourceLabel,
        if (row[FormColumn.time].isNotEmpty) 'time': row[FormColumn.time],
        if (row[FormColumn.qcSign].isNotEmpty) 'qcSign': row[FormColumn.qcSign],
        if (row[FormColumn.recheck].isNotEmpty)
          'recheck': row[FormColumn.recheck],
        if (row[FormColumn.remarks].isNotEmpty)
          'remarks': row[FormColumn.remarks],
      },
    );
  }
}
