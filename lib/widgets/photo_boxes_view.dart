import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/geometry.dart';

class LabeledBox {
  final Box box;
  final String label;
  final Color color;
  const LabeledBox(this.box, this.label, {this.color = Colors.greenAccent});
}

/// Shows a photo with boxes + labels drawn on top (in image pixels).
/// Pinch to zoom. [onTap] receives the tap position in image pixels.
class PhotoBoxesView extends StatelessWidget {
  final String imagePath;
  final int imageWidth;
  final int imageHeight;
  final List<LabeledBox> boxes;
  final void Function(double x, double y)? onTap;
  final double height;

  const PhotoBoxesView({
    super.key,
    required this.imagePath,
    required this.imageWidth,
    required this.imageHeight,
    required this.boxes,
    this.onTap,
    this.height = 360,
  });

  @override
  Widget build(BuildContext context) {
    final file = File(imagePath);
    if (imagePath.isEmpty || !file.existsSync() || imageWidth == 0) {
      return SizedBox(
        height: 120,
        child: Center(
            child: Text('Photo not available on this phone',
                style: Theme.of(context).textTheme.bodySmall)),
      );
    }
    return Container(
      height: height,
      color: Colors.black,
      child: InteractiveViewer(
        maxScale: 8,
        child: Center(
          child: FittedBox(
            child: SizedBox(
              width: imageWidth.toDouble(),
              height: imageHeight.toDouble(),
              child: GestureDetector(
                onTapUp: onTap == null
                    ? null
                    : (d) => onTap!(d.localPosition.dx, d.localPosition.dy),
                child: Stack(fit: StackFit.expand, children: [
                  Image.file(file, fit: BoxFit.fill),
                  CustomPaint(
                      painter: _BoxPainter(boxes, imageWidth.toDouble())),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoxPainter extends CustomPainter {
  final List<LabeledBox> boxes;
  final double imageWidth;
  _BoxPainter(this.boxes, this.imageWidth);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = (imageWidth / 300).clamp(2.0, 12.0);
    final fontSize = (imageWidth / 45).clamp(12.0, 80.0);
    for (final b in boxes) {
      final r = Rect.fromLTRB(b.box.left, b.box.top, b.box.right, b.box.bottom)
          .inflate(stroke * 2);
      canvas.drawRect(
          r,
          Paint()
            ..color = b.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke);
      if (b.label.isEmpty) continue;
      final tp = TextPainter(
        text: TextSpan(
            text: b.label,
            style: TextStyle(
                color: Colors.black,
                fontSize: fontSize,
                fontWeight: FontWeight.bold)),
        textDirection: TextDirection.ltr,
      )..layout();
      var top = r.top - tp.height - stroke;
      if (top < 0) top = r.bottom + stroke;
      final bg = Rect.fromLTWH(r.left, top, tp.width + 8, tp.height);
      canvas.drawRect(bg, Paint()..color = b.color);
      tp.paint(canvas, Offset(r.left + 4, top));
    }
  }

  @override
  bool shouldRepaint(_BoxPainter old) => old.boxes != boxes;
}
