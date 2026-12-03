import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../app_scope.dart';
import '../core/detection.dart';
import '../core/id_parser.dart';
import '../core/order_verifier.dart';
import '../models/models.dart';
import '../services/ocr_service.dart';
import '../widgets/detection_editor.dart';
import '../widgets/photo_source.dart';
import 'find_screen.dart' show formatDate;

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Release orders')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('New order'),
        onPressed: () => _newOrder(context),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: scope.dataVersion,
        builder: (context, _, _) => FutureBuilder<List<ReleaseOrder>>(
          future: scope.repo.getOrders(),
          builder: (context, snap) {
            final orders = [...?snap.data]
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
            if (orders.isEmpty) {
              return const Center(
                  child: Text('No orders yet. Tap "New order".'));
            }
            return ListView(children: [
              for (final o in orders)
                ListTile(
                  leading: Icon(
                      o.status == OrderStatus.verified
                          ? Icons.verified
                          : Icons.local_shipping,
                      color: o.status == OrderStatus.verified
                          ? Colors.green
                          : null),
                  title: Text(o.name),
                  subtitle: Text('${o.cylinderIds.length} cylinders · '
                      '${o.status == OrderStatus.verified ? 'verified ${formatDate(o.verifiedAt!)}' : 'open'}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => OrderDetailScreen(order: o))),
                ),
            ]);
          },
        ),
      ),
    );
  }

  Future<void> _newOrder(BuildContext context) async {
    final scope = AppScope.of(context);
    final name = TextEditingController();
    final ids = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New release order'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(
                  labelText: 'Order name', hintText: 'e.g. Chennai'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ids,
              minLines: 5,
              maxLines: 12,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Cylinder IDs (one per line)',
                hintText: 'G.C-1841-54\nG.C-1855-20',
                border: OutlineInputBorder(),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create')),
        ],
      ),
    );
    if (ok != true) return;
    final parsed = parseIdList(ids.text, scope.parser);
    if (name.text.trim().isEmpty || parsed.ids.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Need an order name and at least one valid ID.')));
      }
      return;
    }
    await scope.repo.saveOrder(ReleaseOrder(
      id: const Uuid().v4(),
      name: name.text.trim(),
      cylinderIds: parsed.ids,
      createdAt: DateTime.now(),
    ));
    scope.notifyChanged();
    if (context.mounted && parsed.invalid.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Skipped lines that are not IDs: '
              '${parsed.invalid.join(', ')}')));
    }
  }
}

class OrderDetailScreen extends StatefulWidget {
  final ReleaseOrder order;
  const OrderDetailScreen({super.key, required this.order});
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late ReleaseOrder _order = widget.order;
  Map<String, CylinderLocation?> _locations = {};
  bool _busy = false;
  OcrResult? _ocr;
  List<Detection> _detections = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadLocations();
  }

  Future<void> _loadLocations() async {
    final repo = AppScope.of(context).repo;
    final map = <String, CylinderLocation?>{};
    for (final id in _order.cylinderIds) {
      map[id] = await repo.findCylinder(id);
    }
    if (mounted) setState(() => _locations = map);
  }

  Future<void> _verify(ImageSource source) async {
    final path = await pickPhoto(context, source);
    if (path == null || !mounted) return;
    setState(() {
      _busy = true;
      _ocr = null;
    });
    try {
      final r = await AppScope.of(context).ocr.scan(path);
      setState(() {
        _ocr = r;
        _detections = r.detections;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('OCR failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _release() async {
    final scope = AppScope.of(context);
    await scope.repo.completeOrder(_order.id);
    scope.notifyChanged();
    final orders = await scope.repo.getOrders();
    if (!mounted) return;
    setState(() => _order = orders.firstWhere((o) => o.id == _order.id));
    await _loadLocations();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Order verified. Cylinders marked as released.')));
  }

  Future<void> _delete() async {
    final scope = AppScope.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this order?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    await scope.repo.deleteOrder(_order.id);
    scope.notifyChanged();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final ocr = _ocr;
    final result = ocr == null
        ? null
        : verifyOrder(_order.cylinderIds, _detections.map((d) => d.id).toList());
    final orderKeys = _order.cylinderIds.map(IdParser.compact).toSet();
    final verified = _order.status == OrderStatus.verified;

    return Scaffold(
      appBar: AppBar(
        title: Text('Order: ${_order.name}'),
        actions: [
          IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete)
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (verified)
            Card(
              color: Colors.green.shade100,
              child: ListTile(
                leading: const Icon(Icons.verified, color: Colors.green),
                title: const Text('Order Verified'),
                subtitle: Text('on ${formatDate(_order.verifiedAt!)}'),
              ),
            ),
          Text('Where to pick (${_order.cylinderIds.length})',
              style: Theme.of(context).textTheme.titleMedium),
          for (final id in _order.cylinderIds) _locationTile(id, result),
          const Divider(height: 32),
          Text('Verify by photo',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('Photograph the picked cylinders. Each order ID is '
              'checked against the IDs read from the photo.'),
          const SizedBox(height: 8),
          PhotoButtons(onPick: _busy ? null : _verify),
          if (_busy) const BusyCard('Reading IDs...'),
          if (result != null && ocr != null) ...[
            const SizedBox(height: 8),
            _summaryCard(result, verified),
            if (result.unexpected.isNotEmpty) ...[
              Text('Wrong cylinders in photo (not in this order):',
                  style: TextStyle(
                      color: Colors.red.shade700,
                      fontWeight: FontWeight.bold)),
              for (final u in result.unexpected)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.warning, color: Colors.red),
                  title: Text(u),
                ),
            ],
            for (final e in result.nearMatches.entries)
              ListTile(
                dense: true,
                leading: const Icon(Icons.help, color: Colors.orange),
                title: Text('${e.key} might be ${e.value}'),
                subtitle: const Text('1 character differs - check the cap '
                    'and fix the ID below if OCR misread it.'),
              ),
            DetectionEditor(
              image: ocr.image,
              detections: _detections,
              showRowCol: false,
              colorFor: (d) => orderKeys.contains(IdParser.compact(d.id))
                  ? Colors.greenAccent
                  : Colors.redAccent,
              onChanged: (d) => setState(() => _detections = d),
            ),
            RawOcrText(ocr.allLines.map((l) => l.text).toList()),
          ],
        ],
      ),
    );
  }

  Widget _summaryCard(VerificationResult r, bool alreadyVerified) {
    if (r.allMatched) {
      return Card(
        color: Colors.green.shade100,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            const ListTile(
              leading: Icon(Icons.check_circle, color: Colors.green, size: 40),
              title: Text('Order Verified',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              subtitle: Text('All IDs matched. No wrong cylinders.'),
            ),
            if (!alreadyVerified)
              FilledButton.icon(
                icon: const Icon(Icons.local_shipping),
                label: const Text('Mark cylinders as released'),
                onPressed: _release,
              ),
          ]),
        ),
      );
    }
    return Card(
      color: Colors.red.shade50,
      child: ListTile(
        leading: const Icon(Icons.error, color: Colors.red, size: 40),
        title: const Text('Not verified'),
        subtitle: Text('${r.matched.length} matched · ${r.missing.length} '
            'missing · ${r.unexpected.length} wrong'),
      ),
    );
  }

  Widget _locationTile(String id, VerificationResult? r) {
    final loc = _locations[id];
    Widget? lead;
    if (r != null) {
      final ok = r.matched.contains(id);
      lead = Text(ok ? '✅' : '❌', style: const TextStyle(fontSize: 22));
    }
    final where = loc == null
        ? 'not found in records'
        : '${loc.stack.godown} · Slot ${loc.stack.slotName} · Row ${loc.cylinder.row} · '
            'Col ${loc.cylinder.col}'
            '${loc.cylinder.status == CylinderStatus.released ? ' · RELEASED' : ''}';
    return ListTile(
      dense: true,
      leading: lead ?? const Icon(Icons.propane_tank_outlined),
      title: Text(id, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(where,
          style: TextStyle(color: loc == null ? Colors.red : null)),
    );
  }
}
