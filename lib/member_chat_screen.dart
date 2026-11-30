import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'app_settings.dart';
import 'member_chat_contact.dart';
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

    final avatarIcon = switch (widget.contact.type) {
      ChatContactType.teacher => Icons.school,
      ChatContactType.student => Icons.person,
      ChatContactType.group => Icons.groups,
    };

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF101918)
          : const Color(0xFFF0F3F1),
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: teal.withValues(alpha: 0.14),
              child: Icon(avatarIcon, color: teal),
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
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 5,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: _tr('Message'),
                        filled: true,
                        fillColor: colors.surfaceContainerHighest,
                        prefixIcon: IconButton(
                          tooltip: _tr('Attachment'),
                          icon: const Icon(Icons.attach_file),
                          onPressed: () =>
                              _showComingSoon('Attachments coming soon'),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: teal,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: _controller.text.trim().isEmpty
                          ? _tr('Voice message')
                          : _tr('Send'),
                      color: Colors.white,
                      icon: Icon(
                        _controller.text.trim().isEmpty
                            ? Icons.mic
                            : Icons.send,
                      ),
                      onPressed: _controller.text.trim().isEmpty
                          ? () => _showComingSoon('Voice messages coming soon')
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
            Text(
              message.content,
              style: TextStyle(color: colors.onSurface, fontSize: 14),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              widthFactor: 1,
              child: Text(
                DateFormat('h:mm a').format(message.sentAt),
                style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
