import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;

class ChatReactionMedia {
  static const stickers = ['❤️', '👍', '😂', '🎉', '🙏', '😍'];
  static const gifs = ['🥳', '💃', '🚀', '🍿'];

  static Future<Uint8List> createStickerPng(String emoji) {
    return _renderEmoji(emoji, 1, transparent: true);
  }

  static Future<Uint8List> createAnimatedGif(String emoji) async {
    final encoder = img.GifEncoder(repeat: 0);
    for (final scale in [0.82, 0.94, 1.08, 1.16, 1.08, 0.94]) {
      final png = await _renderEmoji(emoji, scale, transparent: false);
      final frame = img.decodePng(png);
      if (frame == null) {
        throw StateError('Could not render a GIF frame');
      }
      encoder.addFrame(frame, duration: 12);
    }

    final bytes = encoder.finish();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Could not encode reaction GIF');
    }
    return bytes;
  }

  static Future<Uint8List> _renderEmoji(
    String emoji,
    double scale, {
    required bool transparent,
  }) async {
    const canvasSize = 128;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bounds = Rect.fromLTWH(
      0,
      0,
      canvasSize.toDouble(),
      canvasSize.toDouble(),
    );

    if (!transparent) {
      canvas.drawRect(bounds, Paint()..color = const Color(0xFFF0F3F1));
    }

    final center = const Offset(canvasSize / 2, canvasSize / 2);
    canvas.drawCircle(center, 58, Paint()..color = const Color(0xFFE0F2F1));
    canvas.drawCircle(
      center,
      58,
      Paint()
        ..color = const Color(0xFF1B9A85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    final painter = TextPainter(
      text: TextSpan(
        text: emoji,
        style: TextStyle(fontSize: 64 * scale),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(
        (canvasSize - painter.width) / 2,
        (canvasSize - painter.height) / 2,
      ),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(canvasSize, canvasSize);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('Could not encode reaction image');
      }
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
      picture.dispose();
    }
  }
}
