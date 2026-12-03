import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../core/detection.dart';
import '../core/geometry.dart';
import '../core/layout.dart';
import '../services/ocr_service.dart';
import 'photo_boxes_view.dart';

/// Asks for a cylinder ID. Returns the normalised ID, or null if cancelled.
Future<String?> showIdDialog(
  BuildContext context, {
  String initial = '',
  String title = 'Cylinder ID',
}) {
  final parser = AppScope.of(context).parser;
  final ctrl = TextEditingController(text: initial);
  String? error;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        void submit() {
          final t = ctrl.text.trim();
          final n =
              parser.normalize(t) ??
              parser.normalize('G.C-${t.replaceAll(RegExp(r'^[^0-9]+'), '')}');
          if (n == null) {
            setState(() => error = 'Not a valid ID (e.g. G.C-1841-54)');
          } else {
            Navigator.pop(ctx, n);
          }
        }

        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              hintText: 'G.C-1841-54',
              errorText: error,
            ),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('OK')),
          ],
        );
      },
    ),
  );
}

/// Photo with a box on every detected ID, plus an editable list.
/// Tap a box to edit/delete it; tap empty photo area to add a missing ID.
class DetectionEditor extends StatelessWidget {
  final PreparedImage image;
  final List<Detection> detections;
  final ValueChanged<List<Detection>> onChanged;

  /// Optional colour per ID (e.g. red for wrong cylinder in verification).
  final Color Function(Detection d)? colorFor;

  /// Optional per-index overrides (e.g. duplicates on the Scan screen):
  /// box colour, a badge before the ID ("DUPLICATE"), and a note line.
  final Color? Function(int index)? colorAt;
  final String? Function(int index)? badgeAt;
  final String? Function(int index)? noteAt;
  final bool showRowCol;

  const DetectionEditor({
    super.key,
    required this.image,
    required this.detections,
    required this.onChanged,
    this.colorFor,
    this.colorAt,
    this.badgeAt,
    this.noteAt,
    this.showRowCol = true,
  });

  @override
  Widget build(BuildContext context) {
    final pos = assignRowsAndCols(detections.map((d) => d.box).toList());
    final order = List<int>.generate(detections.length, (i) => i)
      ..sort((a, b) {
        final c = pos[a].row.compareTo(pos[b].row);
        return c != 0 ? c : pos[a].col.compareTo(pos[b].col);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PhotoBoxesView(
          imagePath: image.path,
          imageWidth: image.width,
          imageHeight: image.height,
          boxes: [
            for (var i = 0; i < detections.length; i++)
              LabeledBox(
                detections[i].box,
                badgeAt?.call(i) == null
                    ? detections[i].id
                    : '${badgeAt!(i)} ${detections[i].id}',
                color:
                    colorAt?.call(i) ??
                    colorFor?.call(detections[i]) ??
                    Colors.greenAccent,
              ),
          ],
          onTap: (x, y) => _onPhotoTap(context, x, y),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            'Tap a box to fix or delete it. Tap the photo where an ID was '
            'missed to add it. Pinch to zoom.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        for (final i in order)
          ListTile(
            dense: true,
            leading: showRowCol
                ? CircleAvatar(
                    radius: 18,
                    child: Text(
                      'R${pos[i].row}\nC${pos[i].col}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 10),
                    ),
                  )
                : null,
            title: Text(
              badgeAt?.call(i) == null
                  ? detections[i].id
                  : '${detections[i].id}  · ${badgeAt!(i)}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: colorAt?.call(i) != null
                    ? Colors.deepOrange
                    : colorFor?.call(detections[i]) == Colors.redAccent
                    ? Colors.red
                    : null,
              ),
            ),
            subtitle: Text(
              (noteAt?.call(i) == null ? '' : '${noteAt!(i)}\n') +
                  (detections[i].confidence >= 1
                      ? 'entered by hand'
                      : 'OCR confidence ${(detections[i].confidence * 100).round()}%'
                            '${detections[i].rotation != 0 ? ' · read rotated ${detections[i].rotation}°' : ''}'),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit),
                  onPressed: () => _edit(context, i),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(i),
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _delete(int i) => onChanged([...detections]..removeAt(i));

  Future<void> _edit(BuildContext context, int i) async {
    final id = await showIdDialog(
      context,
      initial: detections[i].id,
      title: 'Edit ID',
    );
    if (id == null) return;
    final list = [...detections];
    list[i] = list[i].copyWith(id: id, confidence: 1.0);
    onChanged(list);
  }

  Future<void> _onPhotoTap(BuildContext context, double x, double y) async {
    final hit = detections.indexWhere(
      (d) =>
          d.box.contains(x, y) ||
          d.box.intersect(Box(x - 30, y - 30, x + 30, y + 30)).area > 0,
    );
    if (hit >= 0) {
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Wrap(
            children: [
              ListTile(title: Text(detections[hit].id)),
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Edit ID'),
                onTap: () => Navigator.pop(ctx, 'edit'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ],
          ),
        ),
      );
      if (!context.mounted) return;
      if (action == 'edit') await _edit(context, hit);
      if (action == 'delete') _delete(hit);
      return;
    }
    final id = await showIdDialog(context, title: 'Add missing ID here');
    if (id == null) return;
    // New box: same size as a typical detected box, centred on the tap.
    double w = image.width / 12, h = image.width / 50;
    if (detections.isNotEmpty) {
      final ws = detections.map((d) => d.box.width).toList()..sort();
      final hs = detections.map((d) => d.box.height).toList()..sort();
      w = ws[ws.length ~/ 2];
      h = hs[hs.length ~/ 2];
    }
    onChanged([
      ...detections,
      Detection(
        id: id,
        box: Box(x - w / 2, y - h / 2, x + w / 2, y + h / 2),
        confidence: 1.0,
      ),
    ]);
  }
}
