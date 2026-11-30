import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatProfileAvatar extends StatefulWidget {
  final String name;
  final int? memberId;
  final bool isGroup;
  final double radius;

  const ChatProfileAvatar({
    super.key,
    required this.name,
    this.memberId,
    this.isGroup = false,
    this.radius = 25,
  });

  @override
  State<ChatProfileAvatar> createState() => _ChatProfileAvatarState();
}

class _ChatProfileAvatarState extends State<ChatProfileAvatar> {
  late Future<MemoryImage?> _photo;

  @override
  void initState() {
    super.initState();
    _photo = _loadPhoto();
  }

  @override
  void didUpdateWidget(ChatProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.memberId != widget.memberId) {
      _photo = _loadPhoto();
    }
  }

  Future<MemoryImage?> _loadPhoto() async {
    final id = widget.memberId;

    if (id == null || widget.isGroup) return null;

    try {
      final prefs = await SharedPreferences.getInstance();
      final image = prefs.getString('member_${id}_image');

      if (image == null || image.isEmpty) return null;

      return MemoryImage(base64Decode(image));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);

    final name = widget.name.trim();

    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();

    return FutureBuilder<MemoryImage?>(
      future: _photo,
      builder: (context, snapshot) {
        final photo = snapshot.data;

        return CircleAvatar(
          radius: widget.radius,
          backgroundColor: teal.withValues(alpha: 0.15),
          foregroundImage: photo,
          onForegroundImageError: photo == null ? null : (_, _) {},
          child: widget.isGroup
              ? Icon(Icons.groups, color: teal, size: widget.radius)
              : Text(
                  initial,
                  style: TextStyle(
                    color: teal,
                    fontSize: widget.radius * 0.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        );
      },
    );
  }
}
