import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:crop_your_image/crop_your_image.dart';
import 'package:image/image.dart' as img;

import 'chat_custom_sticker_store.dart';

class ChatCustomStickerEditor extends StatefulWidget {
  final Uint8List imageBytes;
  final String Function(String) translate;

  const ChatCustomStickerEditor({
    super.key,
    required this.imageBytes,
    required this.translate,
  });

  @override
  State<ChatCustomStickerEditor> createState() =>
      _ChatCustomStickerEditorState();
}

class _ChatCustomStickerEditorState extends State<ChatCustomStickerEditor> {
  final CropController _controller = CropController();

  Uint8List? _preview;
  bool _processing = false;

  String _tr(String text) => widget.translate(text);

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr(message))));
  }

  void _onCropped(CropResult result) {
    if (!mounted) return;

    try {
      if (result is! CropSuccess) {
        throw StateError('Crop failed');
      }

      final decoded = img.decodeImage(result.croppedImage);

      if (decoded == null) {
        throw StateError('Invalid image');
      }

      var resized = img.copyResize(
        decoded,
        width: 512,
        height: 512,
        interpolation: img.Interpolation.average,
      );

      var bytes = Uint8List.fromList(img.encodePng(resized));

      while (bytes.length > ChatCustomStickerStore.maxStickerBytes &&
          resized.width > 128) {
        resized = img.copyResize(
          resized,
          width: resized.width * 3 ~/ 4,
          height: resized.height * 3 ~/ 4,
        );

        bytes = Uint8List.fromList(img.encodePng(resized));
      }

      if (bytes.length > ChatCustomStickerStore.maxStickerBytes) {
        throw StateError('Sticker is too large');
      }

      setState(() {
        _preview = bytes;
        _processing = false;
      });
    } catch (_) {
      setState(() => _processing = false);
      _showError('Could not create sticker');
    }
  }

  void _crop() {
    if (_processing) return;

    setState(() => _processing = true);

    try {
      _controller.crop();
    } catch (_) {
      setState(() => _processing = false);
      _showError('Could not crop image');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _tr(_preview == null ? 'Create sticker' : 'Sticker preview'),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                color: colors.surfaceContainerHighest,
                child: _preview == null
                    ? Crop(
                        image: widget.imageBytes,
                        controller: _controller,
                        aspectRatio: 1,
                        onCropped: _onCropped,
                      )
                    : Center(
                        child: Image.memory(
                          _preview!,
                          width: 240,
                          height: 240,
                          fit: BoxFit.contain,
                        ),
                      ),
              ),
            ),
            if (_processing) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _tr(
                      _preview == null
                          ? 'Adjust the crop area'
                          : 'Your sticker is ready',
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  if (_preview != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.crop),
                      label: Text(_tr('Crop again')),
                      onPressed: () {
                        setState(() => _preview = null);
                      },
                    ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    icon: Icon(_preview == null ? Icons.crop : Icons.check),
                    label: Text(
                      _tr(
                        _preview == null ? 'Preview sticker' : 'Save sticker',
                      ),
                    ),
                    onPressed: _processing
                        ? null
                        : () {
                            if (_preview == null) {
                              _crop();
                            } else {
                              Navigator.of(context).pop(_preview);
                            }
                          },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
