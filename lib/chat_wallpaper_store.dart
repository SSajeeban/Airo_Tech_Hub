import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

class ChatWallpaperStore {
  static const int maxImageBytes = 512 * 1024;

  static String _key({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) {
    return 'chat_wallpaper_${memberId}_${groupId}_$conversationId';
  }

  static Future<Uint8List?> load({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final encoded = prefs.getString(
      _key(
        memberId: memberId,
        groupId: groupId,
        conversationId: conversationId,
      ),
    );

    if (encoded == null || encoded.isEmpty) {
      return null;
    }

    if (encoded.length > ((maxImageBytes + 2) ~/ 3) * 4) {
      return null;
    }

    try {
      final bytes = base64Decode(encoded);

      if (bytes.isEmpty || bytes.length > maxImageBytes) {
        return null;
      }

      return bytes;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({
    required int memberId,
    required int groupId,
    required String conversationId,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) {
      throw ArgumentError('Wallpaper image is empty');
    }

    if (bytes.length > maxImageBytes) {
      throw ArgumentError('Wallpaper exceeds 512 KB');
    }

    final prefs = await SharedPreferences.getInstance();

    final saved = await prefs.setString(
      _key(
        memberId: memberId,
        groupId: groupId,
        conversationId: conversationId,
      ),
      base64Encode(bytes),
    );

    if (!saved) {
      throw StateError('Could not save wallpaper');
    }
  }

  static Future<void> remove({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final removed = await prefs.remove(
      _key(
        memberId: memberId,
        groupId: groupId,
        conversationId: conversationId,
      ),
    );

    if (!removed) {
      throw StateError('Could not remove wallpaper');
    }
  }
}
