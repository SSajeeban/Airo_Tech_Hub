import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

import 'chat_wallpaper_store.dart';

import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'chat_theme_store.dart';

class ChatThemeResult {
  final ChatThemeOption theme;
  final Uint8List? wallpaper;

  const ChatThemeResult({required this.theme, required this.wallpaper});
}

class ChatThemeScreen extends StatefulWidget {
  final ChatThemeOption currentTheme;

  final Uint8List? currentWallpaper;
  final String Function(String value)? translate;

  const ChatThemeScreen({
    super.key,
    required this.currentTheme,
    this.currentWallpaper,
    this.translate,
  });

  @override
  State<ChatThemeScreen> createState() => _ChatThemeScreenState();
}

class _ChatThemeScreenState extends State<ChatThemeScreen> {
  static const teal = Color(0xFF1B9A85);

  late ChatThemeOption _selectedTheme;
  Uint8List? _selectedWallpaper;
  bool _pickingWallpaper = false;

  String _tr(String value) =>
      widget.translate?.call(value) ?? AppSettings.instance.tr(value);

  @override
  void initState() {
    super.initState();
    _selectedTheme = widget.currentTheme;
    _selectedWallpaper = widget.currentWallpaper;
  }

  Future<void> _pickWallpaper() async {
    if (_pickingWallpaper) return;

    setState(() {
      _pickingWallpaper = true;
    });

    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 1920,
        imageQuality: 65,
      );

      if (image == null || !mounted) return;

      final length = await image.length();

      if (!mounted) return;

      if (length == 0 || length > ChatWallpaperStore.maxImageBytes) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tr('Please choose a smaller image (maximum 512 KB)'),
            ),
          ),
        );
        return;
      }

      final bytes = await image.readAsBytes();

      if (!mounted) return;

      if (bytes.isEmpty || bytes.length > ChatWallpaperStore.maxImageBytes) {
        return;
      }

      final codec = await ui.instantiateImageCodec(bytes);

      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }

      if (!mounted) return;

      setState(() {
        _selectedWallpaper = bytes;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_tr('Could not load wallpaper'))),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _pickingWallpaper = false;
        });
      }
    }
  }

  Widget _buildWallpaperOptions() {
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _tr('Wallpaper'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: teal,
                  size: 28,
                ),
                title: Text(
                  _tr(
                    _selectedWallpaper == null
                        ? 'Choose from Gallery'
                        : 'Change wallpaper',
                  ),
                ),
                subtitle: Text(_tr('Select your favourite photo')),
                trailing: _pickingWallpaper
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: _pickingWallpaper ? null : _pickWallpaper,
              ),
              if (_selectedWallpaper != null) ...[
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.delete_outline, color: colors.error),
                  title: Text(
                    _tr('Remove wallpaper'),
                    style: TextStyle(color: colors.error),
                  ),
                  onTap: _pickingWallpaper
                      ? null
                      : () {
                          setState(() {
                            _selectedWallpaper = null;
                          });
                        },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _messageBubble({
    required String message,
    required String time,
    required Color background,
    required bool isMine,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 7),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(isMine ? 14 : 3),
            bottomRight: Radius.circular(isMine ? 3 : 14),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _tr(message),
              style: TextStyle(color: colors.onSurface, fontSize: 14),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  time,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
                if (isMine) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.done_all, color: teal, size: 15),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _selectedTheme.background(isDark),
        image: _selectedWallpaper == null
            ? null
            : DecorationImage(
                image: MemoryImage(_selectedWallpaper!),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                  isDark
                      ? Colors.black.withValues(alpha: 0.35)
                      : Colors.white.withValues(alpha: 0.12),
                  BlendMode.srcOver,
                ),
              ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_tr('Today'), style: const TextStyle(fontSize: 12)),
            ),
          ),
          const SizedBox(height: 20),
          _messageBubble(
            message: 'Hello!',
            time: '10:30 AM',
            background: colors.surface,
            isMine: false,
          ),
          const SizedBox(height: 12),
          _messageBubble(
            message: 'How are you?',
            time: '10:31 AM',
            background: _selectedTheme.bubble(isDark),
            isMine: true,
          ),
          const SizedBox(height: 12),
          _messageBubble(
            message: 'I am fine, thank you!',
            time: '10:32 AM',
            background: colors.surface,
            isMine: false,
          ),
          const SizedBox(height: 12),
          _messageBubble(
            message: 'Have a nice day!',
            time: '10:33 AM',
            background: _selectedTheme.bubble(isDark),
            isMine: true,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.emoji_emotions_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _tr('Message'),
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                      Icon(Icons.attach_file, color: colors.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.camera_alt_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const CircleAvatar(
                radius: 24,
                backgroundColor: teal,
                child: Icon(Icons.mic, color: Colors.white),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _themeCard(ChatThemeOption theme) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final selected = theme.id == _selectedTheme.id;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedTheme = theme;
        });
      },
      child: Column(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.background(isDark),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? teal : colors.outlineVariant,
                  width: selected ? 2.5 : 1,
                ),
              ),
              child: Stack(
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: 48,
                          height: 17,
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          width: 48,
                          height: 17,
                          decoration: BoxDecoration(
                            color: theme.bubble(isDark),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (selected)
                    const Positioned(
                      top: 0,
                      right: 0,
                      child: Icon(Icons.check_circle, color: teal, size: 20),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _tr(theme.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: selected ? teal : colors.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_tr('Chat theme')),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                _selectedTheme = ChatThemeStore.find('default');
                _selectedWallpaper = null;
              });
            },
            child: Text(_tr('Reset')),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    _tr('Theme preview'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildPreview(),
                  const SizedBox(height: 24),
                  _buildWallpaperOptions(),
                  const SizedBox(height: 24),
                  Text(
                    _tr('Choose theme'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 16,
                          mainAxisExtent: 115,
                        ),
                    itemCount: ChatThemeStore.themes.length,
                    itemBuilder: (context, index) {
                      return _themeCard(ChatThemeStore.themes[index]);
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _tr('This theme applies only to this chat'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: teal,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _pickingWallpaper
                      ? null
                      : () {
                          Navigator.of(context).pop(
                            ChatThemeResult(
                              theme: _selectedTheme,
                              wallpaper: _selectedWallpaper,
                            ),
                          );
                        },
                  child: Text(
                    _tr('Apply theme'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
