import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tcc_cylinder_locator/core/geometry.dart';
import 'package:tcc_cylinder_locator/core/id_parser.dart';
import 'package:tcc_cylinder_locator/core/order_verifier.dart';
import 'package:tcc_cylinder_locator/data/json_cylinder_repository.dart';
import 'package:tcc_cylinder_locator/models/models.dart';

Cylinder cyl(String id, String stackId, int row, int col) => Cylinder(
    id: id, stackId: stackId, row: row, col: col, box: const Box(0, 0, 1, 1));

CylinderStack stack(String id, String slot, List<String> ids) => CylinderStack(
      id: id,
      slotName: slot,
      photoPath: '',
      imageWidth: 100,
      imageHeight: 100,
      createdAt: DateTime(2026, 12, 3),
      cylinders: [
        for (var i = 0; i < ids.length; i++) cyl(ids[i], id, 1, i + 1)
      ],
    );

void main() {
  group('verifyOrder', () {
    test('all matched', () {
      final r = verifyOrder(
          ['G.C-1841-54', 'G.C-1855-20'], ['G.C-1855-20', 'GC 1841 54']);
      expect(r.allMatched, isTrue);
      expect(r.matched.length, 2);
    });

    test('missing, unexpected and near match', () {
      final r = verifyOrder(['G.C-1841-54', 'G.C-1855-20'],
          ['G.C-1841-59', 'G.C-1855-20', 'G.C-1000-00']);
      expect(r.allMatched, isFalse);
      expect(r.matched, ['G.C-1855-20']);
      expect(r.missing, ['G.C-1841-54']);
      expect(r.unexpected, ['G.C-1841-59', 'G.C-1000-00']);
      expect(r.nearMatches, {'G.C-1841-54': 'G.C-1841-59'});
    });
  });

  test('parseIdList', () {
    final r = parseIdList(
        'G.C-1841-54\n gc 1855 20 ,1822-40\n\nhello\nG.C-1841-54', IdParser());
    expect(r.ids, ['G.C-1841-54', 'G.C-1855-20', 'G.C-1822-40']);
    expect(r.invalid, ['hello']);
  });

  group('JsonCylinderRepository', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('tcc'));
    tearDown(() async => dir.delete(recursive: true));

    test('save, reload from disk, find', () async {
      final repo = JsonCylinderRepository(dir);
      await repo.saveStack(stack('s1', 'A-01', ['G.C-1841-54', 'G.C-1855-20']));
      final again = JsonCylinderRepository(dir);
      final loc = await again.findCylinder('gc185520');
      expect(loc, isNotNull);
      expect(loc!.stack.slotName, 'A-01');
      expect(loc.cylinder.col, 2);
    });

    test('rescan of same slot replaces it; moved cylinder leaves old stack',
        () async {
      final repo = JsonCylinderRepository(dir);
      await repo.saveStack(stack('s1', 'A-01', ['G.C-1841-54', 'G.C-1855-20']));
      await repo.saveStack(stack('s2', 'B-02', ['G.C-1855-20']));
      expect((await repo.findCylinder('G.C-1855-20'))!.stack.slotName, 'B-02');
      expect((await repo.getStacks()).firstWhere((s) => s.id == 's1')
          .cylinders.length, 1);

      await repo.saveStack(stack('s3', 'a-01 ', ['G.C-1000-00']));
      final stacks = await repo.getStacks();
      expect(stacks.map((s) => s.id).toSet(), {'s2', 's3'});
    });

    test('photo is copied into app storage', () async {
      final src = File('${dir.path}/src.jpg')..writeAsBytesSync([1, 2, 3]);
      final repo = JsonCylinderRepository(dir);
      final saved = await repo.saveStack(stack('s1', 'A', ['G.C-1841-54']),
          sourcePhotoPath: src.path);
      expect(saved.photoPath, contains('photos'));
      expect(File(saved.photoPath).readAsBytesSync(), [1, 2, 3]);
    });

    test('complete order releases cylinders', () async {
      final repo = JsonCylinderRepository(dir);
      await repo.saveStack(stack('s1', 'A', ['G.C-1841-54', 'G.C-1855-20']));
      await repo.saveOrder(ReleaseOrder(
          id: 'o1',
          name: 'Chennai',
          cylinderIds: ['G.C-1841-54'],
          createdAt: DateTime(2026)));
      await repo.completeOrder('o1');
      expect((await repo.findCylinder('G.C-1841-54'))!.cylinder.status,
          CylinderStatus.released);
      expect((await repo.findCylinder('G.C-1855-20'))!.cylinder.status,
          CylinderStatus.stored);
      expect((await repo.getOrders()).single.status, OrderStatus.verified);
    });

    test('export -> clear -> import round trip; bad import keeps data',
        () async {
      final repo = JsonCylinderRepository(dir);
      await repo.saveStack(stack('s1', 'A', ['G.C-1841-54']));
      final json = await repo.exportJson();
      await repo.clearAll();
      expect(await repo.getStacks(), isEmpty);
      await repo.importJson(json);
      expect((await repo.getStacks()).single.cylinders.single.id,
          'G.C-1841-54');
      await expectLater(repo.importJson('not json'), throwsA(anything));
      expect((await repo.getStacks()).length, 1);
    });
  });
}
