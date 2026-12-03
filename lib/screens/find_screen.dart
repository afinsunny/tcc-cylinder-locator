import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../core/id_parser.dart';
import '../core/inventory.dart';
import '../models/models.dart';
import '../widgets/photo_boxes_view.dart';

/// Stack photo with one cylinder highlighted (others shown faintly).
class StackPhoto extends StatelessWidget {
  final CylinderStack stack;
  final String? highlightId;
  const StackPhoto(this.stack, {super.key, this.highlightId});

  @override
  Widget build(BuildContext context) {
    final key = highlightId == null ? null : IdParser.compact(highlightId!);
    return PhotoBoxesView(
      imagePath: stack.photoPath,
      imageWidth: stack.imageWidth,
      imageHeight: stack.imageHeight,
      boxes: [
        for (final c in stack.cylinders)
          if (key == null || IdParser.compact(c.id) == key)
            LabeledBox(
              c.box,
              key == null ? c.id : '>> ${c.id} <<',
              color: key == null
                  ? (c.status == CylinderStatus.released
                        ? Colors.grey
                        : Colors.greenAccent)
                  : Colors.orangeAccent,
            )
          else
            LabeledBox(c.box, '', color: Colors.white54),
      ],
    );
  }
}

class FindScreen extends StatefulWidget {
  const FindScreen({super.key});
  @override
  State<FindScreen> createState() => _FindScreenState();
}

class _FindScreenState extends State<FindScreen> {
  final _q = TextEditingController();
  CylinderLocation? _found;
  List<String> _didYouMean = [];
  bool _searched = false;

  /// Current place of every saved cylinder (for the typeahead).
  Map<String, CylinderLocation> _all = {};
  List<CylinderLocation> _suggestions = [];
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
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final all = await AppScope.of(context).repo.getCurrentLocations();
    if (!mounted) return;
    setState(() {
      _all = all;
      _suggestions = suggestIds(_q.text, _all.values);
      // Refresh an open result (e.g. it was rescanned or released).
      final f = _found;
      if (f != null) _found = _all[IdParser.compact(f.cylinder.id)];
    });
  }

  /// Typing: update the suggestion list; "did you mean" when nothing matches.
  void _onTyped(String text) {
    final sugg = suggestIds(text, _all.values);
    setState(() {
      _found = null;
      _suggestions = sugg;
      _searched = text.trim().isNotEmpty && sugg.isEmpty;
      _didYouMean = sugg.isEmpty
          ? searchIds(text, _all.values.map((l) => l.cylinder.id)).didYouMean
          : [];
    });
  }

  void _open(CylinderLocation l) {
    FocusScope.of(context).unfocus();
    setState(() {
      _q.text = l.cylinder.id;
      _found = l;
      _suggestions = [];
      _didYouMean = [];
      _searched = true;
    });
  }

  /// Search button / keyboard "done": exact ID, else the only suggestion.
  void _search([String? text]) {
    if (text != null) _q.text = text;
    final r = searchIds(_q.text, _all.values.map((l) => l.cylinder.id));
    final sugg = suggestIds(_q.text, _all.values);
    final loc = r.exact != null
        ? _all[IdParser.compact(r.exact!)]
        : (sugg.length == 1 ? sugg.single : null);
    if (loc != null) return _open(loc);
    setState(() {
      _searched = true;
      _found = null;
      _suggestions = sugg;
      _didYouMean = r.didYouMean;
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = _found;
    return Scaffold(
      appBar: AppBar(title: const Text('Find cylinder')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          TextField(
            controller: _q,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Cylinder ID (type any part)',
              hintText: 'e.g. 18, 55-2, gc18, 1841-54',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _q.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _q.clear();
                        _onTyped('');
                      },
                    ),
            ),
            onChanged: _onTyped,
            onSubmitted: (_) => _search(),
          ),
          if (_all.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('No cylinders saved yet. Use "Scan" first.'),
            ),
          if (f == null && _suggestions.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
              child: Text(
                '${_suggestions.length}${_suggestions.length == 50 ? '+' : ''}'
                ' matching cylinders: tap one',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Card(
              child: Column(
                children: [
                  for (final l in _suggestions)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.propane_tank_outlined),
                      title: _highlighted(l.cylinder.id, _q.text),
                      subtitle: Text(
                        '${l.stack.godown} · Slot '
                        '${l.stack.slotName} · Row ${l.cylinder.row}, '
                        'Col ${l.cylinder.col}',
                      ),
                      trailing: l.cylinder.status == CylinderStatus.released
                          ? const Chip(label: Text('released'))
                          : const Icon(Icons.chevron_right),
                      onTap: () => _open(l),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_searched && f == null && _suggestions.isEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.help_outline, color: Colors.orange),
                title: const Text('Not found'),
                subtitle: Text(
                  _didYouMean.isEmpty
                      ? 'No saved cylinder has this ID.'
                      : 'Did you mean:',
                ),
              ),
            ),
          if (f == null && _suggestions.isEmpty && _didYouMean.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final id in _didYouMean)
                  ActionChip(label: Text(id), onPressed: () => _search(id)),
              ],
            ),
          if (f != null) ...[
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.cylinder.id,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    _kv('Godown', f.stack.godown),
                    _kv('Slot', f.stack.slotName),
                    _kv('Row', '${f.cylinder.row} (1 = top)'),
                    _kv('Column', '${f.cylinder.col} (1 = left)'),
                    _kv(
                      'Status',
                      f.cylinder.status == CylinderStatus.released
                          ? 'RELEASED'
                          : 'In stock',
                    ),
                    _kv('Scanned', _date(f.stack.createdAt)),
                  ],
                ),
              ),
            ),
            StackPhoto(f.stack, highlightId: f.cylinder.id),
          ],
        ],
      ),
    );
  }

  /// The ID with the typed part in bold orange (when it lines up).
  Widget _highlighted(String id, String query) {
    final q = searchKey(query);
    // Map each compact character back to its index in [id].
    final idx = <int>[];
    for (var i = 0; i < id.length; i++) {
      if (RegExp(r'[A-Za-z0-9]').hasMatch(id[i])) idx.add(i);
    }
    final at = searchKey(id).indexOf(q);
    if (q.isEmpty || at < 0) {
      return Text(id, style: const TextStyle(fontWeight: FontWeight.bold));
    }
    final from = idx[at], to = idx[at + q.length - 1] + 1;
    return Text.rich(
      TextSpan(
        style: const TextStyle(fontWeight: FontWeight.bold),
        children: [
          TextSpan(text: id.substring(0, from)),
          TextSpan(
            text: id.substring(from, to),
            style: const TextStyle(
              color: Colors.deepOrange,
              decoration: TextDecoration.underline,
            ),
          ),
          TextSpan(text: id.substring(to)),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        SizedBox(width: 80, child: Text(k)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    ),
  );
}

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String formatDate(DateTime d) => _date(d);
