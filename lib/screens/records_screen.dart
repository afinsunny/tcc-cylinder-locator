import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_scope.dart';
import '../core/id_parser.dart';
import '../models/models.dart';
import 'find_screen.dart';
import 'sample_ocr_screen.dart';

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key});
  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  String _filter = '';
  bool _hideReleased = false;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Records'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => _menu(context, v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'export', child: Text('Export JSON')),
              PopupMenuItem(value: 'import', child: Text('Import JSON')),
              PopupMenuItem(value: 'clear', child: Text('Clear all data')),
              PopupMenuItem(
                  value: 'sample', child: Text('Test OCR on sample photos')),
            ],
          ),
        ],
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: scope.dataVersion,
        builder: (context, _, _) => FutureBuilder<List<CylinderStack>>(
          future: scope.repo.getStacks(),
          builder: (context, snap) {
            final stacks = [...?snap.data]
              ..sort((a, b) => a.slotName.compareTo(b.slotName));
            final total =
                stacks.fold<int>(0, (n, s) => n + s.cylinders.length);
            final released = stacks.fold<int>(
                0,
                (n, s) =>
                    n +
                    s.cylinders
                        .where((c) => c.status == CylinderStatus.released)
                        .length);
            final q = IdParser.compact(_filter);
            bool match(Cylinder c) =>
                (q.isEmpty || IdParser.compact(c.id).contains(q)) &&
                (!_hideReleased || c.status != CylinderStatus.released);
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text('${stacks.length} stacks · $total cylinders · '
                    '$released released'),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Filter by ID or slot',
                    prefixIcon: Icon(Icons.filter_list),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _filter = v),
                ),
                SwitchListTile(
                  title: const Text('Hide released'),
                  value: _hideReleased,
                  onChanged: (v) => setState(() => _hideReleased = v),
                ),
                if (stacks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No stacks saved yet. Use "Scan" first.'),
                  ),
                for (final s in stacks)
                  if (_slotMatches(s, q) || s.cylinders.any(match))
                    Card(
                      child: ExpansionTile(
                        leading: const Icon(Icons.grid_view),
                        title: Text('Slot ${s.slotName}'),
                        subtitle: Text('${s.cylinders.length} cylinders · '
                            '${formatDate(s.createdAt)}'),
                        children: [
                          StackPhoto(s),
                          for (final c in _visible(s, q, match))
                            ListTile(
                              dense: true,
                              title: Text(c.id),
                              subtitle: Text('Row ${c.row} · Col ${c.col}'),
                              trailing: c.status == CylinderStatus.released
                                  ? const Chip(label: Text('released'))
                                  : null,
                            ),
                          TextButton.icon(
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Delete this stack'),
                            onPressed: () => _deleteStack(s),
                          ),
                        ],
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Cylinders of [s] to list: all (minus hidden released) when the filter
  /// matches the slot name, otherwise only those matching the filter.
  List<Cylinder> _visible(
      CylinderStack s, String q, bool Function(Cylinder) match) {
    final list = s.cylinders
        .where(_slotMatches(s, q)
            ? (c) => !_hideReleased || c.status != CylinderStatus.released
            : match)
        .toList()
      ..sort((a, b) =>
          a.row != b.row ? a.row.compareTo(b.row) : a.col.compareTo(b.col));
    return list;
  }

  bool _slotMatches(CylinderStack s, String q) =>
      q.isNotEmpty && IdParser.compact(s.slotName).contains(q);

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Yes')),
          ],
        ),
      ) ??
      false;

  Future<void> _deleteStack(CylinderStack s) async {
    final scope = AppScope.of(context);
    if (!await _confirm('Delete slot ${s.slotName}?',
        'Its ${s.cylinders.length} cylinder records and photo are removed.')) {
      return;
    }
    await scope.repo.deleteStack(s.id);
    scope.notifyChanged();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _menu(BuildContext context, String v) async {
    final scope = AppScope.of(context);
    try {
      switch (v) {
        case 'export':
          final json = await scope.repo.exportJson();
          final dir = await getTemporaryDirectory();
          final stamp = DateTime.now()
              .toIso8601String()
              .replaceAll(RegExp(r'[:.]'), '-')
              .substring(0, 19);
          final f = File(p.join(dir.path, 'tcc_cylinders_$stamp.json'));
          await f.writeAsString(json);
          await SharePlus.instance.share(ShareParams(
              files: [XFile(f.path, mimeType: 'application/json')],
              subject: 'TCC cylinder records'));
        case 'import':
          final file = await FilePicker.pickFile(
              type: FileType.custom, allowedExtensions: ['json']);
          if (file == null) return;
          final text = utf8.decode(await file.readAsBytes());
          if (!await _confirm('Import this file?',
              'All current records and orders will be REPLACED.')) {
            return;
          }
          await scope.repo.importJson(text);
          scope.notifyChanged();
          _snack('Imported.');
        case 'clear':
          if (!await _confirm('Clear ALL data?',
              'Deletes every stack, photo and order on this phone. '
                  'Export first if you need a backup.')) {
            return;
          }
          await scope.repo.clearAll();
          scope.notifyChanged();
          _snack('All data cleared.');
        case 'sample':
          if (!context.mounted) return;
          await Navigator.push(context,
              MaterialPageRoute(builder: (_) => const SampleOcrScreen()));
      }
    } catch (e) {
      if (mounted) _snack('Failed: $e');
    }
  }
}
