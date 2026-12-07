import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'services/chat_giphy_service.dart';

class ChatStickerStore {
  static const int _recentLimit = 40;
  static const int _favouriteLimit = 100;

  static String _key(int memberId, String category) {
    return 'chat_stickers_${memberId}_$category';
  }

  static Future<List<ChatGiphyItem>> _load(
    int memberId,
    String category,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(memberId, category));

    if (raw == null) return [];

    try {
      final data = jsonDecode(raw) as List<dynamic>;

      return data.map((item) {
        return ChatGiphyItem(
          id: item['id'] as String,
          title: item['title'] as String,
          previewUrl: item['previewUrl'] as String,
          mediaUrl: item['mediaUrl'] as String,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(
    int memberId,
    String category,
    List<ChatGiphyItem> items,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    final data = items.map((item) {
      return {
        'id': item.id,
        'title': item.title,
        'previewUrl': item.previewUrl,
        'mediaUrl': item.mediaUrl,
      };
    }).toList();

    final saved = await prefs.setString(
      _key(memberId, category),
      jsonEncode(data),
    );

    if (!saved) {
      throw StateError('Could not save sticker collection');
    }
  }

  static Future<List<ChatGiphyItem>> loadRecent(int memberId) {
    return _load(memberId, 'recent');
  }

  static Future<List<ChatGiphyItem>> loadFavourites(int memberId) {
    return _load(memberId, 'favourites');
  }

  static Future<void> addRecent(int memberId, ChatGiphyItem item) async {
    final items = await loadRecent(memberId);

    items.removeWhere((entry) => entry.id == item.id);
    items.insert(0, item);

    await _save(memberId, 'recent', items.take(_recentLimit).toList());
  }

  static Future<bool> toggleFavourite(int memberId, ChatGiphyItem item) async {
    final items = await loadFavourites(memberId);

    final exists = items.any((entry) => entry.id == item.id);

    if (exists) {
      items.removeWhere((entry) => entry.id == item.id);
    } else {
      if (items.length >= _favouriteLimit) {
        throw StateError('Favourite sticker limit reached');
      }

      items.insert(0, item);
    }

    await _save(memberId, 'favourites', items);

    return !exists;
  }
}
