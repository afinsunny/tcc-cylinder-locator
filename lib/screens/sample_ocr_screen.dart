import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_scope.dart';
import '../core/sample_truth.dart';
import '../services/ocr_service.dart';
import '../widgets/photo_boxes_view.dart';

/// Debug screen: runs the OCR pipeline on the bundled test photos and
/// compares the result with the IDs read by eye.
class SampleOcrScreen extends StatefulWidget {
  const SampleOcrScreen({super.key});
  @override
  State<SampleOcrScreen> createState() => _SampleOcrScreenState();
}

class _SampleOcrScreenState extends State<SampleOcrScreen> {
  final _results = <SampleTruth, OcrResult>{};
  String? _error;
  bool _running = false;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _results.clear();
      _error = null;
    });
    final ocr = AppScope.of(context).ocr;
    try {
      final tmp = await getTemporaryDirectory();
      for (final t in sampleTruths) {
        final data = await rootBundle.load(t.asset);
        final f = File(p.join(tmp.path, p.basename(t.asset)));
        await f.writeAsBytes(data.buffer.asUint8List());
        final r = await ocr.scan(f.path);
        if (!mounted) return;
        setState(() => _results[t] = r);
      }
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('OCR test on sample photos')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow),
            label: const Text('Run OCR on bundled sample photos'),
            onPressed: _running ? null : _run,
          ),
          if (_running) const LinearProgressIndicator(),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red)),
          for (final e in _results.entries) _card(e.key, e.value),
        ],
      ),
    );
  }

  Widget _card(SampleTruth t, OcrResult r) {
    final found = r.detections.map((d) => d.id).toList();
    final s = scoreSample(t, found);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.basename(t.asset),
                style: Theme.of(context).textTheme.titleMedium),
            Text('Found ${found.length} IDs in '
                '${(r.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s'),
            Text('Sure IDs found: ${s.foundSure.length}/${t.sure.length}  '
                'Uncertain found: ${s.foundUncertain.length}/${t.uncertain.length}'),
            Text('1-char-off reads: ${s.nearMisses.join(', ')}'),
            Text('Other IDs (false positives?): ${s.falsePositives.join(', ')}'),
            Text('All found: ${found.join(', ')}'),
            const SizedBox(height: 8),
            PhotoBoxesView(
              imagePath: r.image.path,
              imageWidth: r.image.width,
              imageHeight: r.image.height,
              boxes: [for (final d in r.detections) LabeledBox(d.box, d.id)],
              height: 260,
            ),
            ExpansionTile(
              title: Text('Raw OCR lines (${r.allLines.length})'),
              children: [
                SelectableText(r.allLines
                    .map((l) => '[${l.rotation}°] ${l.text}')
                    .join('\n')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
