import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tcc_cylinder_locator/core/id_parser.dart';
import 'package:tcc_cylinder_locator/data/json_cylinder_repository.dart';
import 'package:tcc_cylinder_locator/main.dart';
import 'package:tcc_cylinder_locator/services/ocr_service.dart';

void main() {
  testWidgets('app starts and the 4 tabs open', (tester) async {
    final dir = Directory.systemTemp.createTempSync('tcc_widget');
    addTearDown(() => dir.deleteSync(recursive: true));
    final parser = IdParser();
    await tester.pumpWidget(TccApp(
      repo: JsonCylinderRepository(dir),
      ocr: OcrService(parser: parser),
      parser: parser,
    ));
    expect(find.text('Scan stack'), findsOneWidget);
    expect(find.text('Take photo'), findsOneWidget);

    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();
    expect(find.text('Find cylinder'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Orders'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('Release orders'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Records'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('Records'), findsWidgets);
  });
}
