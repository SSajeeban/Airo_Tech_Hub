import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'mock_chat_store.dart';

class ChatMessageInfoScreen extends StatelessWidget {
  final MemberChatMessage message;
  final int memberId;
  final String Function(String) translate;

  const ChatMessageInfoScreen({
    super.key,
    required this.message,
    required this.memberId,
    required this.translate,
  });

  String _tr(String text) => translate(text);

  bool get _isMine => message.senderId == memberId;

  String _formatDate(DateTime date) {
    return DateFormat('dd MMM yyyy, h:mm a').format(date);
  }

  String get _messageType {
    return switch (message.type) {
      ChatMessageType.text => _tr('Text'),
      ChatMessageType.image => _tr('Photo'),
      ChatMessageType.voice => _tr('Voice message'),
      ChatMessageType.document => _tr('Document'),
    };
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Widget _detailTile({
    required IconData icon,
    required String title,
    required String value,
    Color? iconColor,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor),
      title: Text(title),
      subtitle: Text(value),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bytes = message.attachmentBytes;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: colors.surfaceContainerHighest,
      child: Align(
        alignment: _isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _isMine ? colors.primaryContainer : colors.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.isForwarded)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    _tr('Forwarded'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              if (message.type == ChatMessageType.text)
                Text(message.content)
              else if (message.type == ChatMessageType.image &&
                  bytes != null &&
                  bytes.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    bytes,
                    width: 240,
                    height: 200,
                    fit: BoxFit.contain,
                    cacheWidth: 480,
                    errorBuilder: (_, _, _) => Text(_tr('Image unavailable')),
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      message.type == ChatMessageType.voice
                          ? Icons.mic
                          : message.type == ChatMessageType.image
                          ? Icons.image
                          : Icons.description,
                      size: 32,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Flexible(child: Text(message.fileName ?? _messageType)),
                  ],
                ),
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.isEdited) ...[
                    Text(_tr('Edited'), style: const TextStyle(fontSize: 10)),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    DateFormat('h:mm a').format(message.sentAt),
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (_isMine) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.check, size: 15, color: colors.onSurfaceVariant),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(_tr('Message info'))),
      body: SafeArea(
        child: ListView(
          children: [
            _buildPreview(context),
            const SizedBox(height: 8),
            if (_isMine) ...[
              _detailTile(
                icon: Icons.done_all,
                title: _tr('Read'),
                value: _tr('Not available yet'),
                iconColor: colors.onSurfaceVariant,
              ),
              const Divider(height: 1),
              _detailTile(
                icon: Icons.done_all,
                title: _tr('Delivered'),
                value: _tr('Not available yet'),
                iconColor: colors.onSurfaceVariant,
              ),
              const Divider(height: 1),
              _detailTile(
                icon: Icons.check,
                title: _tr('Saved locally'),
                value: _formatDate(message.sentAt),
              ),
              const Divider(height: 1),
            ],
            _detailTile(
              icon: Icons.person_outline,
              title: _tr('Sender'),
              value: _isMine ? _tr('You') : message.senderName,
            ),
            const Divider(height: 1),
            _detailTile(
              icon: Icons.schedule,
              title: _tr('Message time'),
              value: _formatDate(message.sentAt),
            ),
            const Divider(height: 1),
            _detailTile(
              icon: Icons.description_outlined,
              title: _tr('Message type'),
              value: _messageType,
            ),
            if (message.isEdited && message.editedAt != null) ...[
              const Divider(height: 1),
              _detailTile(
                icon: Icons.edit_outlined,
                title: _tr('Edited'),
                value: _formatDate(message.editedAt!),
              ),
            ],
            if (message.fileName != null) ...[
              const Divider(height: 1),
              _detailTile(
                icon: Icons.attach_file,
                title: _tr('File name'),
                value: message.fileName!,
              ),
            ],
            if (message.attachmentBytes != null) ...[
              const Divider(height: 1),
              _detailTile(
                icon: Icons.storage,
                title: _tr('File size'),
                value: _formatSize(message.attachmentBytes!.length),
              ),
            ],
            if (message.isForwarded) ...[
              const Divider(height: 1),
              _detailTile(
                icon: Icons.forward,
                title: _tr('Forwarded'),
                value: _tr('Yes'),
              ),
            ],
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _tr(
                  'Delivery and read receipts require backend synchronization.',
                ),
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
