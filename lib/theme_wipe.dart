import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

Future<void> themeWipe(
  BuildContext context,
  VoidCallback change, {
  GlobalKey? from,
}) async {
  final boundary = context
      .findAncestorRenderObjectOfType<RenderRepaintBoundary>();
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (boundary == null || overlay == null) {
    change();
    return;
  }
  final origin = boundary.localToGlobal(Offset.zero);
  final size = boundary.size;
  // Circle starts at the button; top right corner if no button key is given.
  final button = from?.currentContext?.findRenderObject() as RenderBox?;
  final center = button == null
      ? Offset(size.width, 0)
      : button.localToGlobal(button.size.center(Offset.zero)) - origin;
  final pixelRatio = MediaQuery.of(context).devicePixelRatio;
  Future<ui.Image>? imageFuture;
  try {
    if (!boundary.debugNeedsPaint) {
      imageFuture = boundary.toImage(pixelRatio: pixelRatio);
    } else {
      // Capture the already-painted layer so the theme change applies
      // synchronously instead of deferring until after the current frame.
      // ignore: invalid_use_of_protected_member
      final layer = boundary.layer;
      if (layer is OffsetLayer) {
        imageFuture = layer.toImage(
          Offset.zero & size,
          pixelRatio: pixelRatio,
        );
      }
    }
  } catch (e) {
    debugPrint('themeWipe failed: $e');
  }
  if (imageFuture == null) {
    change();
    return;
  }

  final ui.Image image;
  try {
    image = await imageFuture;
  } catch (e) {
    debugPrint('themeWipe failed: $e');
    change();
    return;
  }
  if (!overlay.mounted) {
    image.dispose();
    change();
    return;
  }
  // Apply the new theme only now, in the same frame the overlay is inserted,
  // so the new theme is never visible without the old picture on top of it.
  change();

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: origin.dx,
      top: origin.dy,
      width: size.width,
      height: size.height,
      child: _Wipe(
        image: image,
        center: center,
        onDone: () {
          entry.remove();
          image.dispose();
        },
      ),
    ),
  );
  overlay.insert(entry);
}

class _Wipe extends StatefulWidget {
  const _Wipe({
    required this.image,
    required this.center,
    required this.onDone,
  });
  final ui.Image image;
  final Offset center;
  final VoidCallback onDone;

  @override
  State<_Wipe> createState() => _WipeState();
}

class _WipeState extends State<_Wipe> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 900),
      )..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDone();
      });
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeInOutCubic,
  );

  @override
  void initState() {
    super.initState();
    // Start after the new theme's first (heaviest) frame, to avoid a jump.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _SoftHolePainter(widget.image, widget.center, _t),
        ),
      ),
    );
  }
}

// Draws the old screen picture with a growing, soft-edged circle cut out of it.
class _SoftHolePainter extends CustomPainter {
  _SoftHolePainter(this.image, this.center, this.t) : super(repaint: t);
  final ui.Image image;
  final Offset center;
  final Animation<double> t;

  // Width of the blurred edge. Increase for a softer edge.
  static const double _softness = 80;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    // Distance to the farthest corner, so the circle covers the whole screen.
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    final outer = (math.sqrt(dx * dx + dy * dy) + _softness) * t.value;
    final inner = math.max(0.0, outer - _softness);

    canvas.saveLayer(area, Paint());
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      area,
      Paint()..filterQuality = FilterQuality.low,
    );
    if (outer > 0) {
      const solid = Color(0xFF000000);
      const clear = Color(0x00000000);
      canvas.drawRect(
        area,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = ui.Gradient.radial(
            center,
            outer,
            const [solid, solid, clear],
            [0, inner / outer, 1],
          ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SoftHolePainter old) =>
      old.image != image || old.center != center;
}
