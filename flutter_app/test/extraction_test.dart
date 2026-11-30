import 'package:flutter_test/flutter_test.dart';
import 'package:pma/extraction/extracted_form.dart';
import 'package:pma/extraction/pdf_extraction_job.dart';
import 'package:pma/extraction/pdf_pages.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'dart:typed_data';
import 'package:pma/extraction/row_to_entry.dart';
import 'package:pma/models/machine_model.dart';
import 'package:pma/models/product_model.dart';

// Synthetic sheet text, shaped like the model's JSON reply.
const page1 = '''```json
{"date":"30-05-26","product":"Peri Peri","shift":"A","rows":[
 {"sr":"1","machine":"20","price":"20","time":"9:10","dateCoding":"30-5-26 / 29-9-26","w1":"18","w2":"18","w3":"19","w4":"18","product":"Masala","printing":"ok"},
 {"sr":"2","machine":"20","price":"\\"","time":"","dateCoding":"11","w1":"18","w2":"17","w3":"18","product":"\\"","printing":"〃"},
 {"sr":"3","machine":"50","price":"\\"","dateCoding":"\\"","w1":"40","w2":"38","w3":"40","product":"11","printing":"smudged"},
 {}
]}
```''';

void main() {
  group('DittoFill', () {
    test('fills ditto marks from the nearest real value above', () {
      final p = ExtractedPage.parseModel(page1, 1)!;
      expect(p.rows, hasLength(3)); // blank row dropped
      final filled = DittoFill.apply(p.rows);
      expect(filled, greaterThanOrEqualTo(6));
      expect(p.rows[1][FormColumn.price], '20');
      expect(p.rows[1][FormColumn.dateCoding], '30-5-26 / 29-9-26');
      expect(p.rows[1][FormColumn.product], 'Masala');
      expect(p.rows[1][FormColumn.printing], 'ok');
      expect(
        p.rows[2][FormColumn.product],
        'Masala',
      ); // "11" read as ditto in a text column
      expect(p.rows[2][FormColumn.price], '20'); // ditto under ditto
      expect(p.rows[1].origin[FormColumn.product], CellOrigin.ditto);
    });

    test('"11" in a numeric column is a number, not a ditto', () {
      final rows = [
        ExtractedRow({FormColumn.machine: '20'}),
        ExtractedRow({FormColumn.machine: '11'}),
      ];
      DittoFill.apply(rows);
      expect(rows[1][FormColumn.machine], '11');
    });

    test('ambiguous OCR dittos only fill text columns', () {
      final rows = [
        ExtractedRow({FormColumn.moisture: '5', FormColumn.product: 'Chips'}),
        ExtractedRow({FormColumn.moisture: '1', FormColumn.product: '11'}),
        ExtractedRow({FormColumn.moisture: 'ditto'}),
      ];
      expect(DittoFill.apply(rows), 2);
      expect(rows[1][FormColumn.moisture], '1');
      expect(rows[1][FormColumn.product], 'Chips');
      expect(rows[2][FormColumn.moisture], '1');
    });

    test('non-table replies are rejected', () {
      expect(ExtractedPage.parseModel('Sorry, I cannot read this.', 1), isNull);
    });
  });

  group('PdfExtractionJob', () {
    test(
      'retries a page, records a hard failure and resumes without re-reading',
      () async {
        final kv = <String, String>{};
        final calls = <int>[];
        var flaky = 0;
        Future<String> reader(int page) async {
          calls.add(page);
          if (page == 2 && flaky++ == 0) throw StateError('network');
          if (page == 3) return 'not json';
          return page1;
        }

        PdfExtractionJob job() => PdfExtractionJob(
          fileHash: 'abc',
          fileName: 'sheets.pdf',
          pageCount: 3,
          readPage: reader,
          readMeta: (k) => kv[k],
          writeMeta: (k, v) async => kv[k] = v,
          maxAttempts: 2,
          backoff: Duration.zero,
        );

        final first = job();
        await first.run();
        expect(first.pages.keys, unorderedEquals([1, 2]));
        expect(first.failures.keys, [3]);
        expect(calls, [1, 2, 2, 3, 3]);

        // A new job for the same file resumes from saved progress.
        calls.clear();
        final resumed = job();
        expect(resumed.pages.keys, unorderedEquals([1, 2]));
        await resumed.run();
        expect(calls, isEmpty); // failed page is skipped unless asked
        await resumed.run(retryFailed: true);
        expect(calls, [3, 3]);
        expect(resumed.allRows(), hasLength(6));
      },
    );
  });

  group('RowToEntry', () {
    late ExtractedPage p;
    late RowToEntry conv;

    setUp(() {
      p = ExtractedPage.parseModel(page1, 1)!;
      DittoFill.apply(p.rows);
      conv = RowToEntry(
        sectionId: 'peri_peri',
        shift: RowToEntry.normShift(p.shift),
        products: const [
          ProductModel(
            id: 'p1',
            name: 'Masala Peri',
            section: 'peri_peri',
            price: 20,
            weightGrams: 18,
            moistureMax: 0,
            moistureYellowMax: 0,
            expiryDays: 120,
          ),
        ],
        machines: const [
          MachineModel(id: 'm20', number: 20, section: 'peri_peri'),
        ],
        operatorId: 'u1',
        operatorName: 'qc',
        sourceLabel: 'pdf:cloud',
        clock: () => DateTime(2026, 11, 24, 10),
      );
    });

    test('maps a reviewed row with app status rules', () {
      expect(conv.issues(p, p.rows[0]), isEmpty);
      final e = conv.convert(p, p.rows[0]);
      expect(e.shift, 'morning');
      expect(e.productId, 'p1');
      expect(e.machineId, 'm20');
      expect(e.dateCodingManufacture, DateTime(2026, 5, 30));
      expect(e.dateCodingExpiry, DateTime(2026, 9, 29));
      expect(e.pouch3Weight, 19);
      expect(e.weightStatus, isNotEmpty);
      expect(e.printingStatus, 'okay');
      expect(e.createdAt.day, 30);
      final bad = conv.convert(p, p.rows[2]);
      expect(bad.printingStatus, 'not_okay');
      expect(bad.machineId, ''); // machine 50 not registered
    });

    test('rejects a date code if either supplied date is invalid', () {
      final row = p.rows.first;
      for (final code in ['31-02-26 / 30-06-26', '30-05-26 / unreadable']) {
        row.set(FormColumn.dateCoding, code);
        expect(conv.issues(p, row), [contains('date code')]);
        expect(() => conv.convert(p, row), throwsFormatException);
      }
      row.set(FormColumn.dateCoding, '');
      expect(conv.issues(p, row), isEmpty);
      expect(conv.convert(p, row).dateCodingManufacture, DateTime(2026, 5, 30));
      row.set(FormColumn.dateCoding, '29/5/26 / 30/6/26');
      expect(conv.issues(p, row), isEmpty);
      expect(conv.convert(p, row).dateCodingExpiry, DateTime(2026, 6, 30));
    });

    test('keeps unavailable QC statuses and empty pouch slots', () {
      final row = p.rows.first
        ..set(FormColumn.printing, '')
        ..set(FormColumn.w2, '');
      expect(conv.issues(p, row), isEmpty);
      final entry = conv.convert(p, row);
      expect(entry.printingStatus, 'na');
      expect(entry.leakageStatus, 'na');
      expect(entry.pouch2Weight, isNull);
      expect(entry.pouch3Weight, 19);
      row.set(FormColumn.printing, 'unclear');
      expect(conv.convert(p, row).printingStatus, 'na');
    });

    test('requires a registered machine and finite positive pouch weights', () {
      final row = p.rows.first;
      for (final machine in ['', '50', '20.5']) {
        row.set(FormColumn.machine, machine);
        expect(conv.issues(p, row).single.toLowerCase(), contains('machine'));
      }
      row.set(FormColumn.machine, '020');
      for (final weight in ['oops', 'NaN', 'Infinity', '0', '-2']) {
        row.set(FormColumn.w2, weight);
        expect(conv.issues(p, row).single, contains('Wt 2'));
      }
      row.set(FormColumn.w2, '18');
      expect(conv.issues(p, row), isEmpty);
    });

    test('requires a catalogue match and at least one pouch weight', () {
      final row = ExtractedRow({FormColumn.machine: '20'});
      expect(conv.issues(p, row), [
        contains('catalogue'),
        contains('pouch weight'),
      ]);
    });
  });

  test('PdfPages splits a document into single-page PDFs', () async {
    final doc = PdfDocument();
    doc.pages.add();
    doc.pages.add();
    final bytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    final pages = PdfPages(bytes);
    expect(pages.count, 2);
    final second = PdfDocument(inputBytes: await pages.page(2));
    expect(second.pages.count, 1);
    second.dispose();
    pages.dispose();
  });

  // Rows as gemini-3.5-flash-lite returned them for a real scanned sheet
  // (Nov 2026): every value read, but one column to the right.
  group('ColumnShift', () {
    const shifted =
        '''[{"date":"24-10-26","product":"Chips","shift":"B","rows":[
 {"sr":"1","machine":"20","price":"8:15","time":"24-10-26 / 23-3-27","dateCoding":"12","w1":"14","w2":"12","w3":"13","w4":"","product":"Chips Yogurt","moisture":"1.60","printing":"ok"},
 {"sr":"5","machine":"30","price":"","time":"\\"","dateCoding":"21","w1":"20","w2":"21","w3":"21","w4":"22","product":"\\"","printing":"ok"}
]}]''';

    test('moves a shifted page back one column', () {
      final p = ExtractedPage.parseModel(shifted, 1)!;
      final r = p.rows.first;
      expect(r[FormColumn.sr], '');
      expect(r[FormColumn.machine], '1');
      expect(r[FormColumn.price], '20');
      expect(r[FormColumn.time], '8:15');
      expect(r[FormColumn.dateCoding], '24-10-26 / 23-3-27');
      expect(r.weights, [12, 14, 12, 13]);
      expect(r[FormColumn.product], 'Chips Yogurt');
      expect(r[FormColumn.moisture], '1.60');
      final r2 = p.rows[1];
      expect(r2[FormColumn.machine], '5');
      expect(r2.weights, [21, 20, 21, 21]);
      expect(r2[FormColumn.recheck], '22');
      DittoFill.apply(p.rows);
      expect(r2[FormColumn.dateCoding], '24-10-26 / 23-3-27');
    });

    test('keeps aligned rows and both colliding values', () {
      final rows = [
        ExtractedRow.fromJson({
          'sr': '1',
          'machine': '20',
          'price': '8:15',
          'time': '24-10-26',
          'dateCoding': '12',
          'w1': '14',
          'w2': '12',
          'w3': '13',
          'w4': '22',
          'recheck': '23',
        }),
        ExtractedRow.fromJson({
          'sr': '3',
          'machine': '50',
          'price': '9:00',
          'time': '24-10-26',
          'dateCoding': '35',
          'w1': '35',
        }),
        ExtractedRow.fromJson({
          'sr': '3',
          'machine': '7',
          'price': '40',
          'time': '10:00',
          'dateCoding': '24-10-26',
          'w1': '30',
        }),
      ];
      expect(ColumnShift.repair(rows), isTrue);
      expect(rows[0][FormColumn.recheck], '22 / 23');
      expect(rows[2][FormColumn.machine], '7');
      expect(rows[2][FormColumn.time], '10:00');
    });

    test('leaves a correctly aligned page alone', () {
      final p = ExtractedPage.parseModel(page1, 1)!;
      expect(p.rows.first[FormColumn.machine], '20');
      expect(p.rows.first[FormColumn.time], '9:10');
    });
  });

  // Cells as gemini-3.8-flash copied them from a real sheet (Nov 30).
  test('WeightCells keeps the first number of a stacked weight', () {
    final rows = [
      ExtractedRow.fromJson({
        'w1': '21/\n20',
        'w2': '21',
        'w3': '21',
        'w4': '22 / ✓',
      }),
      ExtractedRow.fromJson({
        'w1': '12/12',
        'w2': '35/',
        'w3': 'abc',
        'w4': '',
      }),
    ];
    expect(WeightCells.clean(rows), 4);
    expect(rows[0].weights, [21, 21, 21, 22]);
    expect(rows[0].origin[FormColumn.w1], CellOrigin.ditto);
    expect(rows[1][FormColumn.w1], '12');
    expect(rows[1][FormColumn.w2], '35');
    expect(rows[1][FormColumn.w3], 'abc'); // left for the reviewer
  });

  // Rows as the review grid showed them for a real sheet (Nov 30): the date
  // code in Wt 1 and each weight one column right.
  test('repairTail moves the date code and weights back', () {
    final rows = [
      ExtractedRow.fromJson({
        'machine': '1',
        'price': '20',
        'time': '8:15',
        'dateCoding': '',
        'w1': '24-10-26\n23-3-27',
        'w2': '12/12',
        'w3': '14',
        'w4': '12',
        'recheck': '13 ✓',
      }),
      ExtractedRow.fromJson({
        'machine': '3',
        'price': '50',
        'dateCoding': '"',
        'w1': '"',
        'w2': '35/35',
        'w3': '35',
        'w4': '35',
        'recheck': '36',
      }),
      ExtractedRow.fromJson({
        'machine': '1',
        'price': '20',
        'time': '9:30',
        'dateCoding': '',
        'w1': '24-10-26 23-3-27',
        'w2': '12/12',
        'w3': '13',
        'w4': '14',
        'recheck': '14',
      }),
      ExtractedRow.fromJson({
        'machine': '5',
        'price': '30',
        'time': '10:00',
        'dateCoding': '24-10-26 / 23-3-27',
        'w1': '21',
        'w2': '22',
        'w3': '21',
        'w4': '20',
      }),
    ];
    expect(ColumnShift.repairTail(rows), isTrue);
    WeightCells.clean(rows);
    expect(rows[0][FormColumn.dateCoding], '24-10-26\n23-3-27');
    expect(rows[0].weights, [12, 14, 12, 13]);
    expect(rows[0][FormColumn.recheck], '');
    expect(rows[1][FormColumn.dateCoding], '"');
    expect(rows[1].weights, [35, 35, 35, 36]);
    expect(rows[2].weights, [12, 13, 14, 14]);
    // An already aligned row stays as it was.
    expect(rows[3].weights, [21, 22, 21, 20]);
  });

  // CodeRabbit: an aligned row with a ditto date must not shift just because
  // most of the page did.
  test('repairTail leaves aligned ditto-date rows alone', () {
    final rows = [
      ExtractedRow.fromJson({
        'machine': '1',
        'dateCoding': '',
        'w1': '24-10-26 23-3-27',
        'w2': '12',
        'w3': '14',
        'w4': '12',
        'recheck': '13',
      }),
      ExtractedRow.fromJson({
        'machine': '3',
        'dateCoding': '',
        'w1': '24-10-26 23-3-27',
        'w2': '35',
        'w3': '35',
        'w4': '35',
        'recheck': '36',
      }),
      ExtractedRow.fromJson({
        'machine': '5',
        'dateCoding': '"',
        'w1': '24',
        'w2': '25',
        'w3': '26',
        'w4': '27',
      }),
    ];
    expect(ColumnShift.repairTail(rows), isTrue);
    expect(rows[0].weights, [12, 14, 12, 13]);
    expect(rows[2][FormColumn.dateCoding], '"');
    expect(rows[2].weights, [24, 25, 26, 27]);
  });
}
