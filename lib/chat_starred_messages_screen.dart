import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'app_settings.dart';
import 'mock_chat_store.dart';

class ChatStarredMessagesScreen extends StatefulWidget {
  final int memberId;
  final int groupId;
  final String conversationId;
  final String contactName;
  final String Function(String value)? translate;

  const ChatStarredMessagesScreen({
    super.key,
    required this.memberId,
    required this.groupId,
    required this.conversationId,
    required this.contactName,
    this.translate,
  });

  @override
  State<ChatStarredMessagesScreen> createState() =>
      _ChatStarredMessagesScreenState();
}

class _ChatStarredMessagesScreenState extends State<ChatStarredMessagesScreen> {
  final _store = MockChatStore.instance;
  final _searchController = TextEditingController();

  bool _searchOpen = false;
  String _query = '';

  String _tr(String value) =>
      widget.translate?.call(value) ?? AppSettings.instance.tr(value);

  List<MemberChatMessage> get _messages => _store
      .starredMessagesFor(
        memberId: widget.memberId,
        groupId: widget.groupId,
        conversationId: widget.conversationId,
      )
      .reversed
      .toList();

  String _messageLabel(MemberChatMessage message) {
    return switch (message.type) {
      ChatMessageType.text => message.content,
      ChatMessageType.image => _tr('Photo'),
      ChatMessageType.voice => _tr('Voice message'),
      ChatMessageType.document => message.fileName ?? _tr('Document'),
    };
  }

  void _unstar(Set<String> ids) {
    final success = _store.setMessagesStarred(
      memberId: widget.memberId,
      groupId: widget.groupId,
      conversationId: widget.conversationId,
      messageIds: ids,
      starred: false,
    );

    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tr('Could not update starred messages'))),
      );
    }
  }

  Future<void> _unstarAll() async {
    final ids = _messages.map((message) => message.id).toSet();

    if (ids.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('Unstar all messages?')),
        content: Text(_tr('Messages will remain in your chat.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_tr('Unstar all')),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    _unstar(ids);
  }

  Widget _buildContent(MemberChatMessage message) {
    final bytes = message.attachmentBytes;

    if (message.type == ChatMessageType.image &&
        bytes != null &&
        bytes.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          bytes,
          width: 180,
          height: 130,
          cacheWidth: 360,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Text(_tr('Photo unavailable')),
        ),
      );
    }

    if (message.type == ChatMessageType.voice ||
        message.type == ChatMessageType.document) {
      return Row(
        children: [
          Icon(
            message.type == ChatMessageType.voice
                ? Icons.mic
                : Icons.description_outlined,
            color: const Color(0xFF1B9A85),
            size: 30,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(_messageLabel(message))),
        ],
      );
    }

    return Text(_messageLabel(message), style: const TextStyle(fontSize: 15));
  }

  Widget _buildItem(MemberChatMessage message) {
    final colors = Theme.of(context).colorScheme;
    final isMine = message.senderId == widget.memberId;

    final sender = isMine ? _tr('You') : message.senderName;

    return InkWell(
      onTap: () => Navigator.pop(context, message.id),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF1B9A85)
                      .withValues(alpha: 0.15),
                  child: const Icon(Icons.person, color: Color(0xFF1B9A85)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sender,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        widget.contactName,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  DateFormat('dd/MM/yyyy').format(message.sentAt),
                  style: const TextStyle(fontSize: 11),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isMine
                    ? const Color(0xFF1B9A85).withValues(alpha: 0.12)
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildContent(message),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(
                        Icons.star,
                        size: 12,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        DateFormat('h:mm a').format(message.sentAt),
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      IconButton(
                        tooltip: _tr('Unstar'),
                        icon: const Icon(Icons.star_border, size: 20),
                        onPressed: () => _unstar({message.id}),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: _tr('Search starred messages'),
                  border: InputBorder.none,
                ),
                onChanged: (value) {
                  setState(() {
                    _query = value.trim().toLowerCase();
                  });
                },
              )
            : Text(_tr('Starred messages')),
        actions: [
          IconButton(
            tooltip: _tr(_searchOpen ? 'Close search' : 'Search'),
            icon: Icon(_searchOpen ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                _query = '';
                _searchController.clear();
              });
            },
          ),
          PopupMenuButton<String>(
            onSelected: (_) => _unstarAll(),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'unstar_all',
                child: Text(_tr('Unstar all')),
              ),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _store,
        builder: (context, child) {
          final messages = _messages.where((message) {
            return _query.isEmpty ||
                _messageLabel(message).toLowerCase().contains(_query) ||
                message.senderName.toLowerCase().contains(_query) ||
                (message.fileName ?? '').toLowerCase().contains(_query);
          }).toList();

          if (messages.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _query.isEmpty ? Icons.star_border : Icons.search,
                    size: 70,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _tr(
                      _query.isEmpty
                          ? 'No starred messages'
                          : 'No matching messages',
                    ),
                    style: const TextStyle(fontSize: 17),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            itemCount: messages.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) => _buildItem(messages[index]),
          );
        },
      ),
    );
  }
}
