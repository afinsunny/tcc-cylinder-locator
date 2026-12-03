import 'package:flutter_test/flutter_test.dart';
import 'package:tcc_cylinder_locator/core/detection.dart';
import 'package:tcc_cylinder_locator/core/geometry.dart';
import 'package:tcc_cylinder_locator/core/inventory.dart';
import 'package:tcc_cylinder_locator/models/models.dart';

CylinderStack scan(
  String id,
  String godown,
  String slot,
  List<String> ids,
  DateTime at,
) => CylinderStack(
  id: id,
  godown: godown,
  slotName: slot,
  photoPath: '',
  imageWidth: 100,
  imageHeight: 100,
  createdAt: at,
  cylinders: [
    for (var i = 0; i < ids.length; i++)
      Cylinder(
        id: ids[i],
        stackId: id,
        row: 1,
        col: i + 1,
        box: Box(i * 10.0, 0, i * 10.0 + 5, 5),
      ),
  ],
);

Detection det(String id, double x) =>
    Detection(id: id, box: Box(x, 0, x + 5, 5));

void main() {
  final d1 = DateTime(2026, 12, 1), d2 = DateTime(2026, 12, 2);
  final d3 = DateTime(2026, 12, 3);

  group('latest scan / current locations', () {
    final scans = [
      scan('a1', 'Godown 1', 'A-01', ['G.C-1841-54', 'G.C-1855-20'], d1),
      scan('b1', 'Godown 1', 'B-01', ['G.C-1855-20'], d2), // moved here
      scan('a2', 'godown 1 ', 'a-01', ['G.C-1841-54'], d3), // rescan of A-01
      scan('x1', 'Godown 2', 'A-01', ['G.C-2000-00'], d1), // other godown
    ];

    test('newest scan per slot (godown + slot, case-insensitive)', () {
      expect(latestScans(scans).map((s) => s.id).toSet(), {'a2', 'b1', 'x1'});
    });

    test('a cylinder is where its newest current scan says', () {
      final now = currentLocations(scans);
      expect(now['GC184154']!.stack.id, 'a2');
      expect(now['GC185520']!.stack.id, 'b1');
      expect(now['GC200000']!.stack.godown, 'Godown 2');
      expect(now.length, 3);
    });

    test('group by godown -> slot -> scans (newest first)', () {
      final g = groupByGodown(scans);
      expect(g.map((x) => x.name), ['Godown 1', 'Godown 2']);
      final g1 = g.first;
      expect(g1.slots.map((s) => s.slotName), ['A-01', 'B-01']);
      expect(g1.slots.first.scans.map((s) => s.id), ['a2', 'a1']);
      expect(g1.slots.first.latest.id, 'a2');
      expect(g1.cylindersNow, 2);
      expect(g1.scanCount, 3);
      expect(g.last.cylindersNow, 1);
    });

    test('known godowns include the default and sort naturally', () {
      expect(
        knownGodowns([
          scan('1', 'Godown 10', 'A', [], d1),
          scan('2', 'Godown 2', 'A', [], d1),
        ]),
        ['Godown 1', 'Godown 2', 'Godown 10'],
      );
      expect(knownSlots(scans, 'GODOWN 1'), ['A-01', 'B-01']);
    });
  });

  group('typeahead', () {
    final locs = currentLocations([
      scan('s', 'Godown 1', 'A-01', [
        'G.C-1841-54',
        'G.C-1855-20',
        'G.C-2018-11',
        'G.C-955-23',
      ], d1),
    ]).values.toList();
    List<String> ids(String q) =>
        suggestIds(q, locs).map((l) => l.cylinder.id).toList();

    test('any part matches, prefix matches first', () {
      expect(ids('18'), ['G.C-1841-54', 'G.C-1855-20', 'G.C-2018-11']);
    });
    test('ignores case, dots, dashes and spaces', () {
      expect(ids('55-2'), ['G.C-1855-20', 'G.C-955-23']);
      expect(ids('gc18'), ['G.C-1841-54', 'G.C-1855-20']);
      expect(ids('g.c 1841 54'), ['G.C-1841-54']);
      expect(ids('1'), hasLength(3));
      expect(ids('3'), ['G.C-955-23']);
    });
    test('empty or unmatched query gives nothing', () {
      expect(ids(''), isEmpty);
      expect(ids(' - '), isEmpty);
      expect(ids('777'), isEmpty);
    });
  });

  group('duplicates on scan', () {
    final current = currentLocations([
      scan('s', 'Godown 1', 'A-01', ['G.C-1841-54', 'G.C-1855-20'], d1),
    ]);

    test('same ID twice in this photo', () {
      final dets = [
        det('G.C-1000-00', 0),
        det('G.C-1000-00', 50),
        det('G.C-1000-01', 100),
      ];
      final d = findDuplicates(dets, current, 'Godown 1', 'B-01');
      expect(d.keys, [1]);
      expect(d[1]!.kind, DuplicateKind.inThisPhoto);
      expect(d[1]!.firstIndex, 0);
      expect(indexesToSave(3, d, {}), [0, 2]);
    });

    test('ID already saved in another slot; can be moved here', () {
      final dets = [det('G.C-1841-54', 0), det('G.C-1000-00', 50)];
      final d = findDuplicates(dets, current, 'Godown 1', 'B-01');
      expect(d[0]!.kind, DuplicateKind.savedElsewhere);
      expect(d[0]!.savedAt!.stack.slotName, 'A-01');
      expect(indexesToSave(2, d, {}), [1]);
      expect(indexesToSave(2, d, {'GC184154'}), [0, 1]);
    });

    test('same slot in another godown is a different slot', () {
      final d = findDuplicates(
        [det('G.C-1841-54', 0)],
        current,
        'Godown 2',
        'A-01',
      );
      expect(d[0]!.kind, DuplicateKind.savedElsewhere);
    });

    test('rescanning the same slot is not a duplicate', () {
      final d = findDuplicates(
        [det('G.C-1841-54', 0)],
        current,
        ' godown 1',
        'a-01',
      );
      expect(d, isEmpty);
    });
  });
}
