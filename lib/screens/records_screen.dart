import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_scope.dart';
import '../core/id_parser.dart';
import '../core/inventory.dart';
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
                value: 'sample',
                child: Text('Test OCR on sample photos'),
              ),
            ],
          ),
        ],
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: scope.dataVersion,
        builder: (context, _, _) => FutureBuilder<List<CylinderStack>>(
          future: scope.repo.getStacks(),
          builder: (context, snap) {
            final scans = snap.data ?? const <CylinderStack>[];
            final now = currentLocations(scans);
            final groups = groupByGodown(scans);
            final total = now.length;
            final released = now.values
                .where((l) => l.cylinder.status == CylinderStatus.released)
                .length;
            final q = IdParser.compact(_filter);
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  '${groups.length} godowns · '
                  '${groups.fold<int>(0, (n, g) => n + g.slots.length)} slots · '
                  '${scans.length} scans · $total cylinders now · '
                  '$released released',
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Filter by ID, slot or godown',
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
                if (scans.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No scans saved yet. Use "Scan" first.'),
                  ),
                for (final g in groups)
                  if (_godownVisible(g, q)) _godownTile(g, q, now),
              ],
            );
          },
        ),
      ),
    );
  }

  bool _textMatches(String text, String q) =>
      q.isNotEmpty && IdParser.compact(text).contains(q);

  bool _cylMatches(Cylinder c, String q) =>
      (q.isEmpty || IdParser.compact(c.id).contains(q)) &&
      (!_hideReleased || c.status != CylinderStatus.released);

  bool _scanVisible(CylinderStack s, String q, bool parentMatched) =>
      parentMatched || q.isEmpty || s.cylinders.any((c) => _cylMatches(c, q));

  bool _slotVisible(SlotGroup sl, String q, bool parentMatched) {
    final m = parentMatched || _textMatches(sl.slotName, q);
    return sl.scans.any((s) => _scanVisible(s, q, m));
  }

  bool _godownVisible(GodownGroup g, String q) =>
      g.slots.any((sl) => _slotVisible(sl, q, _textMatches(g.name, q)));

  Widget _godownTile(
    GodownGroup g,
    String q,
    Map<String, CylinderLocation> now,
  ) {
    final gm = _textMatches(g.name, q);
    return Card(
      child: ExpansionTile(
        key: PageStorageKey('g:${g.name}'),
        initiallyExpanded: q.isNotEmpty,
        leading: const Icon(Icons.warehouse, size: 32),
        title: Text(
          g.name,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        subtitle: Text(
          '${g.slots.length} slots · ${g.cylindersNow} cylinders '
          'now · ${g.releasedNow} released · ${g.scanCount} scans',
        ),
        children: [
          for (final sl in g.slots)
            if (_slotVisible(sl, q, gm)) _slotTile(sl, q, gm, now),
        ],
      ),
    );
  }

  Widget _slotTile(
    SlotGroup sl,
    String q,
    bool parentMatched,
    Map<String, CylinderLocation> now,
  ) {
    final m = parentMatched || _textMatches(sl.slotName, q);
    final latest = sl.latest;
    final here = latest.cylinders
        .where((c) => now[IdParser.compact(c.id)]?.stack.id == latest.id)
        .length;
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: ExpansionTile(
        key: PageStorageKey('s:${sl.godown}|${sl.slotName}'),
        initiallyExpanded: q.isNotEmpty,
        leading: const Icon(Icons.grid_view),
        title: Text('Slot ${sl.slotName}'),
        subtitle: Text(
          '$here cylinders now · ${sl.scans.length} '
          'scan${sl.scans.length == 1 ? '' : 's'} · last '
          '${formatDate(latest.createdAt)}',
        ),
        children: [
          for (final s in sl.scans)
            if (_scanVisible(s, q, m))
              _scanTile(s, s.id == latest.id, q, m, now),
        ],
      ),
    );
  }

  Widget _scanTile(
    CylinderStack s,
    bool isLatest,
    String q,
    bool showAll,
    Map<String, CylinderLocation> now,
  ) {
    final cyls =
        s.cylinders
            .where(
              (c) => showAll
                  ? (!_hideReleased || c.status != CylinderStatus.released)
                  : _cylMatches(c, q),
            )
            .toList()
          ..sort(
            (a, b) => a.row != b.row
                ? a.row.compareTo(b.row)
                : a.col.compareTo(b.col),
          );
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: ExpansionTile(
        key: PageStorageKey('c:${s.id}'),
        leading: _thumb(s),
        title: Row(
          children: [
            Text(formatDate(s.createdAt)),
            const SizedBox(width: 8),
            if (isLatest)
              const Chip(
                label: Text('LATEST', style: TextStyle(fontSize: 10)),
                visualDensity: VisualDensity.compact,
              )
            else
              const Text(
                'history',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
          ],
        ),
        subtitle: Text('${s.cylinders.length} cylinders'),
        children: [
          StackPhoto(s),
          for (final c in cyls) _cylTile(c, s, now),
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete this scan'),
            onPressed: () => _deleteStack(s),
          ),
        ],
      ),
    );
  }

  Widget _cylTile(
    Cylinder c,
    CylinderStack s,
    Map<String, CylinderLocation> now,
  ) {
    final cur = now[IdParser.compact(c.id)];
    final movedTo = cur != null && cur.stack.id != s.id ? cur.stack : null;
    return ListTile(
      dense: true,
      title: Text(c.id),
      subtitle: Text(
        'Row ${c.row} · Col ${c.col}'
        '${movedTo == null ? '' : '\nNow in ${movedTo.godown} · slot '
                  '${movedTo.slotName}'}',
      ),
      trailing: c.status == CylinderStatus.released
          ? const Chip(label: Text('released'))
          : null,
    );
  }

  Widget _thumb(CylinderStack s) {
    final f = File(s.photoPath);
    if (s.photoPath.isEmpty || !f.existsSync()) {
      return const SizedBox(
        width: 48,
        height: 48,
        child: Icon(Icons.image_not_supported),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.file(
        f,
        width: 48,
        height: 48,
        fit: BoxFit.cover,
        cacheWidth: 96,
      ),
    );
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _deleteStack(CylinderStack s) async {
    final scope = AppScope.of(context);
    if (!await _confirm(
      'Delete this scan of ${s.godown} · slot ${s.slotName}?',
      'This scan (${formatDate(s.createdAt)}), its '
          '${s.cylinders.length} cylinder records and photo are removed. '
          'If it was the latest scan, the previous scan of the slot '
          'becomes current.',
    )) {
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
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(f.path, mimeType: 'application/json')],
              subject: 'TCC cylinder records',
            ),
          );
        case 'import':
          final file = await FilePicker.pickFile(
            type: FileType.custom,
            allowedExtensions: ['json'],
          );
          if (file == null) return;
          final text = utf8.decode(await file.readAsBytes());
          if (!await _confirm(
            'Import this file?',
            'All current records and orders will be REPLACED.',
          )) {
            return;
          }
          await scope.repo.importJson(text);
          scope.notifyChanged();
          _snack('Imported.');
        case 'clear':
          if (!await _confirm(
            'Clear ALL data?',
            'Deletes every stack, photo and order on this phone. '
                'Export first if you need a backup.',
          )) {
            return;
          }
          await scope.repo.clearAll();
          scope.notifyChanged();
          _snack('All data cleared.');
        case 'sample':
          if (!context.mounted) return;
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SampleOcrScreen()),
          );
      }
    } catch (e) {
      if (mounted) _snack('Failed: $e');
    }
  }
}
