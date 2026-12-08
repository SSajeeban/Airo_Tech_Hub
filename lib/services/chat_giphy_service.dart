import 'dart:typed_data';

import 'package:dio/dio.dart';

class ChatGiphyItem {
  final String id;
  final String title;
  final String previewUrl;
  final String mediaUrl;

  const ChatGiphyItem({
    required this.id,
    required this.title,
    required this.previewUrl,
    required this.mediaUrl,
  });
}

class ChatGiphyService {
  static const _apiKey = String.fromEnvironment('GIPHY_API_KEY');

  static bool get isConfigured => _apiKey.isNotEmpty;

  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://api.giphy.com/v1',
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  Future<List<ChatGiphyItem>> loadMedia({
    required bool stickers,
    String query = '',
    int offset = 0,
  }) async {
    if (!isConfigured) {
      throw StateError('GIPHY API key is not configured');
    }

    final category = stickers ? 'stickers' : 'gifs';
    final search = query.trim();
    final endpoint = search.isEmpty ? 'trending' : 'search';

    final response = await _dio.get(
      '/$category/$endpoint',
      queryParameters: {
        'api_key': _apiKey,
        'limit': 24,
        'offset': offset,
        'rating': 'g',
        if (search.isNotEmpty) 'q': search,
      },
    );

    final data = response.data['data'] as List<dynamic>;
    final items = <ChatGiphyItem>[];

    for (final item in data) {
      final images = item['images'];

      final preview = images?['fixed_width_small']?['url']?.toString() ?? '';

      final media = images?['fixed_width']?['url']?.toString() ?? '';

      if (preview.isEmpty || media.isEmpty) continue;

      items.add(
        ChatGiphyItem(
          id: item['id'].toString(),
          title: item['title']?.toString() ?? '',
          previewUrl: preview,
          mediaUrl: media,
        ),
      );
    }

    return items;
  }

  Future<Uint8List> downloadMedia(ChatGiphyItem item) async {
    const maxBytes = 10 * 1024 * 1024;

    final uri = Uri.tryParse(item.mediaUrl);

    if (uri == null ||
        uri.scheme != 'https' ||
        !(uri.host == 'giphy.com' || uri.host.endsWith('.giphy.com'))) {
      throw StateError('Invalid media URL');
    }

    final response = await _dio.get<ResponseBody>(
      item.mediaUrl,
      options: Options(
        responseType: ResponseType.stream,
        followRedirects: false,
      ),
    );

    final body = response.data;

    if (body == null) {
      throw StateError('Could not read media');
    }

    final builder = BytesBuilder(copy: false);
    int received = 0;

    await for (final chunk in body.stream) {
      received += chunk.length;

      if (received > maxBytes) {
        throw StateError('Maximum file size is 10 MB');
      }

      builder.add(chunk);
    }

    final bytes = builder.takeBytes();

    if (bytes.length < 6) {
      throw StateError('Invalid media file');
    }

    final signature = String.fromCharCodes(bytes.take(6));

    if (signature != 'GIF87a' && signature != 'GIF89a') {
      throw StateError('Invalid GIF file');
    }

    return bytes;
  }

  void dispose() {
    _dio.close(force: true);
  }
}
