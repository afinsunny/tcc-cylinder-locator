import 'package:material_ui/material_ui.dart';

import 'core/id_parser.dart';
import 'data/cylinder_repository.dart';
import 'services/ocr_service.dart';

/// Gives every screen access to the repository and OCR service.
class AppScope extends InheritedWidget {
  final CylinderRepository repo;
  final OcrService ocr;
  final IdParser parser;

  /// Bumped after any data change so screens can reload.
  final ValueNotifier<int> dataVersion;

  const AppScope({
    super.key,
    required this.repo,
    required this.ocr,
    required this.parser,
    required this.dataVersion,
    required super.child,
  });

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  void notifyChanged() => dataVersion.value++;

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      repo != oldWidget.repo || ocr != oldWidget.ocr;
}
