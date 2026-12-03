import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../core/id_parser.dart';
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
            LabeledBox(c.box, key == null ? c.id : '>> ${c.id} <<',
                color: key == null
                    ? (c.status == CylinderStatus.released
                        ? Colors.grey
                        : Colors.greenAccent)
                    : Colors.orangeAccent)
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

  Future<void> _search([String? text]) async {
    if (text != null) _q.text = text;
    final repo = AppScope.of(context).repo;
    final stacks = await repo.getStacks();
    final ids = [for (final s in stacks) ...s.cylinders.map((c) => c.id)];
    final r = searchIds(_q.text, ids);
    final loc = r.exact == null ? null : await repo.findCylinder(r.exact!);
    setState(() {
      _searched = true;
      _found = loc;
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
              labelText: 'Cylinder ID',
              hintText: 'G.C-1841-54 or 1841-54',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                  icon: const Icon(Icons.search), onPressed: _search),
            ),
            onSubmitted: (_) => _search(),
          ),
          const SizedBox(height: 12),
          if (_searched && f == null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.help_outline, color: Colors.orange),
                title: const Text('Not found'),
                subtitle: Text(_didYouMean.isEmpty
                    ? 'No saved cylinder has this ID.'
                    : 'Did you mean:'),
              ),
            ),
          if (f == null && _didYouMean.isNotEmpty)
            Wrap(spacing: 8, children: [
              for (final id in _didYouMean)
                ActionChip(label: Text(id), onPressed: () => _search(id)),
            ]),
          if (f != null) ...[
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.cylinder.id,
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    _kv('Slot', f.stack.slotName),
                    _kv('Row', '${f.cylinder.row} (1 = top)'),
                    _kv('Column', '${f.cylinder.col} (1 = left)'),
                    _kv(
                        'Status',
                        f.cylinder.status == CylinderStatus.released
                            ? 'RELEASED'
                            : 'In stock'),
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

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          SizedBox(width: 80, child: Text(k)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
      );
}

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String formatDate(DateTime d) => _date(d);
