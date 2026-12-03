import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tcc_cylinder_locator/core/geometry.dart';
import 'package:tcc_cylinder_locator/core/id_parser.dart';
import 'package:tcc_cylinder_locator/data/json_cylinder_repository.dart';
import 'package:tcc_cylinder_locator/main.dart';
import 'package:tcc_cylinder_locator/models/models.dart';
import 'package:tcc_cylinder_locator/services/ocr_service.dart';

void main() {
  testWidgets('Find: typing part of an ID suggests saved cylinders', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('tcc_find');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = JsonCylinderRepository(dir);
    await tester.runAsync(
      () => repo.saveStack(
        CylinderStack(
          id: 's1',
          godown: 'Godown 3',
          slotName: 'C-07',
          photoPath: '',
          imageWidth: 100,
          imageHeight: 100,
          createdAt: DateTime(2026, 12, 3),
          cylinders: [
            for (final (i, id) in ['G.C-1841-54', 'G.C-1855-20'].indexed)
              Cylinder(
                id: id,
                stackId: 's1',
                row: 2,
                col: i + 1,
                box: const Box(0, 0, 1, 1),
              ),
          ],
        ),
      ),
    );
    final parser = IdParser();
    await tester.pumpWidget(
      TccApp(
        repo: repo,
        ocr: OcrService(parser: parser),
        parser: parser,
      ),
    );
    await tester.tap(find.text('Find'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '55-2');
    await tester.pumpAndSettle();
    expect(find.textContaining('1 matching'), findsOneWidget);
    expect(
      find.textContaining('Godown 3 · Slot C-07 · Row 2, Col 2'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '18');
    await tester.pumpAndSettle();
    expect(find.textContaining('2 matching'), findsOneWidget);

    await tester.tap(find.textContaining('Row 2, Col 1'));
    await tester.pumpAndSettle();
    expect(find.text('Godown'), findsOneWidget);
    expect(find.text('Godown 3'), findsOneWidget);
    expect(find.text('C-07'), findsOneWidget);
  });
}
