import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:crop_your_image/crop_your_image.dart';
import 'package:image/image.dart' as img;

class ChatPhotoEditor extends StatefulWidget {
  final Uint8List imageBytes;
  final String Function(String) translate;

  const ChatPhotoEditor({
    super.key,
    required this.imageBytes,
    required this.translate,
  });

  @override
  State<ChatPhotoEditor> createState() => _ChatPhotoEditorState();
}

class _ChatPhotoEditorState extends State<ChatPhotoEditor> {
  static const int _maxBytes = 10 * 1024 * 1024;
  static const int _historyLimit = 8;

  final CropController _cropController = CropController();

  final List<Uint8List> _undoHistory = [];
  final List<Uint8List> _redoHistory = [];

  late Uint8List _currentBytes;

  bool _addingText = false;
  String _photoText = '';
  Color _textColor = Colors.white;
  double _textSize = 28;
  Offset _textPosition = const Offset(0.5, 0.5);
  Size? _textImageSize;

  bool _drawing = false;
  Color _drawColor = Colors.red;
  double _strokeWidth = 5;
  final List<_PhotoStroke> _strokes = [];
  _PhotoStroke? _activeStroke;

  static const List<Color> _drawColors = [
    Colors.white,
    Colors.black,
    Colors.red,
    Colors.orange,
    Colors.yellow,
    Colors.green,
    Colors.blue,
    Colors.purple,
  ];

  bool _cropping = false;
  bool _processing = false;

  String _tr(String text) => widget.translate(text);

  @override
  void initState() {
    super.initState();
    _currentBytes = Uint8List.fromList(widget.imageBytes);
  }

  void _showError() {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr('Could not edit photo'))));
  }

  void _remember(List<Uint8List> history, Uint8List bytes) {
    history.add(bytes);

    if (history.length > _historyLimit) {
      history.removeAt(0);
    }
  }

  void _commit(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > _maxBytes) {
      throw StateError('Invalid image size');
    }

    setState(() {
      _remember(_undoHistory, _currentBytes);
      _redoHistory.clear();
      _currentBytes = bytes;
      _cropping = false;
      _processing = false;
    });
  }

  void _undo() {
    if (_processing ||
        _cropping ||
        _drawing ||
        _addingText ||
        _undoHistory.isEmpty) {
      return;
    }

    setState(() {
      _remember(_redoHistory, _currentBytes);
      _currentBytes = _undoHistory.removeLast();
    });
  }

  void _redo() {
    if (_processing ||
        _cropping ||
        _drawing ||
        _addingText ||
        _redoHistory.isEmpty) {
      return;
    }

    setState(() {
      _remember(_undoHistory, _currentBytes);
      _currentBytes = _redoHistory.removeLast();
    });
  }

  void _reset() {
    if (_processing ||
        _cropping ||
        _drawing ||
        _addingText ||
        _undoHistory.isEmpty) {
      return;
    }

    setState(() {
      _remember(_undoHistory, _currentBytes);
      _redoHistory.clear();
      _currentBytes = Uint8List.fromList(widget.imageBytes);
    });
  }

  Future<void> _transform(img.Image Function(img.Image) operation) async {
    if (_processing || _cropping) return;

    setState(() => _processing = true);

    try {
      await Future<void>.delayed(Duration.zero);

      if (!mounted) return;

      final decoded = img.decodeImage(_currentBytes);

      if (decoded == null) {
        throw StateError('Invalid image');
      }

      final transformed = operation(img.bakeOrientation(decoded));

      final bytes = Uint8List.fromList(img.encodePng(transformed));

      if (!mounted) return;

      _commit(bytes);
    } catch (_) {
      _showError();
    } finally {
      if (mounted && _processing) {
        setState(() => _processing = false);
      }
    }
  }

  void _rotate() {
    _transform((image) => img.copyRotate(image, angle: 90));
  }

  void _flip() {
    _transform((image) => img.flipHorizontal(image));
  }

  void _applyCrop() {
    if (_processing || !_cropping) return;

    setState(() => _processing = true);

    try {
      _cropController.crop();
    } catch (_) {
      setState(() => _processing = false);
      _showError();
    }
  }

  void _onCropped(CropResult result) {
    if (!mounted || !_cropping) return;

    try {
      if (result is! CropSuccess) {
        throw StateError('Crop failed');
      }

      _commit(result.croppedImage);
    } catch (_) {
      setState(() => _processing = false);
      _showError();
    }
  }

  void _startDrawing() {
    if (_processing || _cropping) return;

    setState(() {
      _strokes.clear();
      _activeStroke = null;
      _drawing = true;
    });
  }

  void _cancelDrawing() {
    if (_processing) return;

    setState(() {
      _strokes.clear();
      _activeStroke = null;
      _drawing = false;
    });
  }

  Offset _normalizePoint(Offset point, Size size) {
    return Offset(
      (point.dx / size.width).clamp(0.0, 1.0).toDouble(),
      (point.dy / size.height).clamp(0.0, 1.0).toDouble(),
    );
  }

  void _beginStroke(Offset point, Size size) {
    if (_processing) return;

    setState(() {
      final stroke = _PhotoStroke(
        color: _drawColor,
        width: _strokeWidth / size.shortestSide,
        points: [_normalizePoint(point, size)],
      );

      _strokes.add(stroke);
      _activeStroke = stroke;
    });
  }

  void _updateStroke(Offset point, Size size) {
    if (_processing || _activeStroke == null) return;

    setState(() {
      _activeStroke!.points.add(_normalizePoint(point, size));
    });
  }

  void _endStroke() {
    _activeStroke = null;
  }

  Future<void> _applyDrawing() async {
    if (_processing || !_drawing) return;

    if (_strokes.isEmpty) {
      _cancelDrawing();
      return;
    }

    setState(() => _processing = true);

    ui.Codec? codec;
    ui.Image? source;
    ui.Image? output;
    ui.Picture? picture;

    try {
      codec = await ui.instantiateImageCodec(_currentBytes);
      final frame = await codec.getNextFrame();
      source = frame.image;

      final size = Size(source.width.toDouble(), source.height.toDouble());

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      canvas.drawImage(source, Offset.zero, Paint());
      _PhotoDrawingPainter(_strokes).paint(canvas, size);

      picture = recorder.endRecording();
      output = await picture.toImage(source.width, source.height);

      final data = await output.toByteData(format: ui.ImageByteFormat.png);

      if (data == null) {
        throw StateError('Could not export drawing');
      }

      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );

      if (!mounted) return;

      _commit(bytes);

      setState(() {
        _drawing = false;
        _strokes.clear();
        _activeStroke = null;
      });
    } catch (_) {
      _showError();
    } finally {
      output?.dispose();
      picture?.dispose();
      source?.dispose();
      codec?.dispose();

      if (mounted && _processing) {
        setState(() => _processing = false);
      }
    }
  }

  Widget _drawingCanvas() {
    final decoded = img.decodeImage(_currentBytes);

    if (decoded == null) {
      return const Center(
        child: Icon(Icons.broken_image_outlined, color: Colors.white, size: 48),
      );
    }

    final oriented = img.bakeOrientation(decoded);

    return LayoutBuilder(
      builder: (context, constraints) {
        final fitted = applyBoxFit(
          BoxFit.contain,
          Size(oriented.width.toDouble(), oriented.height.toDouble()),
          Size(constraints.maxWidth, constraints.maxHeight),
        );

        final size = fitted.destination;

        return Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: _processing
                  ? null
                  : (details) => _beginStroke(details.localPosition, size),
              onPanUpdate: _processing
                  ? null
                  : (details) => _updateStroke(details.localPosition, size),
              onPanEnd: (_) => _endStroke(),
              onPanCancel: _endStroke,
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(_currentBytes, fit: BoxFit.fill),
                    CustomPaint(painter: _PhotoDrawingPainter(_strokes)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _drawingToolbar() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final color in _drawColors)
                Padding(
                  padding: const EdgeInsets.all(5),
                  child: GestureDetector(
                    onTap: _processing
                        ? null
                        : () => setState(() => _drawColor = color),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _drawColor == color
                              ? const Color(0xFF25D366)
                              : Colors.white54,
                          width: _drawColor == color ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Row(
          children: [
            Text(
              _tr('Stroke width'),
              style: const TextStyle(color: Colors.white70),
            ),
            Expanded(
              child: Slider(
                value: _strokeWidth,
                min: 2,
                max: 20,
                activeColor: const Color(0xFF25D366),
                onChanged: _processing
                    ? null
                    : (value) => setState(() => _strokeWidth = value),
              ),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _tool(Icons.close, 'Cancel', _processing ? null : _cancelDrawing),
            _tool(
              Icons.undo,
              'Undo',
              _processing || _strokes.isEmpty
                  ? null
                  : () => setState(() {
                      _activeStroke = null;
                      _strokes.removeLast();
                    }),
            ),
            _tool(Icons.check, 'Apply', _processing ? null : _applyDrawing),
          ],
        ),
      ],
    );
  }

  Future<String?> _requestPhotoText(String initialText) async {
    String value = initialText;

    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF101619),
          title: Text(
            _tr('Add text'),
            style: const TextStyle(color: Colors.white),
          ),
          content: TextFormField(
            initialValue: initialText,
            autofocus: true,
            maxLines: 4,
            minLines: 1,
            maxLength: 200,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: _tr('Enter text'),
              hintStyle: const TextStyle(color: Colors.white54),
              counterStyle: const TextStyle(color: Colors.white54),
            ),
            onChanged: (text) => value = text,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(_tr('Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(value.trim()),
              child: Text(
                _tr('Done'),
                style: const TextStyle(color: Color(0xFF25D366)),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _startAddingText() async {
    if (_processing || _cropping || _drawing || _addingText) {
      return;
    }

    final text = await _requestPhotoText('');

    if (!mounted || text == null || text.isEmpty) return;

    ui.Codec? codec;
    ui.Image? source;

    setState(() => _processing = true);

    try {
      codec = await ui.instantiateImageCodec(_currentBytes);
      final frame = await codec.getNextFrame();
      source = frame.image;

      if (!mounted) return;

      final size = Size(source.width.toDouble(), source.height.toDouble());

      setState(() {
        _photoText = text;
        _textColor = Colors.white;
        _textSize = 28;
        _textPosition = const Offset(0.5, 0.5);
        _textImageSize = size;
        _addingText = true;
      });
    } catch (_) {
      _showError();
    } finally {
      source?.dispose();
      codec?.dispose();

      if (mounted) {
        setState(() => _processing = false);
      }
    }
  }

  Future<void> _editPhotoText() async {
    if (_processing || !_addingText) return;

    final text = await _requestPhotoText(_photoText);

    if (!mounted || text == null || text.isEmpty) return;

    setState(() => _photoText = text);
  }

  void _cancelPhotoText() {
    if (_processing) return;

    setState(() {
      _addingText = false;
      _photoText = '';
      _textImageSize = null;
    });
  }

  _PhotoTextPainter _createTextPainter() {
    return _PhotoTextPainter(
      text: _photoText,
      color: _textColor,
      relativeSize: _textSize / 400,
      position: _textPosition,
    );
  }

  Future<void> _applyPhotoText() async {
    if (_processing || !_addingText || _photoText.isEmpty) {
      return;
    }

    setState(() => _processing = true);

    ui.Codec? codec;
    ui.Image? source;
    ui.Image? output;
    ui.Picture? picture;

    try {
      codec = await ui.instantiateImageCodec(_currentBytes);
      final frame = await codec.getNextFrame();
      source = frame.image;

      final size = Size(source.width.toDouble(), source.height.toDouble());

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      canvas.drawImage(source, Offset.zero, Paint());

      _createTextPainter().paint(canvas, size);

      picture = recorder.endRecording();

      output = await picture.toImage(source.width, source.height);

      final data = await output.toByteData(format: ui.ImageByteFormat.png);

      if (data == null) {
        throw StateError('Could not export text');
      }

      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );

      if (!mounted) return;

      _commit(bytes);

      setState(() {
        _addingText = false;
        _photoText = '';
        _textImageSize = null;
      });
    } catch (_) {
      _showError();
    } finally {
      output?.dispose();
      picture?.dispose();
      source?.dispose();
      codec?.dispose();

      if (mounted && _processing) {
        setState(() => _processing = false);
      }
    }
  }

  Widget _photoTextCanvas() {
    final imageSize = _textImageSize;

    if (imageSize == null) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = applyBoxFit(
          BoxFit.contain,
          imageSize,
          Size(constraints.maxWidth, constraints.maxHeight),
        ).destination;

        if (size.isEmpty) {
          return const SizedBox.shrink();
        }

        return Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: _processing ? null : _editPhotoText,
              onPanUpdate: _processing
                  ? null
                  : (details) {
                      setState(() {
                        _textPosition = Offset(
                          (_textPosition.dx + details.delta.dx / size.width)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                          (_textPosition.dy + details.delta.dy / size.height)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                        );
                      });
                    },
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(_currentBytes, fit: BoxFit.fill),
                    CustomPaint(painter: _createTextPainter()),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _photoTextToolbar() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _tr('Drag to move text'),
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final color in _drawColors)
                Padding(
                  padding: const EdgeInsets.all(5),
                  child: GestureDetector(
                    onTap: _processing
                        ? null
                        : () => setState(() => _textColor = color),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _textColor == color
                              ? const Color(0xFF25D366)
                              : Colors.white54,
                          width: _textColor == color ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Row(
          children: [
            Text(
              _tr('Text size'),
              style: const TextStyle(color: Colors.white70),
            ),
            Expanded(
              child: Slider(
                value: _textSize,
                min: 12,
                max: 72,
                activeColor: const Color(0xFF25D366),
                onChanged: _processing
                    ? null
                    : (value) => setState(() => _textSize = value),
              ),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _tool(Icons.close, 'Cancel', _processing ? null : _cancelPhotoText),
            _tool(Icons.edit, 'Edit text', _processing ? null : _editPhotoText),
            _tool(Icons.check, 'Apply', _processing ? null : _applyPhotoText),
          ],
        ),
      ],
    );
  }

  Widget _tool(IconData icon, String label, VoidCallback? onPressed) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: _tr(label),
            icon: Icon(icon),
            color: Colors.white,
            disabledColor: Colors.white30,
            onPressed: onPressed,
          ),
          Text(
            _tr(label),
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !_processing && !_cropping && !_drawing && !_addingText;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF101619),
        foregroundColor: Colors.white,
        title: Text(_tr('Edit photo')),
        actions: [
          IconButton(
            tooltip: _tr('Undo'),
            icon: const Icon(Icons.undo),
            onPressed: enabled && _undoHistory.isNotEmpty ? _undo : null,
          ),
          IconButton(
            tooltip: _tr('Redo'),
            icon: const Icon(Icons.redo),
            onPressed: enabled && _redoHistory.isNotEmpty ? _redo : null,
          ),
          IconButton(
            tooltip: _tr('Done'),
            icon: const Icon(Icons.check, color: Color(0xFF25D366)),
            onPressed: _processing
                ? null
                : () {
                    if (_addingText) {
                      _applyPhotoText();
                    } else if (_drawing) {
                      _applyDrawing();
                    } else if (_cropping) {
                      _applyCrop();
                    } else {
                      Navigator.of(context).pop(_currentBytes);
                    }
                  },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_processing) const LinearProgressIndicator(),
            Expanded(
              child: _addingText
                  ? _photoTextCanvas()
                  : _drawing
                  ? _drawingCanvas()
                  : _cropping
                  ? Crop(
                      image: _currentBytes,
                      controller: _cropController,
                      onCropped: _onCropped,
                    )
                  : Center(
                      child: InteractiveViewer(
                        minScale: 1,
                        maxScale: 5,
                        child: Image.memory(
                          _currentBytes,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white,
                            size: 48,
                          ),
                        ),
                      ),
                    ),
            ),
            Container(
              width: double.infinity,
              color: const Color(0xFF101619),
              padding: const EdgeInsets.all(12),
              child: _addingText
                  ? _photoTextToolbar()
                  : _drawing
                  ? _drawingToolbar()
                  : _cropping
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _tool(
                          Icons.close,
                          'Cancel',
                          _processing
                              ? null
                              : () => setState(() => _cropping = false),
                        ),
                        _tool(
                          Icons.check,
                          'Apply crop',
                          _processing ? null : _applyCrop,
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _tool(
                            Icons.crop,
                            'Crop',
                            enabled
                                ? () => setState(() => _cropping = true)
                                : null,
                          ),
                          _tool(
                            Icons.rotate_right,
                            'Rotate',
                            enabled ? _rotate : null,
                          ),
                          _tool(Icons.flip, 'Flip', enabled ? _flip : null),
                          _tool(
                            Icons.edit,
                            'Draw',
                            enabled ? _startDrawing : null,
                          ),
                          _tool(
                            Icons.text_fields,
                            'Add text',
                            enabled ? _startAddingText : null,
                          ),
                          _tool(
                            Icons.refresh,
                            'Reset',
                            enabled ? _reset : null,
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoStroke {
  final Color color;
  final double width;
  final List<Offset> points;

  _PhotoStroke({
    required this.color,
    required this.width,
    required this.points,
  });
}

class _PhotoDrawingPainter extends CustomPainter {
  final List<_PhotoStroke> strokes;

  _PhotoDrawingPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;

      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.width * size.shortestSide
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..isAntiAlias = true;

      Offset position(Offset point) {
        return Offset(point.dx * size.width, point.dy * size.height);
      }

      if (stroke.points.length == 1) {
        canvas.drawCircle(
          position(stroke.points.first),
          paint.strokeWidth / 2,
          Paint()..color = stroke.color,
        );
        continue;
      }

      final first = position(stroke.points.first);
      final path = Path()..moveTo(first.dx, first.dy);

      for (final point in stroke.points.skip(1)) {
        final next = position(point);
        path.lineTo(next.dx, next.dy);
      }

      canvas.drawPath(path, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PhotoDrawingPainter oldDelegate) {
    return true;
  }
}

class _PhotoTextPainter extends CustomPainter {
  final String text;
  final Color color;
  final double relativeSize;
  final Offset position;

  _PhotoTextPainter({
    required this.text,
    required this.color,
    required this.relativeSize,
    required this.position,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (text.isEmpty || size.isEmpty) return;

    final fontSize = relativeSize * size.shortestSide;

    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
          shadows: [
            Shadow(
              color: Colors.black54,
              blurRadius: fontSize * 0.12,
              offset: Offset(fontSize * 0.025, fontSize * 0.025),
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );

    try {
      painter.layout(maxWidth: size.width * 0.92);

      final maxX = (size.width - painter.width)
          .clamp(0.0, size.width)
          .toDouble();

      final maxY = (size.height - painter.height)
          .clamp(0.0, size.height)
          .toDouble();

      final dx = (position.dx * size.width - painter.width / 2)
          .clamp(0.0, maxX)
          .toDouble();

      final dy = (position.dy * size.height - painter.height / 2)
          .clamp(0.0, maxY)
          .toDouble();

      canvas.save();
      canvas.clipRect(Offset.zero & size);
      painter.paint(canvas, Offset(dx, dy));
      canvas.restore();
    } finally {
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _PhotoTextPainter oldDelegate) {
    return oldDelegate.text != text ||
        oldDelegate.color != color ||
        oldDelegate.relativeSize != relativeSize ||
        oldDelegate.position != position;
  }
}
