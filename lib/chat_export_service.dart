import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';

import 'mock_chat_store.dart';

class ChatExportResult {
  final String fileName;
  final Uint8List bytes;

  const ChatExportResult({required this.fileName, required this.bytes});
}

class ChatExportService {
  ChatExportService._();

  static const int maxMediaBytes = 50 * 1024 * 1024;

  static String _safeName(String value) {
    var name = value.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_').trim();

    name = name.replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');

    if (name.isEmpty) {
      name = 'file';
    }

    if (name.length > 100) {
      name = name.substring(0, 100);
    }

    return name;
  }

  static String _folder(ChatMessageType type) {
    switch (type) {
      case ChatMessageType.image:
        return 'Images';
      case ChatMessageType.document:
        return 'Documents';
      case ChatMessageType.voice:
        return 'Voice_messages';
      case ChatMessageType.text:
        return 'Other';
    }
  }

  static ChatExportResult createExport({
    required String contactName,
    required List<MemberChatMessage> messages,
    required bool includeMedia,
  }) {
    final dateFormat = DateFormat('yyyy-MM-dd HH:mm:ss');

    final exportDate = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

    final baseName = 'Airo_Chat_${_safeName(contactName)}_$exportDate';

    final history = StringBuffer()
      ..writeln('Airo Tech Hub - Chat Export')
      ..writeln('Chat: $contactName')
      ..writeln('Exported: ${dateFormat.format(DateTime.now())}')
      ..writeln('Total messages: ${messages.length}')
      ..writeln('Media included: ${includeMedia ? 'Yes' : 'No'}')
      ..writeln('----------------------------------------')
      ..writeln();

    final archive = Archive();

    if (includeMedia) {
      final totalBytes = messages.fold<int>(
        0,
        (total, message) => total + (message.attachmentBytes?.length ?? 0),
      );

      if (totalBytes > maxMediaBytes) {
        throw StateError('Media export exceeds 50 MB');
      }
    }

    var attachmentIndex = 0;

    for (final message in messages) {
      final time = dateFormat.format(message.sentAt);
      final sender = message.senderName;

      if (message.type == ChatMessageType.text) {
        history.writeln('[$time] $sender: ${message.content}');
        continue;
      }

      final originalName = message.fileName ?? message.content;

      final safeName = _safeName(originalName);

      final bytes = message.attachmentBytes;

      if (includeMedia && bytes != null && bytes.isNotEmpty) {
        attachmentIndex++;

        final attachmentPath =
            '${_folder(message.type)}/${attachmentIndex}_$safeName';

        archive.addFile(ArchiveFile(attachmentPath, bytes.length, bytes));

        history.writeln(
          '[$time] $sender: [${message.type.name}] $attachmentPath',
        );
      } else {
        history.writeln(
          '[$time] $sender: [${message.type.name}] $originalName (attachment not included)',
        );
      }
    }

    final textBytes = Uint8List.fromList(utf8.encode(history.toString()));

    if (!includeMedia) {
      return ChatExportResult(fileName: '$baseName.txt', bytes: textBytes);
    }

    archive.addFile(
      ArchiveFile('Chat_history.txt', textBytes.length, textBytes),
    );

    final zipBytes = ZipEncoder().encode(archive);

    return ChatExportResult(
      fileName: '$baseName.zip',
      bytes: Uint8List.fromList(zipBytes),
    );
  }
}
