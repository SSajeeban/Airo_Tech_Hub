import 'dart:ui' show Rect;

import 'package:share_plus/share_plus.dart';

import 'mock_chat_store.dart';

class ChatShareService {
  ChatShareService._();

  static const int maxShareBytes = 50 * 1024 * 1024;

  static String _safeFileName(String name) {
    final safe = name
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .trim()
        .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');

    return safe.isEmpty ? 'attachment' : safe;
  }

  static Future<ShareResult> shareMessages({
    required List<MemberChatMessage> messages,
    required Rect sharePositionOrigin,
  }) async {
    if (messages.isEmpty || messages.any((message) => message.isDeleted)) {
      throw ArgumentError('Invalid messages');
    }

    final ordered = messages.toList();

    ordered.sort((a, b) {
      final order = a.sentAt.compareTo(b.sentAt);

      if (order != 0) return order;

      final aId = int.tryParse(a.id.split('_').last) ?? 0;
      final bId = int.tryParse(b.id.split('_').last) ?? 0;

      return aId.compareTo(bId);
    });

    final texts = <String>[];
    final files = <XFile>[];
    final fileNames = <String>[];

    var totalBytes = 0;

    for (final message in ordered) {
      if (message.type == ChatMessageType.text) {
        texts.add(message.content);
        continue;
      }

      final bytes = message.attachmentBytes;

      if (bytes == null || bytes.isEmpty) {
        throw StateError('Attachment unavailable');
      }

      totalBytes += bytes.length;

      if (totalBytes > maxShareBytes) {
        throw StateError('Maximum share size is 50 MB');
      }

      final fallbackName = switch (message.type) {
        ChatMessageType.image => 'image',
        ChatMessageType.voice => 'voice_message.wav',
        ChatMessageType.document => 'document',
        ChatMessageType.text => 'message.txt',
      };

      final name = _safeFileName(message.fileName ?? fallbackName);

      final uniqueName = '${files.length + 1}_$name';

      final extension = name.split('.').last.toLowerCase();

      final mimeType = switch (extension) {
        'wav' => 'audio/wav',
        'mp3' => 'audio/mpeg',
        'm4a' => 'audio/mp4',
        'aac' => 'audio/aac',
        'ogg' => 'audio/ogg',
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'gif' => 'image/gif',
        'webp' => 'image/webp',
        'pdf' => 'application/pdf',
        'txt' => 'text/plain',
        'doc' => 'application/msword',
        'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xls' => 'application/vnd.ms-excel',
        'xlsx' =>
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'ppt' => 'application/vnd.ms-powerpoint',
        'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        _ => 'application/octet-stream',
      };

      files.add(XFile.fromData(bytes, name: uniqueName, mimeType: mimeType));

      fileNames.add(uniqueName);
    }

    return SharePlus.instance.share(
      ShareParams(
        text: texts.isEmpty ? null : texts.join('\n'),
        files: files.isEmpty ? null : files,
        fileNameOverrides: files.isEmpty ? null : fileNames,
        sharePositionOrigin: sharePositionOrigin,
        downloadFallbackEnabled: false,
      ),
    );
  }
}
