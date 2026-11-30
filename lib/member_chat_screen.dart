import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import 'app_settings.dart';
import 'member_chat_contact.dart';
import 'chat_profile_avatar.dart';
import 'mock_chat_store.dart';

class MemberChatScreen extends StatefulWidget {
  final int memberId;
  final int groupId;
  final String memberName;
  final MemberChatContact contact;

  const MemberChatScreen({
    super.key,
    required this.memberId,
    required this.groupId,
    required this.memberName,
    required this.contact,
  });

  @override
  State<MemberChatScreen> createState() => _MemberChatScreenState();
}

class _MemberChatScreenState extends State<MemberChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _store = MockChatStore.instance;

  String _tr(String value) => AppSettings.instance.tr(value);

  late final String _conversationId;

  @override
  void initState() {
    super.initState();

    _conversationId = _store.conversationKey(
      memberId: widget.memberId,
      contactId: widget.contact.id,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _controller.text.trim();

    if (text.isEmpty) return;

    _store.sendText(
      groupId: widget.groupId,
      senderId: widget.memberId,
      senderName: widget.memberName,
      conversationId: _conversationId,
      text: text,
    );

    _controller.clear();
    setState(() {});

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;

      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr(feature))));
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);

    final colors = Theme.of(context).colorScheme;

    final isDark = colors.brightness == Brightness.dark;

    final role = switch (widget.contact.type) {
      ChatContactType.teacher => 'Teacher',
      ChatContactType.student => 'Student',
      ChatContactType.group => 'Group Chat',
    };

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF101918)
          : const Color(0xFFF0F3F1),
      appBar: AppBar(
        titleSpacing: 0,
        actions: [
          IconButton(
            tooltip: _tr('Video call'),
            iconSize: 26,
            icon: const Icon(Icons.videocam_outlined),
            onPressed: () => _showComingSoon('Video calls coming soon'),
          ),
          IconButton(
            tooltip: _tr('Audio call'),
            iconSize: 24,
            icon: const Icon(Icons.call_outlined),
            onPressed: () => _showComingSoon('Audio calls coming soon'),
          ),
        ],
        title: Row(
          children: [
            ChatProfileAvatar(
              name: widget.contact.name,
              memberId: widget.contact.id.startsWith('student:')
                  ? int.tryParse(widget.contact.id.split(':').last)
                  : null,
              isGroup: widget.contact.type == ChatContactType.group,
              radius: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.contact.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    _tr(role),
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: _store,
                builder: (context, child) {
                  final messages = _store.messagesFor(
                    groupId: widget.groupId,
                    conversationId: _conversationId,
                  );

                  if (messages.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline,
                            size: 48,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _tr('Start a conversation'),
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[messages.length - 1 - index];

                      return _buildMessage(message);
                    },
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              color: colors.surface,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: _tr('Emoji'),
                            iconSize: 26,
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 48,
                            ),
                            icon: const Icon(Icons.emoji_emotions_outlined),
                            onPressed: _showEmojiPicker,
                          ),
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              minLines: 1,
                              maxLines: 5,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                hintText: _tr('Message'),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: _tr('Attachment'),
                            iconSize: 26,
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 48,
                            ),
                            icon: const Icon(Icons.attach_file),
                            onPressed: _showAttachmentMenu,
                          ),
                          IconButton(
                            tooltip: _tr('Camera'),
                            iconSize: 26,
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 48,
                            ),
                            icon: const Icon(Icons.camera_alt_outlined),
                            onPressed: () => _pickAttachment('Camera'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: _tr('Voice message'),
                    iconSize: 26,
                    color: teal,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.mic_none),
                    onPressed: () =>
                        _showComingSoon('Voice messages coming soon'),
                  ),
                  const SizedBox(width: 4),
                  Material(
                    color: teal,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: _tr('Send'),
                      iconSize: 20,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 40,
                      ),
                      color: Colors.white,
                      disabledColor: Colors.white54,
                      icon: const Icon(Icons.send_rounded),
                      onPressed: _controller.text.trim().isEmpty
                          ? null
                          : _sendMessage,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEmojiPicker() async {
    const emojis = [
      '😀',
      '😃',
      '😊',
      '😂',
      '🤣',
      '😍',
      '🥰',
      '😎',
      '🤔',
      '😢',
      '😭',
      '😡',
      '👍',
      '👎',
      '👏',
      '🙏',
      '❤️',
      '🔥',
      '🎉',
      '💯',
      '✨',
      '👋',
      '💪',
      '✅',
      '📚',
      '✍️',
      '🎓',
      '💡',
      '🤝',
      '🙌',
    ];

    final emoji = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SizedBox(
          height: 260,
          child: GridView.extent(
            maxCrossAxisExtent: 58,
            padding: const EdgeInsets.all(12),
            children: [
              for (final emoji in emojis)
                InkWell(
                  onTap: () => Navigator.pop(sheetContext, emoji),
                  child: Center(
                    child: Text(emoji, style: const TextStyle(fontSize: 30)),
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (!mounted || emoji == null) return;

    final selection = _controller.selection;
    final text = _controller.text;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;

    setState(() {
      _controller.value = TextEditingValue(
        text: text.replaceRange(start, end, emoji),
        selection: TextSelection.collapsed(offset: start + emoji.length),
      );
    });
  }

  bool _pickingAttachment = false;

  Future<void> _pickAttachment(String option) async {
    if (_pickingAttachment) return;

    _pickingAttachment = true;

    try {
      if (option == 'Camera') {
        final photo = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
          maxWidth: 1920,
        );

        if (!mounted || photo == null) return;

        if (await photo.length() > 10 * 1024 * 1024) {
          _showComingSoon('Maximum file size is 10 MB');
          return;
        }

        final bytes = await photo.readAsBytes();

        if (!mounted) return;

        _store.sendAttachment(
          groupId: widget.groupId,
          senderId: widget.memberId,
          senderName: widget.memberName,
          conversationId: _conversationId,
          fileName: photo.name,
          bytes: bytes,
          type: ChatMessageType.image,
        );
      } else {
        final file = await FilePicker.pickFile(
          type: option == 'Photo'
              ? FileType.image
              : option == 'Document'
              ? FileType.custom
              : FileType.any,
          allowedExtensions: option == 'Document'
              ? ['pdf', 'doc', 'docx', 'txt', 'ppt', 'pptx', 'xls', 'xlsx']
              : null,
        );

        if (!mounted || file == null) return;

        final chunks = <int>[];

        await for (final chunk in file.readAsByteStream()) {
          if (!mounted) return;

          if (chunks.length + chunk.length > 10 * 1024 * 1024) {
            _showComingSoon('Maximum file size is 10 MB');
            return;
          }

          chunks.addAll(chunk);
        }

        if (!mounted) return;

        final bytes = Uint8List.fromList(chunks);

        if (bytes.isEmpty) {
          _showComingSoon('Could not read file');
          return;
        }

        _store.sendAttachment(
          groupId: widget.groupId,
          senderId: widget.memberId,
          senderName: widget.memberName,
          conversationId: _conversationId,
          fileName: file.name,
          bytes: bytes,
          type: option == 'Photo'
              ? ChatMessageType.image
              : ChatMessageType.document,
        );
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;

        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not open attachment');
      }
    } finally {
      _pickingAttachment = false;
    }
  }

  Future<void> _showAttachmentMenu() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_outlined, size: 28),
              title: Text(_tr('Photo')),
              onTap: () => Navigator.pop(sheetContext, 'Photo'),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined, size: 28),
              title: Text(_tr('Document')),
              onTap: () => Navigator.pop(sheetContext, 'Document'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open, size: 28),
              title: Text(_tr('File')),
              onTap: () => Navigator.pop(sheetContext, 'File'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, size: 28),
              title: Text(_tr('Camera')),
              onTap: () => Navigator.pop(sheetContext, 'Camera'),
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );

    if (!mounted || selected == null) return;
    await _pickAttachment(selected);
  }

  Future<void> _downloadAttachment(MemberChatMessage message) async {
    final bytes = message.attachmentBytes;

    if (bytes == null || bytes.isEmpty) return;

    try {
      await FilePicker.saveFile(
        fileName: message.fileName ?? message.content,
        bytes: bytes,
        dialogTitle: _tr('Save file'),
      );
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not save file');
      }
    }
  }

  String _attachmentSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    return '$bytes B';
  }

  void _previewImage(MemberChatMessage message) {
    final bytes = message.attachmentBytes;

    if (bytes == null || bytes.isEmpty) return;

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        message.fileName ?? message.content,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _tr('Download'),
                    color: Colors.white,
                    icon: const Icon(Icons.download),
                    onPressed: () => _downloadAttachment(message),
                  ),
                  IconButton(
                    tooltip: _tr('Close'),
                    color: Colors.white,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(dialogContext),
                  ),
                ],
              ),
              Flexible(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white,
                        size: 48,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMessageContent(MemberChatMessage message) {
    final colors = Theme.of(context).colorScheme;
    final bytes = message.attachmentBytes;

    if (bytes == null || bytes.isEmpty) {
      return Text(
        message.content,
        style: TextStyle(color: colors.onSurface, fontSize: 14),
      );
    }

    if (message.type == ChatMessageType.image) {
      return GestureDetector(
        onTap: () => _previewImage(message),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.memory(
            bytes,
            width: 250,
            height: 220,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => SizedBox(
              width: 200,
              height: 100,
              child: Center(child: Text(_tr('Could not display image'))),
            ),
          ),
        ),
      );
    }

    final fileName = message.fileName ?? message.content;
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toUpperCase()
        : 'FILE';

    return Container(
      width: 260,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFF1B9A85).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.description_outlined,
              color: Color(0xFF1B9A85),
              size: 28,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_attachmentSize(bytes.length)} - $extension',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: _tr('Download'),
            icon: const Icon(Icons.download_outlined),
            color: const Color(0xFF1B9A85),
            onPressed: () => _downloadAttachment(message),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(MemberChatMessage message) {
    final colors = Theme.of(context).colorScheme;

    final isDark = colors.brightness == Brightness.dark;

    final isMine = message.senderId == widget.memberId;

    final bubbleColor = isMine
        ? isDark
              ? const Color(0xFF164C40)
              : const Color(0xFFD5F1DF)
        : colors.surface;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(isMine ? 14 : 3),
            bottomRight: Radius.circular(isMine ? 3 : 14),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isMine && widget.contact.type == ChatContactType.group)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  message.senderName,
                  style: const TextStyle(
                    color: Color(0xFF1B9A85),
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            if (message.type == ChatMessageType.text)
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 10,
                runSpacing: 3,
                children: [
                  _buildMessageContent(message),
                  Text(
                    DateFormat('h:mm a').format(message.sentAt),
                    style: TextStyle(
                      fontSize: 10,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              )
            else ...[
              _buildMessageContent(message),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  DateFormat('h:mm a').format(message.sentAt),
                  style: TextStyle(
                    fontSize: 10,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
