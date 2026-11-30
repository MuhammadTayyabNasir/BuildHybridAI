import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';

import '../assistant/assistant_intent.dart';
import '../assistant/cloud_models.dart';
import '../assistant/hybrid_ai.dart';
import 'extracted_form.dart';

/// Reads scanned pages / photos with cloud Gemini (vision), through Firebase
/// AI Logic so App Check protects the call. Works on Android, iOS and web.
/// Falls back to the older model when the newest one is overloaded.
class CloudFormReader {
  CloudFormReader({
    GenerativeModel Function(String model)? modelFactory,
    CloudModelFallback? fallback,
  }) : _factory = modelFactory ?? _firebaseModel,
       _fallback = fallback ?? CloudModelFallback.shared;

  final GenerativeModel Function(String model) _factory;
  final CloudModelFallback _fallback;
  final _models = <String, GenerativeModel>{};

  static GenerativeModel _firebaseModel(String model) =>
      FirebaseAI.googleAI().generativeModel(
        model: model,
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
          temperature: 0,
        ),
      );

  Future<String> read(Uint8List bytes, String mimeType) async {
    final content = [
      Content.multi([
        TextPart(formExtractionInstructions),
        InlineDataPart(mimeType, bytes),
      ]),
    ];
    final res = await _fallback.run(
      (m) => _models.putIfAbsent(m, () => _factory(m)).generateContent(content),
      primaryTimeout: const Duration(seconds: 45),
      fallbackTimeout: const Duration(seconds: 120),
    );
    final text = res.text;
    if (text == null || text.trim().isEmpty) throw StateError('empty reply');
    return text;
  }
}

/// Structures OCR text from the phone's camera with the hybrid model:
/// Gemini Nano on-device when available (fully offline with on-device OCR),
/// cloud Gemini otherwise.
class OcrTextStructurer {
  const OcrTextStructurer(this.ai);
  final HybridAi ai;

  Future<({ExtractedPage? page, AnswerSource source})> structure(
    String ocrText,
  ) async {
    final answer = await ai.generate(
      '$formExtractionInstructions\n'
      'The page was read by OCR; columns may be out of order and a ditto mark may appear as '
      '" or 11. OCR text:\n$ocrText',
    );
    if (answer == null) return (page: null, source: AnswerSource.rules);
    final page = ExtractedPage.parseModel(answer.text, 1);
    if (page != null) DittoFill.apply(page.rows);
    return (page: page, source: answer.source);
  }
}
