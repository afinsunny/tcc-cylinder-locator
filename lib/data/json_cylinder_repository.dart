import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/id_parser.dart';
import '../models/models.dart';
import 'cylinder_repository.dart';

/// Stores everything in `<baseDir>/tcc_data.json`; photos in `<baseDir>/photos`.
class JsonCylinderRepository implements CylinderRepository {
  static const int schemaVersion = 1;
  final Directory baseDir;

  List<CylinderStack> _stacks = [];
  List<ReleaseOrder> _orders = [];
  bool _loaded = false;

  JsonCylinderRepository(this.baseDir);

  File get _file => File(p.join(baseDir.path, 'tcc_data.json'));
  Directory get _photoDir => Directory(p.join(baseDir.path, 'photos'));

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    if (await _file.exists()) {
      _fromJsonString(await _file.readAsString());
    }
    _loaded = true;
  }

  void _fromJsonString(String s) {
    final j = jsonDecode(s) as Map<String, dynamic>;
    _stacks = (j['stacks'] as List? ?? [])
        .map((e) => CylinderStack.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    _orders = (j['orders'] as List? ?? [])
        .map((e) => ReleaseOrder.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  String _toJsonString() => const JsonEncoder.withIndent('  ').convert({
        'schemaVersion': schemaVersion,
        'savedAt': DateTime.now().toIso8601String(),
        'stacks': _stacks.map((s) => s.toJson()).toList(),
        'orders': _orders.map((o) => o.toJson()).toList(),
      });

  Future<void> _persist() async {
    await baseDir.create(recursive: true);
    // Write to a temp file then rename, so a crash never leaves half a file.
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(_toJsonString(), flush: true);
    await tmp.rename(_file.path);
  }

  @override
  Future<List<CylinderStack>> getStacks() async {
    await _ensureLoaded();
    return List.unmodifiable(_stacks);
  }

  @override
  Future<CylinderStack> saveStack(CylinderStack stack,
      {String? sourcePhotoPath}) async {
    await _ensureLoaded();
    var toSave = stack;
    if (sourcePhotoPath != null && sourcePhotoPath.isNotEmpty) {
      await _photoDir.create(recursive: true);
      final ext = p.extension(sourcePhotoPath).isEmpty
          ? '.jpg'
          : p.extension(sourcePhotoPath);
      final dest = p.join(_photoDir.path, '${stack.id}$ext');
      if (p.normalize(sourcePhotoPath) != p.normalize(dest)) {
        await File(sourcePhotoPath).copy(dest);
      }
      toSave = stack.copyWith(photoPath: dest);
    }

    // Same slot scanned again -> replace the old stack for that slot.
    final slotKey = toSave.slotName.trim().toLowerCase();
    final replaced = _stacks
        .where((s) =>
            s.id == toSave.id || s.slotName.trim().toLowerCase() == slotKey)
        .toList();
    for (final old in replaced) {
      if (old.photoPath != toSave.photoPath) await _deleteFile(old.photoPath);
    }
    _stacks.removeWhere((s) => replaced.contains(s));

    // A cylinder can only be in one place: remove its IDs from other stacks.
    final ids = toSave.cylinders.map((c) => IdParser.compact(c.id)).toSet();
    _stacks = [
      for (final s in _stacks)
        s.copyWith(
            cylinders: s.cylinders
                .where((c) => !ids.contains(IdParser.compact(c.id)))
                .toList())
    ];

    _stacks.add(toSave);
    await _persist();
    return toSave;
  }

  Future<void> _deleteFile(String path) async {
    if (path.isEmpty) return;
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<void> deleteStack(String stackId) async {
    await _ensureLoaded();
    for (final s in _stacks.where((s) => s.id == stackId)) {
      await _deleteFile(s.photoPath);
    }
    _stacks.removeWhere((s) => s.id == stackId);
    await _persist();
  }

  @override
  Future<CylinderLocation?> findCylinder(String id) async {
    await _ensureLoaded();
    final key = IdParser.compact(id);
    for (final s in _stacks) {
      for (final c in s.cylinders) {
        if (IdParser.compact(c.id) == key) return CylinderLocation(c, s);
      }
    }
    return null;
  }

  @override
  Future<List<ReleaseOrder>> getOrders() async {
    await _ensureLoaded();
    return List.unmodifiable(_orders);
  }

  @override
  Future<ReleaseOrder> saveOrder(ReleaseOrder order) async {
    await _ensureLoaded();
    _orders.removeWhere((o) => o.id == order.id);
    _orders.add(order);
    await _persist();
    return order;
  }

  @override
  Future<void> deleteOrder(String orderId) async {
    await _ensureLoaded();
    _orders.removeWhere((o) => o.id == orderId);
    await _persist();
  }

  @override
  Future<void> completeOrder(String orderId) async {
    await _ensureLoaded();
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return;
    final now = DateTime.now();
    final order = _orders[idx];
    _orders[idx] =
        order.copyWith(status: OrderStatus.verified, verifiedAt: now);
    final keys = order.cylinderIds.map(IdParser.compact).toSet();
    _stacks = [
      for (final s in _stacks)
        s.copyWith(cylinders: [
          for (final c in s.cylinders)
            keys.contains(IdParser.compact(c.id))
                ? c.copyWith(
                    status: CylinderStatus.released, releasedAt: now)
                : c
        ])
    ];
    await _persist();
  }

  @override
  Future<String> exportJson() async {
    await _ensureLoaded();
    return _toJsonString();
  }

  @override
  Future<void> importJson(String json) async {
    // Validate first; only replace data if the whole file parses.
    final backupStacks = _stacks, backupOrders = _orders;
    try {
      _fromJsonString(json);
      _loaded = true;
      await _persist();
    } catch (_) {
      _stacks = backupStacks;
      _orders = backupOrders;
      rethrow;
    }
  }

  @override
  Future<void> clearAll() async {
    await _ensureLoaded();
    _stacks = [];
    _orders = [];
    if (await _photoDir.exists()) await _photoDir.delete(recursive: true);
    await _persist();
  }
}
