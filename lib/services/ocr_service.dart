import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/detection.dart';
import '../core/geometry.dart';
import '../core/id_parser.dart';

/// A photo normalised for OCR: EXIF rotation applied, size capped,
/// saved as a plain JPEG so on-screen pixels == OCR pixels.
class PreparedImage {
  final String path;
  final int width;
  final int height;
  const PreparedImage(this.path, this.width, this.height);
}

class OcrResult {
  final PreparedImage image;
  final List<Detection> detections;
  final List<OcrLine> allLines; // every line read, for troubleshooting
  final Duration elapsed;
  const OcrResult(this.image, this.detections, this.allLines, this.elapsed);
}

/// Runs Google ML Kit text recognition (on-device, offline).
///
/// Because caps can be at any angle (some upside down), the photo is read
/// 4 times: as-is and rotated 90/180/270 degrees. Boxes from rotated copies
/// are mapped back to the original photo, then duplicates are removed.
class OcrService {
  final IdParser parser;
  final int maxSide;
  final List<int> rotations;

  OcrService({
    IdParser? parser,
    this.maxSide = 3000,
    this.rotations = const [0, 90, 180, 270],
  }) : parser = parser ?? IdParser();

  Future<OcrResult> scan(String sourcePath) async {
    final sw = Stopwatch()..start();
    final tmp = await getTemporaryDirectory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final outDir = p.join(tmp.path, 'ocr_$stamp');
    await Directory(outDir).create(recursive: true);

    // Heavy image work runs off the UI thread.
    final maxSide = this.maxSide;
    final rotations = this.rotations;
    final prepared = await Isolate.run(
        () => _prepareAll(sourcePath, outDir, maxSide, rotations));

    final base = PreparedImage(prepared.first.path, prepared.first.width,
        prepared.first.height);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final lines = <OcrLine>[];
    try {
      for (final r in prepared) {
        final result =
            await recognizer.processImage(InputImage.fromFilePath(r.path));
        for (final block in result.blocks) {
          for (final line in block.lines) {
            final bb = line.boundingBox;
            final box = mapBoxFromRotated(
                Box(bb.left, bb.top, bb.right, bb.bottom),
                r.rotation,
                base.width.toDouble(),
                base.height.toDouble());
            lines.add(OcrLine(line.text, box,
                confidence: line.confidence, rotation: r.rotation));
          }
        }
        if (r.rotation != 0) {
          // Rotated copies are only needed for OCR.
          await File(r.path).delete().catchError((_) => File(r.path));
        }
      }
    } finally {
      await recognizer.close();
    }
    final detections = detectionsFromLines(lines, parser);
    sw.stop();
    return OcrResult(base, detections, lines, sw.elapsed);
  }
}

class _Prepared {
  final String path;
  final int width, height, rotation;
  const _Prepared(this.path, this.width, this.height, this.rotation);
}

List<_Prepared> _prepareAll(
    String src, String outDir, int maxSide, List<int> rotations) {
  final bytes = File(src).readAsBytesSync();
  var image = img.decodeImage(bytes);
  if (image == null) {
    throw const FormatException('Could not read the photo.');
  }
  image = img.bakeOrientation(image);
  final longest = math.max(image.width, image.height);
  if (longest > maxSide) {
    final scale = maxSide / longest;
    image = img.copyResize(image,
        width: (image.width * scale).round(),
        height: (image.height * scale).round(),
        interpolation: img.Interpolation.average);
  }
  final out = <_Prepared>[];
  for (final r in rotations) {
    final rotated = r == 0 ? image : img.copyRotate(image, angle: r);
    final path = p.join(outDir, 'rot_$r.jpg');
    File(path).writeAsBytesSync(img.encodeJpg(rotated, quality: 92));
    out.add(_Prepared(path, image.width, image.height, r));
  }
  return out;
}
