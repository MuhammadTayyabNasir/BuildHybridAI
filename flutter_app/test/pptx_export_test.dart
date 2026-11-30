import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pma/presentation/pptx_export.dart';

// 1x1 orange PNG.
final _png = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x02,
  0x00,
  0x00,
  0x00,
  0x90,
  0x77,
  0x53,
  0xDE,
  0x00,
  0x00,
  0x00,
  0x0C,
  0x49,
  0x44,
  0x41,
  0x54,
  0x08,
  0xD7,
  0x63,
  0xF8,
  0xAF,
  0x6C,
  0x00,
  0x00,
  0x03,
  0x2A,
  0x01,
  0xB4,
  0x5A,
  0x3C,
  0x6F,
  0x61,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

void main() {
  test('builds a zip with slides, images and speaker notes', () {
    final bytes = PptxExport.build(
      title: 'PMA weekly review',
      slidePngs: [_png, _png],
      notes: ['First slide <notes> & more', 'Second'],
    );
    final zip = ZipDecoder().decodeBytes(bytes);
    final names = zip.files.map((f) => f.name).toSet();
    for (final p in [
      '[Content_Types].xml',
      'ppt/presentation.xml',
      'ppt/slides/slide1.xml',
      'ppt/slides/slide2.xml',
      'ppt/media/image2.png',
      'ppt/notesSlides/notesSlide1.xml',
    ]) {
      expect(names, contains(p));
    }
    final notes = String.fromCharCodes(
      zip.findFile('ppt/notesSlides/notesSlide1.xml')!.content as List<int>,
    );
    expect(notes, contains('&lt;notes&gt; &amp; more'));
    // Written for an external check with python-pptx.
    Directory('build').createSync(recursive: true);
    File('build/test_deck.pptx').writeAsBytesSync(bytes);
  });
}
