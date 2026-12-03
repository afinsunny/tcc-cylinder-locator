// Runs the real ML Kit OCR pipeline on the bundled sample photos.
// Needs an Android phone or emulator:
//   flutter test integration_test/ocr_samples_test.dart -d <device-id>
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tcc_cylinder_locator/core/sample_truth.dart';
import 'package:tcc_cylinder_locator/services/ocr_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('OCR accuracy on test_photos', (tester) async {
    final ocr = OcrService();
    final tmp = await getTemporaryDirectory();
    final report = StringBuffer('\nOCR_REPORT_START\n');
    for (final t in sampleTruths) {
      final data = await rootBundle.load(t.asset);
      final f = File(p.join(tmp.path, p.basename(t.asset)));
      await f.writeAsBytes(data.buffer.asUint8List());
      final r = await ocr.scan(f.path);
      final found = r.detections.map((d) => d.id).toList();
      final s = scoreSample(t, found);
      report
        ..writeln('photo: ${p.basename(t.asset)} '
            '(${r.image.width}x${r.image.height}, '
            '${r.elapsed.inMilliseconds} ms)')
        ..writeln('  found: ${found.join(', ')}')
        ..writeln('  sure matched: ${s.foundSure.length}/${t.sure.length} '
            '${s.foundSure}')
        ..writeln('  uncertain matched: ${s.foundUncertain.length}/'
            '${t.uncertain.length} ${s.foundUncertain}')
        ..writeln('  1-char-off: ${s.nearMisses}')
        ..writeln('  other: ${s.falsePositives}')
        ..writeln('  raw lines:');
      for (final l in r.allLines) {
        report.writeln('    [${l.rotation}] ${l.text}');
      }
    }
    report.writeln('OCR_REPORT_END');
    // ignore: avoid_print
    print(report);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
