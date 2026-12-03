import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../app_scope.dart';
import '../core/detection.dart';
import '../core/id_parser.dart';
import '../core/layout.dart';
import '../models/models.dart';
import '../services/ocr_service.dart';
import '../widgets/detection_editor.dart';
import '../widgets/photo_source.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _slot = TextEditingController();
  bool _busy = false;
  OcrResult? _result;
  List<Detection> _detections = [];

  Future<void> _pick(ImageSource source) async {
    final path = await pickPhoto(context, source);
    if (path == null || !mounted) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      final r = await AppScope.of(context).ocr.scan(path);
      setState(() {
        _result = r;
        _detections = r.detections;
      });
    } catch (e) {
      _snack('OCR failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final r = _result;
    if (r == null) return;
    final slot = _slot.text.trim();
    if (slot.isEmpty) {
      _snack('Enter the slot name first (e.g. A-01).');
      return;
    }
    // Same ID twice in one photo is an OCR/typing mistake: keep the first.
    final seen = <String>{};
    final unique =
        _detections.where((d) => seen.add(IdParser.compact(d.id))).toList();
    if (unique.length != _detections.length) {
      _snack('Duplicate IDs removed: ${_detections.length - unique.length}');
    }
    final scope = AppScope.of(context);
    final stackId = const Uuid().v4();
    final pos = assignRowsAndCols(unique.map((d) => d.box).toList());
    final stack = CylinderStack(
      id: stackId,
      slotName: slot,
      photoPath: '',
      imageWidth: r.image.width,
      imageHeight: r.image.height,
      createdAt: DateTime.now(),
      cylinders: [
        for (var i = 0; i < unique.length; i++)
          Cylinder(
            id: unique[i].id,
            stackId: stackId,
            row: pos[i].row,
            col: pos[i].col,
            box: unique[i].box,
            confidence: unique[i].confidence,
          )
      ],
    );
    await scope.repo.saveStack(stack, sourcePhotoPath: r.image.path);
    scope.notifyChanged();
    if (!mounted) return;
    _snack('Saved slot $slot with ${unique.length} cylinders.');
    setState(() {
      _result = null;
      _detections = [];
      _slot.clear();
    });
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Scan stack')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          TextField(
            controller: _slot,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Godown slot',
              hintText: 'e.g. A-01',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.grid_view),
            ),
          ),
          const SizedBox(height: 12),
          PhotoButtons(onPick: _busy ? null : _pick),
          const SizedBox(height: 12),
          if (_busy)
            const BusyCard('Reading IDs (4 angles)... this can take a few '
                'seconds.'),
          if (r != null) ...[
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: ListTile(
                leading: const Icon(Icons.inventory_2, size: 36),
                title: Text('${_detections.length} cylinders found',
                    style: Theme.of(context).textTheme.titleLarge),
                subtitle: Text(
                    'OCR took ${(r.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s'),
              ),
            ),
            DetectionEditor(
              image: r.image,
              detections: _detections,
              onChanged: (d) => setState(() => _detections = d),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.save),
              label: const Text('Save stack'),
              onPressed: _save,
            ),
            RawOcrText(r.allLines
                .map((l) => '[${l.rotation}°] ${l.text}')
                .toList()),
          ],
        ],
      ),
    );
  }
}
