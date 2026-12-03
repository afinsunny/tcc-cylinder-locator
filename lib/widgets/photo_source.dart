import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the user take a photo or pick one from the gallery.
/// Returns the file path, or null if cancelled.
Future<String?> pickPhoto(BuildContext context, ImageSource source) async {
  try {
    final x = await ImagePicker().pickImage(source: source);
    return x?.path;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not get photo: $e')));
    }
    return null;
  }
}

class PhotoButtons extends StatelessWidget {
  final void Function(ImageSource source)? onPick;
  const PhotoButtons({super.key, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: FilledButton.icon(
          icon: const Icon(Icons.photo_camera),
          label: const Text('Take photo'),
          onPressed: onPick == null ? null : () => onPick!(ImageSource.camera),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: OutlinedButton.icon(
          icon: const Icon(Icons.photo_library),
          label: const Text('Gallery'),
          onPressed: onPick == null ? null : () => onPick!(ImageSource.gallery),
        ),
      ),
    ]);
  }
}

/// "Reading IDs..." placeholder.
class BusyCard extends StatelessWidget {
  final String text;
  const BusyCard(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(text)),
          ]),
        ),
      );
}

/// Expandable list of every text line OCR read (for troubleshooting).
class RawOcrText extends StatelessWidget {
  final List<String> lines;
  const RawOcrText(this.lines, {super.key});
  @override
  Widget build(BuildContext context) => ExpansionTile(
        title: Text('All text read by OCR (${lines.length} lines)'),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SelectableText(lines.isEmpty ? '(none)' : lines.join('\n'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          ),
        ],
      );
}
