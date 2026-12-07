import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

class ChatCustomSticker {
  final String id;
  final String name;
  final Uint8List bytes;

  const ChatCustomSticker({
    required this.id,
    required this.name,
    required this.bytes,
  });
}

class ChatCustomStickerStore {
  static const int maxStickers = 30;
  static const int maxStickerBytes = 512 * 1024;

  static String _key(int memberId) {
    return 'chat_custom_stickers_$memberId';
  }

  static Future<List<ChatCustomSticker>> load(int memberId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(memberId));

    if (raw == null) return [];

    final items = <ChatCustomSticker>[];

    try {
      final data = jsonDecode(raw) as List<dynamic>;

      for (final item in data.take(maxStickers)) {
        try {
          final bytes = base64Decode(item['bytes'] as String);

          if (bytes.isEmpty || bytes.length > maxStickerBytes) {
            continue;
          }

          items.add(
            ChatCustomSticker(
              id: item['id'] as String,
              name: item['name'] as String,
              bytes: bytes,
            ),
          );
        } catch (_) {
          continue;
        }
      }
    } catch (_) {
      throw StateError('Could not read custom stickers');
    }

    return items;
  }

  static Future<void> _save(int memberId, List<ChatCustomSticker> items) async {
    final prefs = await SharedPreferences.getInstance();

    final data = items.map((item) {
      return {
        'id': item.id,
        'name': item.name,
        'bytes': base64Encode(item.bytes),
      };
    }).toList();

    final saved = await prefs.setString(_key(memberId), jsonEncode(data));

    if (!saved) {
      throw StateError('Could not save custom stickers');
    }
  }

  static Future<ChatCustomSticker> add(int memberId, Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxStickerBytes) {
      throw StateError('Invalid sticker size');
    }

    final items = await load(memberId);

    if (items.length >= maxStickers) {
      throw StateError('Custom sticker limit reached');
    }

    final id = DateTime.now().microsecondsSinceEpoch.toString();

    final sticker = ChatCustomSticker(
      id: id,
      name: 'sticker_$id.png',
      bytes: Uint8List.fromList(bytes),
    );

    items.insert(0, sticker);

    await _save(memberId, items);

    return sticker;
  }

  static Future<void> remove(int memberId, String stickerId) async {
    final items = await load(memberId);

    items.removeWhere((item) => item.id == stickerId);

    await _save(memberId, items);
  }
}
