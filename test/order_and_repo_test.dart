import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tcc_cylinder_locator/core/geometry.dart';
import 'package:tcc_cylinder_locator/core/id_parser.dart';
import 'package:tcc_cylinder_locator/core/order_verifier.dart';
import 'package:tcc_cylinder_locator/data/json_cylinder_repository.dart';
import 'package:tcc_cylinder_locator/models/models.dart';

Cylinder cyl(String id, String stackId, int row, int col) => Cylinder(
  id: id,
  stackId: stackId,
  row: row,
  col: col,
  box: const Box(0, 0, 1, 1),
);

CylinderStack stack(
  String id,
  String slot,
  List<String> ids, {
  String godown = 'Godown 1',
  DateTime? at,
}) => CylinderStack(
  id: id,
  godown: godown,
  slotName: slot,
  photoPath: '',
  imageWidth: 100,
  imageHeight: 100,
  createdAt: at ?? DateTime(2026, 12, 3),
  cylinders: [for (var i = 0; i < ids.length; i++) cyl(ids[i], id, 1, i + 1)],
);

void main() {
  group('verifyOrder', () {
    test('all matched', () {
      final r = verifyOrder(
        ['G.C-1841-54', 'G.C-1855-20'],
        ['G.C-1855-20', 'GC 1841 54'],
      );
      expect(r.allMatched, isTrue);
      expect(r.matched.length, 2);
    });

    test('missing, unexpected and near match', () {
      final r = verifyOrder(
        ['G.C-1841-54', 'G.C-1855-20'],
        ['G.C-1841-59', 'G.C-1855-20', 'G.C-1000-00'],
      );
      expect(r.allMatched, isFalse);
      expect(r.matched, ['G.C-1855-20']);
      expect(r.missing, ['G.C-1841-54']);
      expect(r.unexpected, ['G.C-1841-59', 'G.C-1000-00']);
      expect(r.nearMatches, {'G.C-1841-54': 'G.C-1841-59'});
    });
  });

  test('parseIdList', () {
    final r = parseIdList(
      'G.C-1841-54\n gc 1855 20 ,1822-40\n\nhello\nG.C-1841-54',
      IdParser(),
    );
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

    test(
      'every scan is kept; latest scan of a slot defines locations',
      () async {
        final repo = JsonCylinderRepository(dir);
        await repo.saveStack(
          stack('s1', 'A-01', [
            'G.C-1841-54',
            'G.C-1855-20',
          ], at: DateTime(2026, 12, 1)),
        );
        // Cylinder moved to B-02 (newer scan).
        await repo.saveStack(
          stack('s2', 'B-02', ['G.C-1855-20'], at: DateTime(2026, 12, 2)),
        );
        expect(
          (await repo.findCylinder('G.C-1855-20'))!.stack.slotName,
          'B-02',
        );
        // The old scan is untouched (history).
        expect(
          (await repo.getStacks())
              .firstWhere((s) => s.id == 's1')
              .cylinders
              .length,
          2,
        );

        // Rescan of A-01 (same slot, other spelling): both scans kept,
        // the newest one is current, so G.C-1841-54 is gone from A-01.
        await repo.saveStack(
          stack('s3', 'a-01 ', ['G.C-1000-00'], at: DateTime(2026, 12, 3)),
        );
        final again = JsonCylinderRepository(dir);
        expect((await again.getStacks()).map((s) => s.id).toSet(), {
          's1',
          's2',
          's3',
        });
        expect(await again.findCylinder('G.C-1841-54'), isNull);
        expect((await again.findCylinder('G.C-1000-00'))!.stack.id, 's3');
      },
    );

    test('old JSON without godown is migrated to Godown 1', () async {
      File('${dir.path}/tcc_data.json').writeAsStringSync('''
{"schemaVersion":1,"stacks":[{"id":"s1","slotName":"A-01","photoPath":"",
"imageWidth":10,"imageHeight":10,"createdAt":"2026-12-01T10:00:00.000",
"cylinders":[{"id":"G.C-1841-54","stackId":"s1","row":1,"col":1,
"box":{"l":0,"t":0,"r":1,"b":1},"status":"stored"}]}],"orders":[]}''');
      final repo = JsonCylinderRepository(dir);
      final loc = await repo.findCylinder('G.C-1841-54');
      expect(loc!.stack.godown, 'Godown 1');
      expect(await repo.exportJson(), contains('"godown": "Godown 1"'));
    });

    test('photo is copied into app storage', () async {
      final src = File('${dir.path}/src.jpg')..writeAsBytesSync([1, 2, 3]);
      final repo = JsonCylinderRepository(dir);
      final saved = await repo.saveStack(
        stack('s1', 'A', ['G.C-1841-54']),
        sourcePhotoPath: src.path,
      );
      expect(saved.photoPath, contains('photos'));
      expect(File(saved.photoPath).readAsBytesSync(), [1, 2, 3]);
    });

    test('complete order releases cylinders', () async {
      final repo = JsonCylinderRepository(dir);
      await repo.saveStack(stack('s1', 'A', ['G.C-1841-54', 'G.C-1855-20']));
      await repo.saveOrder(
        ReleaseOrder(
          id: 'o1',
          name: 'Chennai',
          cylinderIds: ['G.C-1841-54'],
          createdAt: DateTime(2026),
        ),
      );
      await repo.completeOrder('o1');
      expect(
        (await repo.findCylinder('G.C-1841-54'))!.cylinder.status,
        CylinderStatus.released,
      );
      expect(
        (await repo.findCylinder('G.C-1855-20'))!.cylinder.status,
        CylinderStatus.stored,
      );
      expect((await repo.getOrders()).single.status, OrderStatus.verified);
    });

    test(
      'export -> clear -> import round trip; bad import keeps data',
      () async {
        final repo = JsonCylinderRepository(dir);
        await repo.saveStack(stack('s1', 'A', ['G.C-1841-54']));
        final json = await repo.exportJson();
        await repo.clearAll();
        expect(await repo.getStacks(), isEmpty);
        await repo.importJson(json);
        expect(
          (await repo.getStacks()).single.cylinders.single.id,
          'G.C-1841-54',
        );
        await expectLater(repo.importJson('not json'), throwsA(anything));
        expect((await repo.getStacks()).length, 1);
      },
    );
  });
}
