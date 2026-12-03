import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../app_scope.dart';
import '../core/detection.dart';
import '../core/id_parser.dart';
import '../core/inventory.dart';
import '../core/layout.dart';
import '../models/models.dart';
import '../services/ocr_service.dart';
import '../widgets/detection_editor.dart';
import '../widgets/photo_source.dart';
import '../widgets/suggest_field.dart';
import 'find_screen.dart' show formatDate;

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _godown = TextEditingController();
  final _slot = TextEditingController();
  bool _busy = false;
  OcrResult? _result;
  List<Detection> _detections = [];

  /// Saved data, for godown/slot suggestions and duplicate checks.
  List<CylinderStack> _scans = [];
  Map<String, CylinderLocation> _current = {};

  /// Compact IDs the user chose to MOVE to this slot from another slot.
  final Set<String> _moveHere = {};
  ValueNotifier<int>? _dataVersion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final v = AppScope.of(context).dataVersion;
    if (v != _dataVersion) {
      _dataVersion?.removeListener(_load);
      _dataVersion = v..addListener(_load);
      _load();
    }
  }

  @override
  void dispose() {
    _dataVersion?.removeListener(_load);
    _godown.dispose();
    _slot.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = AppScope.of(context).repo;
    final scans = await repo.getStacks();
    final current = await repo.getCurrentLocations();
    if (!mounted) return;
    setState(() {
      _scans = scans;
      _current = current;
      // Default godown: the one used last, else "Godown 1".
      if (_godown.text.trim().isEmpty) {
        final last = [...scans]
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _godown.text = last.isEmpty ? defaultGodown : last.first.godown;
      }
    });
  }

  String get _godownName =>
      _godown.text.trim().isEmpty ? defaultGodown : _godown.text.trim();

  Map<int, DuplicateInfo> get _duplicates =>
      findDuplicates(_detections, _current, _godownName, _slot.text.trim());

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
        _moveHere.clear();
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
    // Duplicates are skipped: a 2nd read of the same ID in this photo
    // always; an ID saved in another slot unless "Move to this slot" is on.
    final dups = _duplicates;
    final keep = indexesToSave(_detections.length, dups, _moveHere);
    final unique = [for (final i in keep) _detections[i]];
    final skipped = _detections.length - unique.length;
    final godown = _godownName;
    final scope = AppScope.of(context);
    final stackId = const Uuid().v4();
    final pos = assignRowsAndCols(unique.map((d) => d.box).toList());
    final stack = CylinderStack(
      id: stackId,
      godown: godown,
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
          ),
      ],
    );
    await scope.repo.saveStack(stack, sourcePhotoPath: r.image.path);
    scope.notifyChanged();
    if (!mounted) return;
    _snack(
      'Saved $godown · slot $slot with ${unique.length} cylinders.'
      '${skipped > 0 ? ' Skipped $skipped duplicate(s).' : ''}',
    );
    setState(() {
      _result = null;
      _detections = [];
      _moveHere.clear();
      _slot.clear();
    });
  }

  String _dupText(DuplicateInfo d) {
    if (d.kind == DuplicateKind.inThisPhoto) {
      final pos = assignRowsAndCols(_detections.map((x) => x.box).toList());
      final f = d.firstIndex!;
      return 'Read twice in this photo (also at row ${pos[f].row}, '
          'col ${pos[f].col}). Skipped.';
    }
    final l = d.savedAt!;
    final moving = _moveHere.contains(IdParser.compact(d.id));
    return 'Already saved: ${l.stack.godown} · slot ${l.stack.slotName} · '
        'row ${l.cylinder.row}, col ${l.cylinder.col} '
        '(scanned ${formatDate(l.stack.createdAt)}). '
        '${moving ? 'Will MOVE to this slot.' : 'Skipped.'}';
  }

  Widget _duplicatesCard(Map<int, DuplicateInfo> dups) {
    final list = dups.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    return Card(
      color: Colors.orange.shade50,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Colors.orange, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ListTile(
            leading: Icon(Icons.warning_amber, color: Colors.deepOrange),
            title: Text(
              'Duplicate IDs (not saved)',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              'Shown in orange on the photo. Turn on "Move here" '
              'if the cylinder really moved to this slot.',
            ),
          ),
          for (final d in list)
            d.kind == DuplicateKind.savedElsewhere
                ? SwitchListTile(
                    dense: true,
                    title: Text(
                      d.id,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(_dupText(d)),
                    secondary: const Text(
                      'Move\nhere',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11),
                    ),
                    value: _moveHere.contains(IdParser.compact(d.id)),
                    onChanged: (on) => setState(
                      () => on
                          ? _moveHere.add(IdParser.compact(d.id))
                          : _moveHere.remove(IdParser.compact(d.id)),
                    ),
                  )
                : ListTile(
                    dense: true,
                    title: Text(
                      d.id,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(_dupText(d)),
                  ),
        ],
      ),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final dups = r == null ? <int, DuplicateInfo>{} : _duplicates;
    final toSave = indexesToSave(_detections.length, dups, _moveHere).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Scan stack')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SuggestField(
            controller: _godown,
            options: knownGodowns(_scans),
            label: 'Godown',
            hint: defaultGodown,
            icon: Icons.warehouse,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          SuggestField(
            controller: _slot,
            options: knownSlots(_scans, _godownName),
            label: 'Slot',
            hint: 'e.g. A-01',
            icon: Icons.grid_view,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          PhotoButtons(onPick: _busy ? null : _pick),
          const SizedBox(height: 12),
          if (_busy)
            const BusyCard(
              'Reading IDs (4 angles)... this can take a few '
              'seconds.',
            ),
          if (r != null) ...[
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: ListTile(
                leading: const Icon(Icons.inventory_2, size: 36),
                title: Text(
                  '$toSave cylinders',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                subtitle: Text(
                  '${_detections.length} IDs read · OCR took '
                  '${(r.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s',
                ),
                trailing: dups.isEmpty
                    ? null
                    : Chip(
                        backgroundColor: Colors.orange,
                        label: Text(
                          'Duplicates: ${dups.length}',
                          style: const TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
              ),
            ),
            if (dups.isNotEmpty) _duplicatesCard(dups),
            DetectionEditor(
              image: r.image,
              detections: _detections,
              onChanged: (d) => setState(() => _detections = d),
              colorAt: (i) => dups[i] == null ? null : Colors.orange,
              badgeAt: (i) => dups[i] == null ? null : 'DUPLICATE',
              noteAt: (i) => dups[i] == null ? null : _dupText(dups[i]!),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.save),
              label: const Text('Save stack'),
              onPressed: _save,
            ),
            RawOcrText(
              r.allLines.map((l) => '[${l.rotation}°] ${l.text}').toList(),
            ),
          ],
        ],
      ),
    );
  }
}
