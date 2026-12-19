import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../chat_block_store.dart';
import '../../../../chat_forward_screen.dart';
import '../../../../chat_reaction_media.dart';
import '../../../../member_chat_contact.dart';
import '../../../../member_chat_screen.dart';
import '../../../../mock_chat_store.dart';
import '../../../../translations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/app_models.dart';

enum _ChatMediaType { emoji, sticker, gif }

class _ChatMediaSelection {
  final _ChatMediaType type;
  final String emoji;

  const _ChatMediaSelection(this.type, this.emoji);
}

class AdminChatForwardTarget {
  final String name;
  final MemberChatContact contact;
  final int groupId;
  final String? conversationIdOverride;

  const AdminChatForwardTarget({
    required this.name,
    required this.contact,
    required this.groupId,
    this.conversationIdOverride,
  });
}

class AdminChatConversationScreen extends ConsumerStatefulWidget {
  final int adminId;
  final int chatGroupId;
  final String adminName;
  final MemberChatContact contact;
  final String? conversationIdOverride;
  final GroupModel? group;
  final MemberModel? member;
  final List<MemberModel> groupMembers;
  final List<AdminChatForwardTarget> forwardTargets;

  const AdminChatConversationScreen({
    super.key,
    required this.adminId,
    required this.chatGroupId,
    required this.adminName,
    required this.contact,
    this.conversationIdOverride,
    this.group,
    this.member,
    this.groupMembers = const [],
    this.forwardTargets = const [],
  });

  @override
  ConsumerState<AdminChatConversationScreen> createState() =>
      _AdminChatConversationScreenState();
}

class _AdminChatConversationScreenState
    extends ConsumerState<AdminChatConversationScreen> {
  static final Set<String> _lockedConversationKeys = {};
  static final Map<String, String> _chatThemeByConversation = {};
  static final Set<String> _pinnedMessageKeys = {};
  static final Set<String> _starredMessageKeys = {};

  final _messageController = TextEditingController();
  final _searchController = TextEditingController();
  final _activeSearchMessageKey = GlobalKey();
  bool _isSearchingMessages = false;
  int _currentSearchIndex = 0;
  final _scrollController = ScrollController();
  final _conversationMenuButtonKey = GlobalKey();
  final _store = MockChatStore.instance;
  AudioRecorder? _recorder;
  final List<int> _recordedPcm = [];
  late final String _conversationId;
  StreamSubscription<Uint8List>? _recordingSubscription;
  Completer<void>? _recordingFinished;
  bool _pickingAttachment = false;
  bool _isRecordingVoice = false;
  final Set<String> _selectedMessageIds = {};
  MemberChatMessage? _replyingToMessage;

  bool get _hasSelectedMessages => _selectedMessageIds.isNotEmpty;

  void _toggleMessageSelection(MemberChatMessage message) {
    setState(() {
      if (!_selectedMessageIds.add(message.id)) {
        _selectedMessageIds.remove(message.id);
      }
    });
  }

  void _clearMessageSelection() {
    setState(_selectedMessageIds.clear);
  }

  List<MemberChatMessage> get _selectedMessages => _messages
      .where((message) => _selectedMessageIds.contains(message.id))
      .toList();
  String _activeLanguage = 'en';
  Timer? _dateRolloverTimer;

  AudioRecorder get _voiceRecorder => _recorder ??= AudioRecorder();

  @override
  void initState() {
    super.initState();
    _conversationId =
        widget.conversationIdOverride ??
        _store.conversationKey(
          memberId: widget.adminId,
          contactId: widget.contact.id,
        );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _store.markConversationRead(
        groupId: widget.chatGroupId,
        conversationId: _conversationId,
        readerId: widget.adminId,
      );
    });
    if (_conversationId.startsWith('fb:')) {
      _store.openFbChat(_conversationId);
    }
    _scheduleDateRollover();
    _scrollToLatest();
  }

  @override
  void dispose() {
    if (_conversationId.startsWith('fb:')) {
      _store.closeFbChat(_conversationId);
    }
    _messageController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _dateRolloverTimer?.cancel();
    if (_recorder != null) unawaited(_releaseVoiceRecorder());
    super.dispose();
  }

  Future<void> _releaseVoiceRecorder() async {
    if (_isRecordingVoice) await _voiceRecorder.cancel();
    await _recordingSubscription?.cancel();
    await _voiceRecorder.dispose();
  }

  void _scheduleDateRollover() {
    final now = DateTime.now();
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    _dateRolloverTimer = Timer(nextDay.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleDateRollover();
    });
  }

  String _text(String english, String tamil, String sinhala) {
    switch (_activeLanguage) {
      case 'ta':
        return tamil;
      case 'si':
        return sinhala;
      default:
        return english;
    }
  }

  String _translateMemberChat(String value) => adminUiText(
    _activeLanguage,
    english: value,
    tamil: tamilTexts[value] ?? value,
    sinhala: sinhalaTexts[value] ?? value,
  );

  Future<int?> _forwardSelectedMessages(
    List<MemberChatMessage> messages,
  ) async {
    final visibleMessages = _messages
        .where((message) => !message.isDeleted)
        .map((message) => message.id)
        .toSet();
    final messageIds = messages.map((message) => message.id).toSet();
    if (messages.isEmpty ||
        messageIds.length != messages.length ||
        !visibleMessages.containsAll(messageIds)) {
      return 0;
    }

    final targets = <String, AdminChatForwardTarget>{};
    for (final target in widget.forwardTargets) {
      final conversationId =
          target.conversationIdOverride ??
          _store.conversationKey(
            memberId: widget.adminId,
            contactId: target.contact.id,
          );
      if (target.groupId == widget.chatGroupId &&
          conversationId == _conversationId) {
        continue;
      }
      final key = '${target.groupId}:$conversationId';
      targets.putIfAbsent(key, () => target);
    }
    if (targets.isEmpty) {
      _showMessage(
        _text(
          'No other chats are available to forward to',
          'முன்னனுப்ப வேறு அரட்டைகள் இல்லை',
          'යොමු කිරීමට වෙනත් කතාබස් නොමැත',
        ),
      );
      return null;
    }

    final targetContacts = <String, MemberChatContact>{};
    for (final entry in targets.entries) {
      targetContacts[entry.key] = MemberChatContact(
        id: entry.key,
        name: entry.value.name,
        type: entry.value.contact.type,
        photoBase64: entry.value.contact.photoBase64,
      );
    }
    final selectedIds = await Navigator.of(context).push<Set<String>>(
      MaterialPageRoute<Set<String>>(
        builder: (_) => ChatForwardScreen(
          contacts: targetContacts.values.toList(),
          messageCount: messages.length,
          translate: _translateMemberChat,
        ),
      ),
    );
    if (!mounted || selectedIds == null || selectedIds.isEmpty) return null;

    var forwardedCount = 0;
    for (final selectedId in selectedIds) {
      final target = targets[selectedId];
      if (target == null) return 0;
      if (await ChatBlockStore.isBlocked(
        memberId: widget.adminId,
        contactId: target.contact.id,
      )) {
        _showMessage(
          _text(
            'Cannot forward messages to blocked contacts',
            'தடுக்கப்பட்ட தொடர்புகளுக்கு செய்திகளை முன்னனுப்ப முடியாது',
            'අවහිර කළ සම්බන්ධතා වෙත පණිවිඩ යොමු කළ නොහැක',
          ),
        );
        return 0;
      }
      if (!mounted) return null;

      final conversationId =
          target.conversationIdOverride ??
          _store.conversationKey(
            memberId: widget.adminId,
            contactId: target.contact.id,
          );
      if (target.groupId == widget.chatGroupId) {
        forwardedCount += _store.forwardMessages(
          memberId: widget.adminId,
          memberName: widget.adminName,
          groupId: widget.chatGroupId,
          sourceConversationId: _conversationId,
          messageIds: messageIds,
          targetConversationIds: {conversationId},
        );
        continue;
      }

      for (final message in messages) {
        if (message.type == ChatMessageType.text) {
          _store.sendText(
            groupId: target.groupId,
            senderId: widget.adminId,
            senderName: widget.adminName,
            conversationId: conversationId,
            text: message.content,
          );
          forwardedCount++;
        } else {
          final bytes = message.attachmentBytes;
          final fileName = message.fileName;
          if (bytes == null || bytes.isEmpty || fileName == null) return 0;
          _store.sendAttachment(
            groupId: target.groupId,
            senderId: widget.adminId,
            senderName: widget.adminName,
            conversationId: conversationId,
            fileName: fileName,
            bytes: bytes,
            type: message.type,
          );
          forwardedCount++;
        }
      }
    }
    return forwardedCount;
  }

  List<MemberChatMessage> get _messages => _store.messagesFor(
    groupId: widget.chatGroupId,
    conversationId: _conversationId,
    viewerId: widget.adminId,
  );

  String get _conversationStateKey => '${widget.chatGroupId}:$_conversationId';

  bool get _isConversationLocked =>
      _lockedConversationKeys.contains(_conversationStateKey);

  String get _selectedChatTheme =>
      _chatThemeByConversation[_conversationStateKey] ?? 'default';

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    _store.sendText(
      groupId: widget.chatGroupId,
      senderId: widget.adminId,
      senderName: widget.adminName,
      conversationId: _conversationId,
      text: text,
      deliveryStatus: _dummyDeliveryStatus,
      replyToMessageId: _replyingToMessage?.id,
    );
    _replyingToMessage = null;
    _messageController.clear();
    setState(() {});
    _scrollToLatest();
  }

  bool get _dummyRecipientOnline {
    final id = widget.member?.id;
    return id == 'm_01' || id == 'm_03';
  }

  bool get _dummyRecipientRead => widget.member?.id == 'm_01';

  ChatDeliveryStatus get _dummyDeliveryStatus {
    if (!_dummyRecipientOnline) return ChatDeliveryStatus.sent;
    return _dummyRecipientRead
        ? ChatDeliveryStatus.read
        : ChatDeliveryStatus.delivered;
  }

  String get _dummyPresenceLabel => _dummyRecipientOnline
      ? _text(
          'Online (demo)',
          'Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®Â¯Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿Ã Â®Â²Ã Â¯Â (Ã Â®Â®Ã Â®Â¾Ã Â®Â¤Ã Â®Â¿Ã Â®Â°Ã Â®Â¿)',
          'Ã Â¶Â¸Ã Â·ÂÃ Â¶Â»Ã Â·Å Ã Â¶Å“Ã Â¶Å“Ã Â¶Â­Ã Â¶ÂºÃ Â·â€™ (Ã Â¶â€ Ã Â¶Â¯Ã Â¶Â»Ã Â·Å Ã Â·Â)',
        )
      : _text(
          'Offline (demo)',
          'Ã Â®â€ Ã Â®Æ’Ã Â®ÂªÃ Â¯ÂÃ Â®Â²Ã Â¯Ë†Ã Â®Â©Ã Â¯Â (Ã Â®Â®Ã Â®Â¾Ã Â®Â¤Ã Â®Â¿Ã Â®Â°Ã Â®Â¿)',
          'Ã Â¶Â±Ã Â·Å“Ã Â¶Â¶Ã Â·ÂÃ Â¶Â³Ã Â·â€™ (Ã Â¶â€ Ã Â¶Â¯Ã Â¶Â»Ã Â·Å Ã Â·Â)',
        );

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _handleConversationMenuSelection(String selection) {
    switch (selection) {
      case 'contact':
        _showContactInformation();
      case 'search':
        _openConversationSearch();
      case 'shared':
        unawaited(_showSharedItems());
      case 'more':
        unawaited(_showMoreActions());
    }
  }

  List<MemberChatMessage> get _searchMatches {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return [];
    return _messages.where((message) {
      final searchable =
          '${message.senderName} ${message.content} ${message.fileName ?? ''}'
              .toLowerCase();
      return searchable.contains(query);
    }).toList();
  }

  void _openConversationSearch() {
    _searchController.clear();
    setState(() {
      _isSearchingMessages = true;
      _currentSearchIndex = 0;
    });
  }

  void _closeConversationSearch() {
    setState(() {
      _isSearchingMessages = false;
      _currentSearchIndex = 0;
    });
    _searchController.clear();
  }

  void _onConversationSearchChanged(String value) {
    setState(() => _currentSearchIndex = 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToActiveSearchMatch();
    });
  }

  void _moveSearchMatch(int direction) {
    final matches = _searchMatches;
    if (matches.isEmpty) return;
    setState(() {
      _currentSearchIndex =
          (_currentSearchIndex + direction + matches.length) % matches.length;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToActiveSearchMatch();
    });
  }

  bool _isCurrentSearchMatch(MemberChatMessage message) {
    final matches = _searchMatches;
    return _isSearchingMessages &&
        matches.isNotEmpty &&
        identical(matches[_currentSearchIndex], message);
  }

  void _scrollToActiveSearchMatch() {
    final targetContext = _activeSearchMessageKey.currentContext;
    if (targetContext == null) return;
    Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      alignment: 0.5,
    );
  }

  Widget _buildConversationSearchField() {
    return TextField(
      controller: _searchController,
      autofocus: true,
      onChanged: _onConversationSearchChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: _text(
          'Search this conversation',
          'à®šà¯†à®¯à¯à®¤à®¿à®•à®³à¯ˆà®¤à¯ à®¤à¯‡à®Ÿà¯à®™à¯à®•à®³à¯',
          'à¶´à¶«à·’à·€à·’à¶© à·ƒà·œà¶ºà¶±à·Šà¶±',
        ),
        border: InputBorder.none,
        prefixIcon: const Icon(Icons.search),
      ),
    );
  }

  List<Widget> _buildConversationSearchActions() {
    final matches = _searchMatches;
    final count = matches.isEmpty ? 0 : _currentSearchIndex + 1;
    return [
      Center(
        child: Text(
          '$count/${matches.length}',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 13,
          ),
        ),
      ),
      IconButton(
        tooltip: _text(
          'Previous match',
          'à®®à¯à®¨à¯à®¤à¯ˆà®¯ à®®à¯à®Ÿà®¿à®µà¯',
          'à¶´à·™à¶» à¶´à·Šâ€à¶»à¶­à·’à¶µà¶½à¶º',
        ),
        icon: const Icon(Icons.keyboard_arrow_up),
        onPressed: matches.isEmpty ? null : () => _moveSearchMatch(-1),
      ),
      IconButton(
        tooltip: _text(
          'Next match',
          'à®…à®Ÿà¯à®¤à¯à®¤ à®®à¯à®Ÿà®¿à®µà¯',
          'à¶Šà·…à¶Ÿ à¶´à·Šâ€à¶»à¶­à·’à¶µà¶½à¶º',
        ),
        icon: const Icon(Icons.keyboard_arrow_down),
        onPressed: matches.isEmpty ? null : () => _moveSearchMatch(1),
      ),
      TextButton.icon(
        icon: const Icon(Icons.close),
        label: Text(
          _text(
            'Close',
            'à®¤à¯‡à®Ÿà®²à¯ˆ à®®à¯‚à®Ÿà¯',
            'à·ƒà·™à·€à·“à¶¸ à·€à·ƒà¶±à·Šà¶±',
          ),
        ),
        onPressed: _closeConversationSearch,
      ),
    ];
  }

  Future<void> _showSharedItems() async {
    final media = _messages
        .where(
          (message) =>
              message.type == ChatMessageType.image ||
              message.type == ChatMessageType.voice,
        )
        .toList();
    final documents = _messages
        .where((message) => message.type == ChatMessageType.document)
        .toList();
    final links = <String>{};
    final linkPattern = RegExp(r'https?://[^\s]+');
    for (final message in _messages) {
      for (final match in linkPattern.allMatches(message.content)) {
        final link = match.group(0)!.replaceAll(RegExp(r'[),.;!?]+$'), '');
        if (link.isNotEmpty) links.add(link);
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => DefaultTabController(
        length: 3,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: Column(
            children: [
              TabBar(
                tabs: [
                  Tab(
                    text: _text(
                      'Media',
                      'Ã Â®Å Ã Â®Å¸Ã Â®â€¢Ã Â®Â®Ã Â¯Â',
                      'Ã Â¶Â¸Ã Â·ÂÃ Â¶Â°Ã Â·Å Ã¢â‚¬ÂÃ Â¶Âº',
                    ),
                  ),
                  Tab(
                    text: _text(
                      'Links',
                      'Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â',
                      'Ã Â·Æ’Ã Â¶Â¶Ã Â·ÂÃ Â¶Â³Ã Â·â€™',
                    ),
                  ),
                  Tab(
                    text: _text(
                      'Docs',
                      'Ã Â®â€ Ã Â®ÂµÃ Â®Â£Ã Â®â„¢Ã Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â',
                      'Ã Â¶Â½Ã Â·Å¡Ã Â¶â€ºÃ Â¶Â±',
                    ),
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    media.isEmpty
                        ? _sharedItemsEmpty()
                        : ListView.builder(
                            itemCount: media.length,
                            itemBuilder: (context, index) {
                              final message = media[index];
                              final isImage =
                                  message.type == ChatMessageType.image;
                              return ListTile(
                                leading:
                                    isImage && message.attachmentBytes != null
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: Image.memory(
                                          message.attachmentBytes!,
                                          width: 48,
                                          height: 48,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.broken_image_outlined,
                                          ),
                                        ),
                                      )
                                    : const Icon(Icons.multitrack_audio),
                                title: Text(
                                  message.fileName ?? message.content,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  isImage
                                      ? _text(
                                          'Image',
                                          'Ã Â®ÂªÃ Â®Å¸Ã Â®Â®Ã Â¯Â',
                                          'Ã Â¶Â»Ã Â·â€“Ã Â¶Â´Ã Â¶Âº',
                                        )
                                      : _text(
                                          'Voice message',
                                          'Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â®Â²Ã Â¯Â Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿',
                                          'Ã Â·â€žÃ Â¶Â¬ Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â©Ã Â¶Âº',
                                        ),
                                ),
                                onTap: isImage
                                    ? () => _previewImage(message)
                                    : () => showDialog<void>(
                                        context: context,
                                        builder: (dialogContext) => AlertDialog(
                                          content: _buildAttachment(message),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialogContext),
                                              child: Text(
                                                _text(
                                                  'Close',
                                                  'Ã Â®Â®Ã Â¯â€šÃ Â®Å¸Ã Â¯Â',
                                                  'Ã Â·â‚¬Ã Â·Æ’Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                              );
                            },
                          ),
                    links.isEmpty
                        ? _sharedItemsEmpty()
                        : ListView(
                            children: [
                              for (final link in links)
                                ListTile(
                                  leading: const Icon(Icons.link),
                                  title: Text(
                                    link,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: const Icon(Icons.open_in_new),
                                  onTap: () => _openSharedLink(link),
                                ),
                            ],
                          ),
                    documents.isEmpty
                        ? _sharedItemsEmpty()
                        : ListView.builder(
                            itemCount: documents.length,
                            itemBuilder: (context, index) {
                              final message = documents[index];
                              return ListTile(
                                leading: const Icon(Icons.description_outlined),
                                title: Text(
                                  message.fileName ?? message.content,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(message.senderName),
                                trailing: IconButton(
                                  tooltip: _text(
                                    'Download',
                                    'Ã Â®ÂªÃ Â®Â¤Ã Â®Â¿Ã Â®ÂµÃ Â®Â¿Ã Â®Â±Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â¯Â',
                                    'Ã Â¶Â¶Ã Â·ÂÃ Â¶Å“Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                                  ),
                                  icon: const Icon(Icons.download_outlined),
                                  onPressed: () => _downloadAttachment(message),
                                ),
                              );
                            },
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sharedItemsEmpty() => Center(
    child: Text(
      _text(
        'Nothing shared yet',
        'Ã Â®â€¡Ã Â®Â©Ã Â¯ÂÃ Â®Â©Ã Â¯ÂÃ Â®Â®Ã Â¯Â Ã Â®Å½Ã Â®Â¤Ã Â¯ÂÃ Â®ÂµÃ Â¯ÂÃ Â®Â®Ã Â¯Â Ã Â®ÂªÃ Â®â€¢Ã Â®Â¿Ã Â®Â°Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†',
        'Ã Â¶Â­Ã Â·â‚¬Ã Â¶Â¸ Ã Â¶Å¡Ã Â·â€™Ã Â·Æ’Ã Â·â€™Ã Â·â‚¬Ã Â¶Å¡Ã Â·Å  Ã Â¶Â¶Ã Â·â„¢Ã Â¶Â¯Ã Â·ÂÃ Â¶Å“Ã Â·â„¢Ã Â¶Â± Ã Â¶Â±Ã Â·ÂÃ Â¶Â­',
      ),
    ),
  );

  Future<void> _openSharedLink(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      _showMessage(
        _text(
          'This link is invalid',
          'Ã Â®â€¡Ã Â®Â¨Ã Â¯ÂÃ Â®Â¤ Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â Ã Â®Â¤Ã Â®ÂµÃ Â®Â±Ã Â®Â¾Ã Â®Â©Ã Â®Â¤Ã Â¯Â',
          'Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â¸ Ã Â·Æ’Ã Â¶Â¶Ã Â·ÂÃ Â¶Â³Ã Â·â€™Ã Â¶Âº Ã Â·â‚¬Ã Â¶Â½Ã Â¶â€šÃ Â¶Å“Ã Â·â€ Ã Â¶Â±Ã Â·Å“Ã Â·â‚¬Ã Â·Å¡',
        ),
      );
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        _showMessage(
          _text(
            'Could not open this link',
            'Ã Â®â€¡Ã Â®Â¨Ã Â¯ÂÃ Â®Â¤ Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Ë†Ã Â®Â¤Ã Â¯Â Ã Â®Â¤Ã Â®Â¿Ã Â®Â±Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†',
            'Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â¸ Ã Â·Æ’Ã Â¶Â¶Ã Â·ÂÃ Â¶Â³Ã Â·â€™Ã Â¶Âº Ã Â·â‚¬Ã Â·â€™Ã Â·â‚¬Ã Â·ËœÃ Â¶Â­ Ã Â¶Å¡Ã Â·â€¦ Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡Ã Â·â€™ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº',
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          '${_text('Could not open this link', 'Ã Â®â€¡Ã Â®Â¨Ã Â¯ÂÃ Â®Â¤ Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Ë†Ã Â®Â¤Ã Â¯Â Ã Â®Â¤Ã Â®Â¿Ã Â®Â±Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†', 'Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â¸ Ã Â·Æ’Ã Â¶Â¶Ã Â·ÂÃ Â¶Â³Ã Â·â€™Ã Â¶Âº Ã Â·â‚¬Ã Â·â€™Ã Â·â‚¬Ã Â·ËœÃ Â¶Â­ Ã Â¶Å¡Ã Â·â€¦ Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡Ã Â·â€™ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº')}: $error',
        );
      }
    }
  }

  Future<void> _showMoreActions() async {
    final buttonContext = _conversationMenuButtonKey.currentContext;
    final buttonObject = buttonContext?.findRenderObject();
    final overlayObject = Overlay.of(context).context.findRenderObject();
    if (buttonObject is! RenderBox || overlayObject is! RenderBox) {
      _showMessage(
        _text(
          'Could not open the More menu',
          'Ã Â®Â®Ã Â¯â€¡Ã Â®Â²Ã Â¯ÂÃ Â®Â®Ã Â¯Â Ã Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â¯Ë†Ã Â®Â¤Ã Â¯Â Ã Â®Â¤Ã Â®Â¿Ã Â®Â±Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†',
          'Ã Â¶Â­Ã Â·â‚¬Ã Â¶Â­Ã Â·Å  Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â±Ã Â·â€Ã Â·â‚¬ Ã Â·â‚¬Ã Â·â€™Ã Â·â‚¬Ã Â·ËœÃ Â¶Â­ Ã Â¶Å¡Ã Â·â€¦ Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡Ã Â·â€™ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº',
        ),
      );
      return;
    }

    final topLeft = buttonObject.localToGlobal(
      Offset.zero,
      ancestor: overlayObject,
    );
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        topLeft & buttonObject.size,
        Offset.zero & overlayObject.size,
      ),
      items: [
        PopupMenuItem(
          value: 'theme',
          child: Row(
            children: [
              const Icon(Icons.palette_outlined),
              const SizedBox(width: 12),
              Text(
                _text(
                  'Chat Theme',
                  'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë† Ã Â®Â¤Ã Â¯â‚¬Ã Â®Â®Ã Â¯Â',
                  'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·Æ’Ã Â·Å  Ã Â¶Â­Ã Â·Å¡Ã Â¶Â¸Ã Â·ÂÃ Â·â‚¬',
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'lock',
          child: Row(
            children: [
              Icon(
                _isConversationLocked
                    ? Icons.lock_open_outlined
                    : Icons.lock_outline,
              ),
              const SizedBox(width: 12),
              Text(
                _isConversationLocked
                    ? _text(
                        'Unlock Chat',
                        'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë†Ã Â®Â¯Ã Â¯Ë†Ã Â®Â¤Ã Â¯Â Ã Â®Â¤Ã Â®Â¿Ã Â®Â±',
                        'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â¶â€¦Ã Â¶Å“Ã Â·â€Ã Â·â€¦Ã Â·â€ Ã Â·â€žÃ Â¶Â»Ã Â·â€™Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                      )
                    : _text(
                        'Lock Chat',
                        'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë†Ã Â®Â¯Ã Â¯Ë†Ã Â®ÂªÃ Â¯Â Ã Â®ÂªÃ Â¯â€šÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Â',
                        'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â¶â€¦Ã Â¶Å“Ã Â·â€Ã Â·â€¦Ã Â·â€ Ã Â¶Â¯Ã Â¶Â¸Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                      ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'clear',
          child: Row(
            children: [
              const Icon(Icons.delete_outline),
              const SizedBox(width: 12),
              Text(
                _text(
                  'Clear Chat',
                  'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë†Ã Â®Â¯Ã Â¯Ë† Ã Â®â€¦Ã Â®Â´Ã Â®Â¿',
                  'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â·â€žÃ Â·â€™Ã Â·Æ’Ã Â·Å  Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'export',
          child: Row(
            children: [
              const Icon(Icons.ios_share_outlined),
              const SizedBox(width: 12),
              Text(
                _text(
                  'Export Chat',
                  'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë†Ã Â®Â¯Ã Â¯Ë† Ã Â®ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â®Ã Â®Â¤Ã Â®Â¿ Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯Â',
                  'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â¶â€¦Ã Â¶Â´Ã Â¶Â±Ã Â¶ÂºÃ Â¶Â±Ã Â¶Âº Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!mounted || action == null) return;
    switch (action) {
      case 'theme':
        await _showChatThemePicker();
      case 'lock':
        _toggleConversationLock();
      case 'clear':
        await _confirmClearConversation();
      case 'export':
        await _exportConversation();
    }
  }

  void _toggleConversationLock() {
    final locked = !_isConversationLocked;
    setState(() {
      if (locked) {
        _lockedConversationKeys.add(_conversationStateKey);
      } else {
        _lockedConversationKeys.remove(_conversationStateKey);
      }
    });
    _showMessage(
      locked
          ? _text(
              'Chat locked on this device (demo)',
              'Ã Â®â€¡Ã Â®Â¨Ã Â¯ÂÃ Â®Â¤ Ã Â®Å¡Ã Â®Â¾Ã Â®Â¤Ã Â®Â©Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿Ã Â®Â²Ã Â¯Â Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë† Ã Â®ÂªÃ Â¯â€šÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â (Ã Â®Â®Ã Â®Â¾Ã Â®Â¤Ã Â®Â¿Ã Â®Â°Ã Â®Â¿)',
              'Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â¸ Ã Â¶â€¹Ã Â¶Â´Ã Â·ÂÃ Â¶â€šÃ Â¶Å“Ã Â¶ÂºÃ Â·Å¡ Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â¶â€¦Ã Â¶Å“Ã Â·â€Ã Â·â€¦Ã Â·â€ Ã Â¶Â¯Ã Â¶Â¸Ã Â¶Â± Ã Â¶Â½Ã Â¶Â¯Ã Â·â€œ (Ã Â¶â€ Ã Â¶Â¯Ã Â¶Â»Ã Â·Å Ã Â·Â)',
            )
          : _text(
              'Chat unlocked',
              'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë† Ã Â®Â¤Ã Â®Â¿Ã Â®Â±Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â',
              'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â¶â€¦Ã Â¶Å“Ã Â·â€Ã Â·â€¦Ã Â·â€ Ã Â·â€žÃ Â¶Â»Ã Â·â€™Ã Â¶Â± Ã Â¶Â½Ã Â¶Â¯Ã Â·â€œ',
            ),
    );
  }

  Future<void> _showChatThemePicker() async {
    const themes = <String, (String, Color)>{
      'default': ('Default', AppColors.accent),
      'blue': ('Blue', Color(0xFF3478F6)),
      'purple': ('Purple', Color(0xFF7556D9)),
      'green': ('Green', Color(0xFF218C65)),
      'orange': ('Orange', Color(0xFFD97706)),
    };
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _text(
            'Chat Theme',
            'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë† Ã Â®Â¤Ã Â¯â‚¬Ã Â®Â®Ã Â¯Â',
            'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·Æ’Ã Â·Å  Ã Â¶Â­Ã Â·Å¡Ã Â¶Â¸Ã Â·ÂÃ Â·â‚¬',
          ),
        ),
        content: RadioGroup<String>(
          groupValue: _selectedChatTheme,
          onChanged: (value) {
            if (value != null) Navigator.pop(dialogContext, value);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in themes.entries)
                RadioListTile<String>(
                  value: entry.key,
                  title: Text(entry.value.$1),
                  secondary: CircleAvatar(
                    radius: 12,
                    backgroundColor: entry.value.$2,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              _text(
                'Close',
                'Ã Â®Â®Ã Â¯â€šÃ Â®Å¸Ã Â¯Â',
                'Ã Â·â‚¬Ã Â·Æ’Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => _chatThemeByConversation[_conversationStateKey] = selected);
  }

  Future<void> _confirmClearConversation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _text(
            'Clear Chat?',
            'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë†Ã Â®Â¯Ã Â¯Ë† Ã Â®â€¦Ã Â®Â´Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂµÃ Â®Â¾?',
            'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â·â€žÃ Â·â€™Ã Â·Æ’Ã Â·Å  Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±Ã Â¶Â¯?',
          ),
        ),
        content: Text(
          _text(
            'This removes messages only from this conversation.',
            'Ã Â®â€¡Ã Â®Â¨Ã Â¯ÂÃ Â®Â¤ Ã Â®â€°Ã Â®Â°Ã Â¯Ë†Ã Â®Â¯Ã Â®Â¾Ã Â®Å¸Ã Â®Â²Ã Â®Â¿Ã Â®Â²Ã Â¯Â Ã Â®â€°Ã Â®Â³Ã Â¯ÂÃ Â®Â³ Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿Ã Â®â€¢Ã Â®Â³Ã Â¯Ë† Ã Â®Â®Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯ÂÃ Â®Â®Ã Â¯Â Ã Â®â€¡Ã Â®Â¤Ã Â¯Â Ã Â®Â¨Ã Â¯â‚¬Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â¯ÂÃ Â®Â®Ã Â¯Â.',
            'Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â¸ Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€žÃ Â·Å¡ Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â© Ã Â¶Â´Ã Â¶Â¸Ã Â¶Â«Ã Â¶Å¡Ã Â·Å  Ã Â¶â€°Ã Â·â‚¬Ã Â¶Â­Ã Â·Å  Ã Â·â‚¬Ã Â·Å¡.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              _text(
                'Cancel',
                'Ã Â®Â°Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â¯Â Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯Â',
                'Ã Â¶â€¦Ã Â·â‚¬Ã Â¶Â½Ã Â¶â€šÃ Â¶Å“Ã Â·â€ Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              _text(
                'Clear',
                'Ã Â®â€¦Ã Â®Â´Ã Â®Â¿',
                'Ã Â·â€žÃ Â·â€™Ã Â·Æ’Ã Â·Å  Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    _store.clearChat(
      memberId: widget.adminId,
      groupId: widget.chatGroupId,
      conversationId: _conversationId,
    );
    _showMessage(
      _text(
        'Conversation cleared',
        'Ã Â®â€°Ã Â®Â°Ã Â¯Ë†Ã Â®Â¯Ã Â®Â¾Ã Â®Å¸Ã Â®Â²Ã Â¯Â Ã Â®â€¦Ã Â®Â´Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â',
        'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â·â€žÃ Â·â€™Ã Â·Æ’Ã Â·Å  Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â± Ã Â¶Â½Ã Â¶Â¯Ã Â·â€œ',
      ),
    );
  }

  Future<void> _exportConversation() async {
    final dateFormat = DateFormat('yyyy-MM-dd HH:mm', _dateLocale);
    final lines = <String>[
      '${_text('Conversation', 'Ã Â®â€°Ã Â®Â°Ã Â¯Ë†Ã Â®Â¯Ã Â®Â¾Ã Â®Å¸Ã Â®Â²Ã Â¯Â', 'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž')}: ${widget.contact.name}',
      '${_text('Exported', 'Ã Â®ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â®Ã Â®Â¤Ã Â®Â¿ Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¯Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â', 'Ã Â¶â€¦Ã Â¶Â´Ã Â¶Â±Ã Â¶ÂºÃ Â¶Â±Ã Â¶Âº Ã Â¶Å¡Ã Â·â€¦Ã Â·Å¡')}: ${dateFormat.format(DateTime.now())}',
      '',
    ];
    for (final message in _messages) {
      final body = switch (message.type) {
        ChatMessageType.text => message.content,
        ChatMessageType.voice =>
          '[${_text('Voice message', 'Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â®Â²Ã Â¯Â Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿', 'Ã Â·â€žÃ Â¶Â¬ Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â©Ã Â¶Âº')}: ${message.fileName ?? message.content}]',
        ChatMessageType.image =>
          '[${_text('Image', 'Ã Â®ÂªÃ Â®Å¸Ã Â®Â®Ã Â¯Â', 'Ã Â¶Â»Ã Â·â€“Ã Â¶Â´Ã Â¶Âº')}: ${message.fileName ?? message.content}]',
        ChatMessageType.document =>
          '[${_text('Document', 'Ã Â®â€ Ã Â®ÂµÃ Â®Â£Ã Â®Â®Ã Â¯Â', 'Ã Â¶Â½Ã Â·Å¡Ã Â¶â€ºÃ Â¶Â±Ã Â¶Âº')}: ${message.fileName ?? message.content}]',
      };
      lines.add(
        '[${dateFormat.format(message.sentAt)}] ${message.senderName}: $body',
      );
    }
    final safeName = widget.contact.name
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    try {
      await FilePicker.saveFile(
        fileName: 'chat_${safeName.isEmpty ? 'conversation' : safeName}.txt',
        bytes: Uint8List.fromList(utf8.encode(lines.join('\n'))),
        dialogTitle: _text(
          'Export conversation',
          'Ã Â®â€°Ã Â®Â°Ã Â¯Ë†Ã Â®Â¯Ã Â®Â¾Ã Â®Å¸Ã Â®Â²Ã Â¯Ë† Ã Â®ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â®Ã Â®Â¤Ã Â®Â¿ Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯Â',
          'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â¶â€¦Ã Â¶Â´Ã Â¶Â±Ã Â¶ÂºÃ Â¶Â±Ã Â¶Âº Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
        ),
      );
    } catch (error) {
      if (mounted) {
        _showMessage(
          '${_text('Could not export chat', 'Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë†Ã Â®Â¯Ã Â¯Ë† Ã Â®ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â®Ã Â®Â¤Ã Â®Â¿ Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¯ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†', 'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â¶â€¦Ã Â¶Â´Ã Â¶Â±Ã Â¶ÂºÃ Â¶Â±Ã Â¶Âº Ã Â¶Å¡Ã Â·â€¦ Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡Ã Â·â€™ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº')}: $error',
        );
      }
    }
  }

  Future<void> _toggleVoiceRecording() async {
    if (_isRecordingVoice) {
      await _finishVoiceRecording();
      return;
    }

    try {
      if (!await _voiceRecorder.hasPermission()) {
        _showMessage(
          _text(
            'Microphone permission was denied. Allow microphone access and try again.',
            'Ã Â®Â®Ã Â¯Ë†Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â¯â€¹Ã Â®Æ’Ã Â®ÂªÃ Â¯â€¹Ã Â®Â©Ã Â¯Â Ã Â®â€¦Ã Â®Â©Ã Â¯ÂÃ Â®Â®Ã Â®Â¤Ã Â®Â¿ Ã Â®Â®Ã Â®Â±Ã Â¯ÂÃ Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â. Ã Â®â€¦Ã Â®Â©Ã Â¯ÂÃ Â®Â®Ã Â®Â¤Ã Â®Â¿Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â¯Â Ã Â®Â®Ã Â¯â‚¬Ã Â®Â£Ã Â¯ÂÃ Â®Å¸Ã Â¯ÂÃ Â®Â®Ã Â¯Â Ã Â®Â®Ã Â¯ÂÃ Â®Â¯Ã Â®Â±Ã Â¯ÂÃ Â®Å¡Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂµÃ Â¯ÂÃ Â®Â®Ã Â¯Â.',
            'Ã Â¶Â¸Ã Â¶ÂºÃ Â·â€™Ã Â¶Å¡Ã Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â·â€ Ã Â·ÂÃ Â¶Â± Ã Â¶â€¦Ã Â·â‚¬Ã Â·Æ’Ã Â¶Â»Ã Â¶Âº Ã Â¶Â´Ã Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â¶Â­Ã Â·â€™Ã Â¶Å¡Ã Â·Å Ã Â·â€šÃ Â·Å¡Ã Â¶Â´ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº. Ã Â¶â€¦Ã Â·â‚¬Ã Â·Æ’Ã Â¶Â» Ã Â¶Â½Ã Â¶Â¶Ã Â·ÂÃ Â¶Â¯Ã Â·â€œ Ã Â¶Â±Ã Â·ÂÃ Â·â‚¬Ã Â¶Â­ Ã Â¶â€¹Ã Â¶Â­Ã Â·Å Ã Â·Æ’Ã Â·ÂÃ Â·â€ž Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±.',
          ),
        );
        return;
      }

      _recordedPcm.clear();
      final stream = await _voiceRecorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 44100,
          numChannels: 1,
        ),
      );
      final recordingFinished = Completer<void>();
      _recordingFinished = recordingFinished;
      _recordingSubscription = stream.listen(
        _recordedPcm.addAll,
        onDone: () {
          if (!recordingFinished.isCompleted) recordingFinished.complete();
        },
        onError: (Object error) {
          if (!recordingFinished.isCompleted) recordingFinished.complete();
          if (mounted) {
            setState(() => _isRecordingVoice = false);
            _showMessage(
              '${_text('Voice recording failed', 'Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â®Â²Ã Â¯Â Ã Â®ÂªÃ Â®Â¤Ã Â®Â¿Ã Â®ÂµÃ Â¯Â Ã Â®Â¤Ã Â¯â€¹Ã Â®Â²Ã Â¯ÂÃ Â®ÂµÃ Â®Â¿Ã Â®Â¯Ã Â®Å¸Ã Â¯Ë†Ã Â®Â¨Ã Â¯ÂÃ Â®Â¤Ã Â®Â¤Ã Â¯Â', 'Ã Â·â€žÃ Â¶Â¬ Ã Â¶Â´Ã Â¶Â§Ã Â·â€™Ã Â¶Å“Ã Â¶Â­ Ã Â¶Å¡Ã Â·â€™Ã Â¶Â»Ã Â·â€œÃ Â¶Â¸ Ã Â¶â€¦Ã Â·Æ’Ã Â·ÂÃ Â¶Â»Ã Â·Å Ã Â¶Â®Ã Â¶Å¡Ã Â¶ÂºÃ Â·â€™')}: $error',
            );
          }
        },
      );
      if (mounted) setState(() => _isRecordingVoice = true);
    } catch (error) {
      if (mounted) {
        _showMessage(
          '${_text('Could not access the microphone', 'Ã Â®Â®Ã Â¯Ë†Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â¯â€¹Ã Â®Æ’Ã Â®ÂªÃ Â¯â€¹Ã Â®Â©Ã Â¯Ë† Ã Â®â€¦Ã Â®Â£Ã Â¯ÂÃ Â®â€¢ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†', 'Ã Â¶Â¸Ã Â¶ÂºÃ Â·â€™Ã Â¶Å¡Ã Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â·â€ Ã Â·ÂÃ Â¶Â±Ã Â¶ÂºÃ Â¶Â§ Ã Â¶Â´Ã Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â·â‚¬Ã Â·Å¡Ã Â·Â Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡')}: $error',
        );
      }
    }
  }

  Future<void> _finishVoiceRecording() async {
    try {
      await _voiceRecorder.stop();
      await _recordingFinished?.future.timeout(const Duration(seconds: 2));
      await _recordingSubscription?.cancel();
      _recordingSubscription = null;
      _recordingFinished = null;
      if (!mounted) return;
      setState(() => _isRecordingVoice = false);
      if (_recordedPcm.isEmpty) {
        _showMessage(
          _text(
            'No audio was captured. Check microphone permission and try again.',
            'Ã Â®â€™Ã Â®Â²Ã Â®Â¿ Ã Â®ÂªÃ Â®Â¤Ã Â®Â¿Ã Â®ÂµÃ Â¯Â Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¯Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†. Ã Â®Â®Ã Â¯Ë†Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â¯â€¹Ã Â®Æ’Ã Â®ÂªÃ Â¯â€¹Ã Â®Â©Ã Â¯Â Ã Â®â€¦Ã Â®Â©Ã Â¯ÂÃ Â®Â®Ã Â®Â¤Ã Â®Â¿Ã Â®Â¯Ã Â¯Ë†Ã Â®Å¡Ã Â¯Â Ã Â®Å¡Ã Â®Â°Ã Â®Â¿Ã Â®ÂªÃ Â®Â¾Ã Â®Â°Ã Â¯ÂÃ Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â¯Â Ã Â®Â®Ã Â¯â‚¬Ã Â®Â£Ã Â¯ÂÃ Â®Å¸Ã Â¯ÂÃ Â®Â®Ã Â¯Â Ã Â®Â®Ã Â¯ÂÃ Â®Â¯Ã Â®Â±Ã Â¯ÂÃ Â®Å¡Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂµÃ Â¯ÂÃ Â®Â®Ã Â¯Â.',
            'Ã Â·ÂÃ Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â·â‚¬Ã Â·Å Ã¢â‚¬ÂÃ Â¶Âº Ã Â¶Â´Ã Â¶Â§Ã Â·â€™Ã Â¶Å“Ã Â¶Â­ Ã Â¶Â±Ã Â·Å“Ã Â·â‚¬Ã Â·â€œÃ Â¶Âº. Ã Â¶Â¸Ã Â¶ÂºÃ Â·â€™Ã Â¶Å¡Ã Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â·â€ Ã Â·ÂÃ Â¶Â± Ã Â¶â€¦Ã Â·â‚¬Ã Â·Æ’Ã Â¶Â»Ã Â¶Âº Ã Â¶Â´Ã Â¶Â»Ã Â·â€œÃ Â¶Å¡Ã Â·Å Ã Â·â€šÃ Â·Â Ã Â¶Å¡Ã Â¶Â» Ã Â¶Â±Ã Â·ÂÃ Â·â‚¬Ã Â¶Â­ Ã Â¶â€¹Ã Â¶Â­Ã Â·Å Ã Â·Æ’Ã Â·ÂÃ Â·â€ž Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±.',
          ),
        );
        return;
      }

      final bytes = _encodeWav(Uint8List.fromList(_recordedPcm));
      _store.sendAttachment(
        groupId: widget.chatGroupId,
        senderId: widget.adminId,
        senderName: widget.adminName,
        conversationId: _conversationId,
        fileName: 'voice-message.wav',
        bytes: bytes,
        type: ChatMessageType.voice,
        deliveryStatus: _dummyDeliveryStatus,
      );
      _scrollToLatest();
    } catch (error) {
      if (mounted) {
        setState(() => _isRecordingVoice = false);
        _showMessage(
          '${_text('Could not finish voice recording', 'Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â®Â²Ã Â¯Â Ã Â®ÂªÃ Â®Â¤Ã Â®Â¿Ã Â®ÂµÃ Â¯Ë† Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†', 'Ã Â·â€žÃ Â¶Â¬ Ã Â¶Â´Ã Â¶Â§Ã Â·â€™Ã Â¶Å“Ã Â¶Â­ Ã Â¶Å¡Ã Â·â€™Ã Â¶Â»Ã Â·â€œÃ Â¶Â¸ Ã Â¶â€¦Ã Â·â‚¬Ã Â·Æ’Ã Â¶Â±Ã Â·Å  Ã Â¶Å¡Ã Â·â€¦ Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡')}: $error',
        );
      }
    }
  }

  Uint8List _encodeWav(Uint8List pcm) {
    const channels = 1;
    const sampleRate = 44100;
    const bitsPerSample = 16;
    final header = ByteData(44);
    void writeText(int offset, String value) {
      for (var index = 0; index < value.length; index++) {
        header.setUint8(offset + index, value.codeUnitAt(index));
      }
    }

    writeText(0, 'RIFF');
    header.setUint32(4, pcm.length + 36, Endian.little);
    writeText(8, 'WAVE');
    writeText(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(
      28,
      sampleRate * channels * bitsPerSample ~/ 8,
      Endian.little,
    );
    header.setUint16(32, channels * bitsPerSample ~/ 8, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    writeText(36, 'data');
    header.setUint32(40, pcm.length, Endian.little);
    return (BytesBuilder(copy: false)
          ..add(header.buffer.asUint8List())
          ..add(pcm))
        .takeBytes();
  }

  @override
  Widget build(BuildContext context) {
    _activeLanguage = ref.watch(languageProvider);
    return MemberChatScreen(
      memberId: widget.adminId,
      groupId: widget.chatGroupId,
      memberName: widget.adminName,
      contact: widget.contact,
      conversationIdOverride: _conversationId,
      translate: _translateMemberChat,
      onOpenContactDetails: () async => _showContactInformation(),
      onForwardMessages: _forwardSelectedMessages,
      deliveryStatusProvider: () => _dummyDeliveryStatus,
      isAdmin: true,
    );
  }

  Widget buildLegacyConversationScreen(BuildContext context) {
    _activeLanguage = ref.watch(languageProvider);
    final colors = Theme.of(context).colorScheme;
    final isGroup = widget.contact.type == ChatContactType.group;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        titleSpacing: 0,
        leading: _hasSelectedMessages
            ? IconButton(
                tooltip: 'Clear selection',
                icon: const Icon(Icons.close),
                onPressed: _clearMessageSelection,
              )
            : const BackButton(),
        title: _hasSelectedMessages
            ? Text('${_selectedMessageIds.length} selected')
            : _isSearchingMessages
            ? _buildConversationSearchField()
            : Row(
                children: [
                  GestureDetector(
                    onTap: _showContactInformation,
                    child: _avatar(
                      isGroup: isGroup,
                      name: widget.contact.name,
                      radius: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: _showContactInformation,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.contact.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            isGroup
                                ? _text(
                                    'Group chat',
                                    'Ã Â®â€¢Ã Â¯ÂÃ Â®Â´Ã Â¯Â Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë†',
                                    'Ã Â¶Å¡Ã Â¶Â«Ã Â·Å Ã Â¶Â©Ã Â·ÂÃ Â¶ÂºÃ Â¶Â¸Ã Â·Å  Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž',
                                  )
                                : widget.member == null
                                ? _text(
                                    'Contact',
                                    'Ã Â®Â¤Ã Â¯Å Ã Â®Å¸Ã Â®Â°Ã Â¯ÂÃ Â®ÂªÃ Â¯Â',
                                    'Ã Â·Æ’Ã Â¶Â¸Ã Â·Å Ã Â¶Â¶Ã Â¶Â±Ã Â·Å Ã Â¶Â°Ã Â¶Â­Ã Â·ÂÃ Â·â‚¬',
                                  )
                                : 'Student Ã‚Â· $_dummyPresenceLabel',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
        actions: _hasSelectedMessages
            ? [
                if (_selectedMessages.length == 1)
                  IconButton(
                    tooltip: 'Reply',
                    icon: const Icon(Icons.reply),
                    onPressed: () {
                      final message = _selectedMessages.single;
                      setState(() {
                        _replyingToMessage = message;
                        _selectedMessageIds.clear();
                      });
                    },
                  ),
                IconButton(
                  tooltip: 'Copy',
                  icon: const Icon(Icons.copy),
                  onPressed: _copySelectedMessages,
                ),
                if (_selectedMessages.length == 1)
                  IconButton(
                    tooltip: 'Forward',
                    icon: const Icon(Icons.forward),
                    onPressed: () {
                      final message = _selectedMessages.single;
                      _clearMessageSelection();
                      unawaited(_forwardMessage(message));
                    },
                  ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _deleteSelectedMessages,
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    final selected = _selectedMessages;
                    if (value == 'star') {
                      for (final message in selected) {
                        _toggleMessageStar(message);
                      }
                    } else if (value == 'pin' && selected.length == 1) {
                      _toggleMessagePin(selected.single);
                    }
                    _clearMessageSelection();
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'star', child: Text('Star')),
                    if (_selectedMessages.length == 1)
                      const PopupMenuItem(value: 'pin', child: Text('Pin')),
                  ],
                ),
              ]
            : _isSearchingMessages
            ? _buildConversationSearchActions()
            : [
                IconButton(
                  tooltip: _text(
                    'Video call',
                    'Ã Â®ÂµÃ Â¯â‚¬Ã Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â¯â€¹ Ã Â®â€¦Ã Â®Â´Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â',
                    'Ã Â·â‚¬Ã Â·â€œÃ Â¶Â©Ã Â·â€™Ã Â¶ÂºÃ Â·Â Ã Â¶â€¡Ã Â¶Â¸Ã Â¶Â­Ã Â·â€Ã Â¶Â¸',
                  ),
                  iconSize: 26,
                  icon: const Icon(Icons.videocam_outlined),
                  onPressed: () => _showMessage(
                    _text(
                      'Video calls coming soon',
                      'Ã Â®ÂµÃ Â¯â‚¬Ã Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â¯â€¹ Ã Â®â€¦Ã Â®Â´Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â Ã Â®ÂµÃ Â®Â¿Ã Â®Â°Ã Â¯Ë†Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯Â',
                      'Ã Â·â‚¬Ã Â·â€œÃ Â¶Â©Ã Â·â€™Ã Â¶ÂºÃ Â·Â Ã Â¶â€¡Ã Â¶Â¸Ã Â¶Â­Ã Â·â€Ã Â¶Â¸Ã Â·Å  Ã Â·â€¦Ã Â¶Å¸Ã Â¶Â¯Ã Â·â€œÃ Â¶Â¸',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: _text(
                    'Audio call',
                    'Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â®Â²Ã Â¯Â Ã Â®â€¦Ã Â®Â´Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â',
                    'Ã Â·ÂÃ Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â·â‚¬Ã Â·Å Ã¢â‚¬ÂÃ Â¶Âº Ã Â¶â€¡Ã Â¶Â¸Ã Â¶Â­Ã Â·â€Ã Â¶Â¸',
                  ),
                  iconSize: 24,
                  icon: const Icon(Icons.call_outlined),
                  onPressed: () => _showMessage(
                    _text(
                      'Audio calls coming soon',
                      'Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â®Â²Ã Â¯Â Ã Â®â€¦Ã Â®Â´Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â Ã Â®ÂµÃ Â®Â¿Ã Â®Â°Ã Â¯Ë†Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯Â',
                      'Ã Â·ÂÃ Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â·â‚¬Ã Â·Å Ã¢â‚¬ÂÃ Â¶Âº Ã Â¶â€¡Ã Â¶Â¸Ã Â¶Â­Ã Â·â€Ã Â¶Â¸Ã Â·Å  Ã Â·â€¦Ã Â¶Å¸Ã Â¶Â¯Ã Â·â€œÃ Â¶Â¸',
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  key: _conversationMenuButtonKey,
                  tooltip: _text(
                    'Conversation menu',
                    'Ã Â®â€°Ã Â®Â°Ã Â¯Ë†Ã Â®Â¯Ã Â®Â¾Ã Â®Å¸Ã Â®Â²Ã Â¯Â Ã Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿',
                    'Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·Æ’Ã Â·Å  Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â±Ã Â·â€Ã Â·â‚¬',
                  ),
                  icon: const Icon(Icons.more_vert),
                  onSelected: _handleConversationMenuSelection,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'contact',
                      child: Text(
                        _text(
                          'View Contact',
                          'Ã Â®Â¤Ã Â¯Å Ã Â®Å¸Ã Â®Â°Ã Â¯ÂÃ Â®ÂªÃ Â¯Ë†Ã Â®â€¢Ã Â¯Â Ã Â®â€¢Ã Â®Â¾Ã Â®Â£Ã Â¯ÂÃ Â®â€¢',
                          'Ã Â·Æ’Ã Â¶Â¸Ã Â·Å Ã Â¶Â¶Ã Â¶Â±Ã Â·Å Ã Â¶Â°Ã Â¶Â­Ã Â·ÂÃ Â·â‚¬ Ã Â¶Â¶Ã Â¶Â½Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'search',
                      child: Text(
                        _text(
                          'Search',
                          'Ã Â®Â¤Ã Â¯â€¡Ã Â®Å¸Ã Â¯Â',
                          'Ã Â·Æ’Ã Â·Å“Ã Â¶ÂºÃ Â¶Â±Ã Â·Å Ã Â¶Â±',
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'shared',
                      child: Text(
                        _text(
                          'Media, Links and Docs',
                          'Ã Â®Å Ã Â®Å¸Ã Â®â€¢Ã Â®Â®Ã Â¯Â, Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â Ã Â®Â®Ã Â®Â±Ã Â¯ÂÃ Â®Â±Ã Â¯ÂÃ Â®Â®Ã Â¯Â Ã Â®â€ Ã Â®ÂµÃ Â®Â£Ã Â®â„¢Ã Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â',
                          'Ã Â¶Â¸Ã Â·ÂÃ Â¶Â°Ã Â·Å Ã¢â‚¬ÂÃ Â¶Âº, Ã Â·Æ’Ã Â¶Â¶Ã Â·ÂÃ Â¶Â³Ã Â·â€™ Ã Â·Æ’Ã Â·â€ž Ã Â¶Â½Ã Â·Å¡Ã Â¶â€ºÃ Â¶Â±',
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'more',
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _text(
                                'More',
                                'Ã Â®Â®Ã Â¯â€¡Ã Â®Â²Ã Â¯ÂÃ Â®Â®Ã Â¯Â',
                                'Ã Â¶Â­Ã Â·â‚¬Ã Â¶Â­Ã Â·Å ',
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 20),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: _store,
                builder: (context, child) {
                  final messages = _messages;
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
                            _text(
                              'Start a conversation',
                              'Ã Â®â€°Ã Â®Â°Ã Â¯Ë†Ã Â®Â¯Ã Â®Â¾Ã Â®Å¸Ã Â®Â²Ã Â¯Ë†Ã Â®Â¤Ã Â¯Â Ã Â®Â¤Ã Â¯Å Ã Â®Å¸Ã Â®â„¢Ã Â¯ÂÃ Â®â€¢Ã Â¯ÂÃ Â®â„¢Ã Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â',
                              'Ã Â·Æ’Ã Â¶â€šÃ Â·â‚¬Ã Â·ÂÃ Â¶Â¯Ã Â¶ÂºÃ Â¶Å¡Ã Â·Å  Ã Â¶â€ Ã Â¶Â»Ã Â¶Â¸Ã Â·Å Ã Â¶Â· Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                            ),
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    );
                  }
                  final timeline = <Widget>[];
                  for (var index = 0; index < messages.length; index++) {
                    if (index == 0 ||
                        !_sameCalendarDay(
                          messages[index - 1].sentAt,
                          messages[index].sentAt,
                        )) {
                      timeline.add(_buildDateSeparator(messages[index].sentAt));
                    }
                    timeline.add(_buildMessage(messages[index]));
                  }
                  return ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    children: timeline,
                  );
                },
              ),
            ),
            _buildComposer(),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer() {
    final colors = Theme.of(context).colorScheme;
    const teal = AppColors.accent;

    if (_isConversationLocked) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        color: colors.surface,
        child: Row(
          children: [
            const Icon(Icons.lock_outline, color: AppColors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _text(
                  'Chat locked on this device',
                  'Ã Â®â€¡Ã Â®Â¨Ã Â¯ÂÃ Â®Â¤ Ã Â®Å¡Ã Â®Â¾Ã Â®Â¤Ã Â®Â©Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿Ã Â®Â²Ã Â¯Â Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë† Ã Â®ÂªÃ Â¯â€šÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯ÂÃ Â®Â³Ã Â¯ÂÃ Â®Â³Ã Â®Â¤Ã Â¯Â',
                  'Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â¸ Ã Â¶â€¹Ã Â¶Â´Ã Â·ÂÃ Â¶â€šÃ Â¶Å“Ã Â¶ÂºÃ Â·Å¡ Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·â€ž Ã Â¶â€¦Ã Â¶Å“Ã Â·â€Ã Â·â€¦Ã Â·â€ Ã Â¶Â¯Ã Â¶Â¸Ã Â·Â Ã Â¶â€¡Ã Â¶Â­',
                ),
              ),
            ),
            TextButton(
              onPressed: _toggleConversationLock,
              child: Text(
                _text(
                  'Unlock',
                  'Ã Â®Â¤Ã Â®Â¿Ã Â®Â±',
                  'Ã Â¶â€¦Ã Â¶Å“Ã Â·â€Ã Â·â€¦Ã Â·â€ Ã Â·â€žÃ Â¶Â»Ã Â·â€™Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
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
                    tooltip: _text(
                      'Emoji',
                      'Ã Â®Å½Ã Â®Â®Ã Â¯â€¹Ã Â®Å“Ã Â®Â¿',
                      'Ã Â¶â€°Ã Â¶Â¸Ã Â·Å“Ã Â¶Â¢Ã Â·â€™',
                    ),
                    iconSize: 26,
                    color: colors.onSurface,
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
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 5,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText: _replyingToMessage == null
                            ? _text(
                                'Message',
                                'Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿',
                                'Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â©Ã Â¶Âº',
                              )
                            : 'Reply to ${_replyingToMessage!.senderName}: ${_replyingToMessage!.content}',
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
                    tooltip: _text(
                      'Attachment',
                      'Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â',
                      'Ã Â¶â€¡Ã Â¶Â¸Ã Â·â€Ã Â¶Â«Ã Â·â€Ã Â¶Â¸',
                    ),
                    iconSize: 26,
                    color: colors.onSurface,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.attach_file),
                    onPressed: _showAttachmentMenu,
                  ),
                  IconButton(
                    tooltip: _text(
                      'Camera',
                      'Ã Â®â€¢Ã Â¯â€¡Ã Â®Â®Ã Â®Â°Ã Â®Â¾',
                      'Ã Â¶Å¡Ã Â·ÂÃ Â¶Â¸Ã Â¶Â»Ã Â·ÂÃ Â·â‚¬',
                    ),
                    iconSize: 26,
                    color: colors.onSurface,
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
          Material(
            color: _isRecordingVoice ? Colors.redAccent : teal,
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: _isRecordingVoice
                  ? _text(
                      'Stop and send voice message',
                      'Ã Â®ÂªÃ Â®Â¤Ã Â®Â¿Ã Â®ÂµÃ Â¯Ë† Ã Â®Â¨Ã Â®Â¿Ã Â®Â±Ã Â¯ÂÃ Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿ Ã Â®â€¦Ã Â®Â©Ã Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â',
                      'Ã Â¶Â´Ã Â¶Â§Ã Â·â€™Ã Â¶Å“Ã Â¶Â­ Ã Â¶Å¡Ã Â·â€™Ã Â¶Â»Ã Â·â€œÃ Â¶Â¸ Ã Â¶Â±Ã Â·â‚¬Ã Â¶Â­Ã Â·Â Ã Â¶ÂºÃ Â·â‚¬Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                    )
                  : _messageController.text.trim().isEmpty
                  ? _text(
                      'Voice message',
                      'Ã Â®â€¢Ã Â¯ÂÃ Â®Â°Ã Â®Â²Ã Â¯Â Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿',
                      'Ã Â·â€žÃ Â¶Â¬ Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â©Ã Â¶Âº',
                    )
                  : _text(
                      'Send',
                      'Ã Â®â€¦Ã Â®Â©Ã Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â',
                      'Ã Â¶ÂºÃ Â·â‚¬Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                    ),
              iconSize: 22,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              color: Colors.white,
              disabledColor: Colors.white54,
              icon: Icon(
                _isRecordingVoice
                    ? Icons.stop_circle_outlined
                    : _messageController.text.trim().isEmpty
                    ? Icons.mic_none
                    : Icons.send_rounded,
              ),
              onPressed: _isRecordingVoice
                  ? _toggleVoiceRecording
                  : _messageController.text.trim().isEmpty
                  ? _toggleVoiceRecording
                  : _sendMessage,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showEmojiPicker() async {
    const emojis = [
      'Ã°Å¸Ëœâ‚¬',
      'Ã°Å¸ËœÆ’',
      'Ã°Å¸ËœÅ ',
      'Ã°Å¸Ëœâ€š',
      'Ã°Å¸Â¤Â£',
      'Ã°Å¸ËœÂ',
      'Ã°Å¸Â¥Â°',
      'Ã°Å¸ËœÅ½',
      'Ã°Å¸Â¤â€',
      'Ã°Å¸ËœÂ¢',
      'Ã°Å¸ËœÂ­',
      'Ã°Å¸ËœÂ¡',
      'Ã°Å¸â€˜Â',
      'Ã°Å¸â€˜Å½',
      'Ã°Å¸â€˜Â',
      'Ã°Å¸â„¢Â',
      'Ã¢ÂÂ¤Ã¯Â¸Â',
      'Ã°Å¸â€Â¥',
      'Ã°Å¸Å½â€°',
      'Ã°Å¸â€™Â¯',
      'Ã¢Å“Â¨',
      'Ã°Å¸â€˜â€¹',
      'Ã°Å¸â€™Âª',
      'Ã¢Å“â€¦',
      'Ã°Å¸â€œÅ¡',
      'Ã¢Å“ÂÃ¯Â¸Â',
      'Ã°Å¸Å½â€œ',
      'Ã°Å¸â€™Â¡',
      'Ã°Å¸Â¤Â',
      'Ã°Å¸â„¢Å’',
    ];
    var selectedTab = 0;
    final selected = await showModalBottomSheet<_ChatMediaSelection>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) {
          final tabs = [
            _text(
              'Emoji',
              'Ã Â®Å½Ã Â®Â®Ã Â¯â€¹Ã Â®Å“Ã Â®Â¿',
              'Ã Â¶â€°Ã Â¶Â¸Ã Â·Å“Ã Â¶Â¢Ã Â·â€™',
            ),
            _text(
              'Stickers',
              'Ã Â®Â¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®Â°Ã Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â',
              'Ã Â·Æ’Ã Â·Å Ã Â¶Â§Ã Â·â€™Ã Â¶Å¡Ã Â¶Â»Ã Â·Å ',
            ),
            _text('GIFs', 'GIFs', 'GIF'),
          ];
          final media = switch (selectedTab) {
            1 => ChatReactionMedia.stickers,
            2 => ChatReactionMedia.gifs,
            _ => emojis,
          };

          return SizedBox(
            height: 330,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      for (var index = 0; index < tabs.length; index++)
                        ChoiceChip(
                          label: Text(tabs[index]),
                          selected: selectedTab == index,
                          onSelected: (_) =>
                              setModalState(() => selectedTab = index),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.extent(
                    maxCrossAxisExtent: 76,
                    childAspectRatio: 0.85,
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final emoji in media)
                        Tooltip(
                          message: selectedTab == 1
                              ? _text(
                                  'Sticker',
                                  'Ã Â®Â¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®Â°Ã Â¯Â',
                                  'Ã Â·Æ’Ã Â·Å Ã Â¶Â§Ã Â·â€™Ã Â¶Å¡Ã Â¶Â»Ã Â·Å ',
                                )
                              : selectedTab == 2
                              ? 'GIF'
                              : emoji,
                          child: InkWell(
                            onTap: () => Navigator.pop(
                              sheetContext,
                              _ChatMediaSelection(switch (selectedTab) {
                                1 => _ChatMediaType.sticker,
                                2 => _ChatMediaType.gif,
                                _ => _ChatMediaType.emoji,
                              }, emoji),
                            ),
                            child: Center(
                              child: Text(
                                emoji,
                                style: TextStyle(
                                  fontSize: selectedTab == 0 ? 30 : 40,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (!mounted || selected == null) return;

    if (selected.type == _ChatMediaType.emoji) {
      final selection = _messageController.selection;
      final text = _messageController.text;
      final start = selection.isValid ? selection.start : text.length;
      final end = selection.isValid ? selection.end : text.length;

      setState(() {
        _messageController.value = TextEditingValue(
          text: text.replaceRange(start, end, selected.emoji),
          selection: TextSelection.collapsed(
            offset: start + selected.emoji.length,
          ),
        );
      });
      return;
    }

    final bytes = selected.type == _ChatMediaType.sticker
        ? await ChatReactionMedia.createStickerPng(selected.emoji)
        : await ChatReactionMedia.createAnimatedGif(selected.emoji);
    if (!mounted) return;
    final isGif = selected.type == _ChatMediaType.gif;
    _store.sendAttachment(
      groupId: widget.chatGroupId,
      senderId: widget.adminId,
      senderName: widget.adminName,
      conversationId: _conversationId,
      fileName: isGif ? 'reaction.gif' : 'sticker.png',
      bytes: bytes,
      type: ChatMessageType.image,
      deliveryStatus: _dummyDeliveryStatus,
    );
    _scrollToLatest();
  }

  Future<void> _showAttachmentMenu() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_outlined, size: 28),
            title: Text(
              _text(
                'Photo',
                'Ã Â®ÂªÃ Â¯ÂÃ Â®â€¢Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â®Â®Ã Â¯Â',
                'Ã Â¶Â¡Ã Â·ÂÃ Â¶ÂºÃ Â·ÂÃ Â¶Â»Ã Â·â€“Ã Â¶Â´Ã Â¶Âº',
              ),
            ),
            onTap: () => Navigator.pop(sheetContext, 'Photo'),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined, size: 28),
            title: Text(
              _text(
                'Document',
                'Ã Â®â€ Ã Â®ÂµÃ Â®Â£Ã Â®Â®Ã Â¯Â',
                'Ã Â¶Â½Ã Â·Å¡Ã Â¶â€ºÃ Â¶Â±Ã Â¶Âº',
              ),
            ),
            onTap: () => Navigator.pop(sheetContext, 'Document'),
          ),
          ListTile(
            leading: const Icon(Icons.folder_open, size: 28),
            title: Text(
              _text(
                'File',
                'Ã Â®â€¢Ã Â¯â€¹Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â',
                'Ã Â¶Å“Ã Â·Å“Ã Â¶Â±Ã Â·â€Ã Â·â‚¬',
              ),
            ),
            onTap: () => Navigator.pop(sheetContext, 'File'),
          ),
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined, size: 28),
            title: Text(
              _text(
                'Camera',
                'Ã Â®â€¢Ã Â¯â€¡Ã Â®Â®Ã Â®Â°Ã Â®Â¾',
                'Ã Â¶Å¡Ã Â·ÂÃ Â¶Â¸Ã Â¶Â»Ã Â·ÂÃ Â·â‚¬',
              ),
            ),
            onTap: () => Navigator.pop(sheetContext, 'Camera'),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
    if (!mounted || selected == null) return;
    await _pickAttachment(selected);
  }

  Future<void> _pickAttachment(String option) async {
    if (_pickingAttachment) return;
    setState(() => _pickingAttachment = true);
    try {
      if (option == 'Camera') {
        final photo = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
          maxWidth: 1920,
        );
        if (!mounted || photo == null) return;
        if (await photo.length() > 10 * 1024 * 1024) {
          _showMessage(
            _text(
              'Maximum file size is 10 MB',
              'Ã Â®â€¦Ã Â®Â¤Ã Â®Â¿Ã Â®â€¢Ã Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¡ Ã Â®â€¢Ã Â¯â€¹Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â Ã Â®â€¦Ã Â®Â³Ã Â®ÂµÃ Â¯Â 10 MB',
              'Ã Â¶â€¹Ã Â¶Â´Ã Â¶Â»Ã Â·â€™Ã Â¶Â¸ Ã Â¶Å“Ã Â·Å“Ã Â¶Â±Ã Â·â€ Ã Â¶Â´Ã Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â¶Â¸Ã Â·ÂÃ Â¶Â«Ã Â¶Âº 10 MB',
            ),
          );
          return;
        }
        final bytes = await photo.readAsBytes();
        if (!mounted) return;
        _store.sendAttachment(
          groupId: widget.chatGroupId,
          senderId: widget.adminId,
          senderName: widget.adminName,
          conversationId: _conversationId,
          fileName: photo.name,
          bytes: bytes,
          type: ChatMessageType.image,
          deliveryStatus: _dummyDeliveryStatus,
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

        final bytes = <int>[];
        await for (final chunk in file.readAsByteStream()) {
          if (!mounted) return;
          if (bytes.length + chunk.length > 10 * 1024 * 1024) {
            _showMessage(
              _text(
                'Maximum file size is 10 MB',
                'Ã Â®â€¦Ã Â®Â¤Ã Â®Â¿Ã Â®â€¢Ã Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¡ Ã Â®â€¢Ã Â¯â€¹Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â Ã Â®â€¦Ã Â®Â³Ã Â®ÂµÃ Â¯Â 10 MB',
                'Ã Â¶â€¹Ã Â¶Â´Ã Â¶Â»Ã Â·â€™Ã Â¶Â¸ Ã Â¶Å“Ã Â·Å“Ã Â¶Â±Ã Â·â€ Ã Â¶Â´Ã Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â¶Â¸Ã Â·ÂÃ Â¶Â«Ã Â¶Âº 10 MB',
              ),
            );
            return;
          }
          bytes.addAll(chunk);
        }
        if (!mounted) return;
        if (bytes.isEmpty) {
          _showMessage(
            _text(
              'Could not read file',
              'Ã Â®â€¢Ã Â¯â€¹Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Ë†Ã Â®ÂªÃ Â¯Â Ã Â®ÂªÃ Â®Å¸Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†',
              'Ã Â¶Å“Ã Â·Å“Ã Â¶Â±Ã Â·â€Ã Â·â‚¬ Ã Â¶Å¡Ã Â·â€™Ã Â¶ÂºÃ Â·â‚¬Ã Â·â€™Ã Â¶Âº Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡Ã Â·â€™ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº',
            ),
          );
          return;
        }
        _store.sendAttachment(
          groupId: widget.chatGroupId,
          senderId: widget.adminId,
          senderName: widget.adminName,
          conversationId: _conversationId,
          fileName: file.name,
          bytes: Uint8List.fromList(bytes),
          type: option == 'Photo'
              ? ChatMessageType.image
              : ChatMessageType.document,
          deliveryStatus: _dummyDeliveryStatus,
        );
      }
      _scrollToLatest();
    } catch (error) {
      if (mounted) {
        _showMessage(
          '${_text('Could not open attachment', 'Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Ë†Ã Â®Â¤Ã Â¯Â Ã Â®Â¤Ã Â®Â¿Ã Â®Â±Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†', 'Ã Â¶â€¡Ã Â¶Â¸Ã Â·â€Ã Â¶Â«Ã Â·â€Ã Â¶Â¸ Ã Â·â‚¬Ã Â·â€™Ã Â·â‚¬Ã Â·ËœÃ Â¶Â­ Ã Â¶Å¡Ã Â·â€¦ Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡Ã Â·â€™ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº')}: $error',
        );
      }
    } finally {
      if (mounted) setState(() => _pickingAttachment = false);
    }
  }

  Future<void> _downloadAttachment(MemberChatMessage message) async {
    final bytes = message.attachmentBytes;
    if (bytes == null || bytes.isEmpty) return;
    try {
      await FilePicker.saveFile(
        fileName: message.fileName ?? message.content,
        bytes: bytes,
        dialogTitle: _text(
          'Save file',
          'Ã Â®â€¢Ã Â¯â€¹Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Ë†Ã Â®Å¡Ã Â¯Â Ã Â®Å¡Ã Â¯â€¡Ã Â®Â®Ã Â®Â¿',
          'Ã Â¶Å“Ã Â·Å“Ã Â¶Â±Ã Â·â€Ã Â·â‚¬ Ã Â·Æ’Ã Â·â€Ã Â¶Â»Ã Â¶Å¡Ã Â·â€™Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
        ),
      );
    } catch (error) {
      if (mounted) {
        _showMessage(
          '${_text('Could not save file', 'Ã Â®â€¢Ã Â¯â€¹Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Ë†Ã Â®Å¡Ã Â¯Â Ã Â®Å¡Ã Â¯â€¡Ã Â®Â®Ã Â®Â¿Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†', 'Ã Â¶Å“Ã Â·Å“Ã Â¶Â±Ã Â·â€Ã Â·â‚¬ Ã Â·Æ’Ã Â·â€Ã Â¶Â»Ã Â·ÂÃ Â¶Å¡Ã Â·â€™Ã Â¶Âº Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡Ã Â·â€™ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº')}: $error',
        );
      }
    }
  }

  void _previewImage(MemberChatMessage message) {
    final bytes = message.attachmentBytes;
    if (bytes == null || bytes.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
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
                  tooltip: _text(
                    'Download',
                    'Ã Â®ÂªÃ Â®Â¤Ã Â®Â¿Ã Â®ÂµÃ Â®Â¿Ã Â®Â±Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â¯Â',
                    'Ã Â¶Â¶Ã Â·ÂÃ Â¶Å“Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                  ),
                  color: Colors.white,
                  icon: const Icon(Icons.download),
                  onPressed: () => _downloadAttachment(message),
                ),
                IconButton(
                  tooltip: _text(
                    'Close',
                    'Ã Â®Â®Ã Â¯â€šÃ Â®Å¸Ã Â¯Â',
                    'Ã Â·â‚¬Ã Â·Æ’Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                  ),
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
      ),
    );
  }

  String _messageStateKey(MemberChatMessage message) =>
      '$_conversationStateKey:${message.id}';

  Future<void> _copySelectedMessages() async {
    final text = _selectedMessages.map((message) => message.content).join('\n');
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    _clearMessageSelection();
    _showMessage(
      _text('Messages copied', 'Messages copied', 'Messages copied'),
    );
  }

  Future<void> _deleteSelectedMessages() async {
    final selected = List<MemberChatMessage>.from(_selectedMessages);
    if (selected.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _text('Delete messages?', 'Delete messages?', 'Delete messages?'),
        ),
        content: Text(
          _text(
            'Delete ${selected.length} selected message(s)?',
            'Delete ${selected.length} selected message(s)?',
            'Delete ${selected.length} selected message(s)?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_text('Cancel', 'Cancel', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_text('Delete', 'Delete', 'Delete')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    _selectedMessageIds.clear();
    for (final message in selected) {
      _pinnedMessageKeys.remove(_messageStateKey(message));
      _starredMessageKeys.remove(_messageStateKey(message));
      _store.deleteMessage(
        groupId: widget.chatGroupId,
        conversationId: _conversationId,
        messageId: message.id,
      );
    }
    if (mounted) setState(() {});
  }

  void _showMessageActions(MemberChatMessage message) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        Widget actionButton(String action, IconData icon, String label) {
          return Expanded(
            child: IconButton(
              tooltip: label,
              icon: Icon(icon),
              onPressed: () {
                Navigator.pop(sheetContext);
                _handleMessageAction(action, message);
              },
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              actionButton(
                'select',
                Icons.check_box_outlined,
                _text('Select', 'Select', 'Select'),
              ),
              actionButton(
                'info',
                Icons.visibility_outlined,
                _text(
                  'Message info',
                  'Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿ Ã Â®ÂµÃ Â®Â¿Ã Â®ÂµÃ Â®Â°Ã Â®Â®Ã Â¯Â',
                  'Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â© Ã Â·â‚¬Ã Â·â€™Ã Â·Æ’Ã Â·Å Ã Â¶Â­Ã Â¶Â»',
                ),
              ),
              actionButton(
                'forward',
                Icons.forward_outlined,
                _text(
                  'Forward',
                  'Ã Â®Â®Ã Â¯ÂÃ Â®Â©Ã Â¯ÂÃ Â®Â©Ã Â®Â©Ã Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Â',
                  'Ã Â¶â€°Ã Â¶Â¯Ã Â·â€™Ã Â¶Â»Ã Â·â€™Ã Â¶ÂºÃ Â¶Â§ Ã Â¶ÂºÃ Â·â‚¬Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                ),
              ),
              actionButton(
                'delete',
                Icons.delete_outline,
                _text(
                  'Delete',
                  'Ã Â®Â¨Ã Â¯â‚¬Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â¯Â',
                  'Ã Â¶Â¸Ã Â¶Å¡Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                ),
              ),
              Expanded(
                child: PopupMenuButton<String>(
                  tooltip: _text(
                    'More actions',
                    'Ã Â®Â®Ã Â¯â€¡Ã Â®Â²Ã Â¯ÂÃ Â®Â®Ã Â¯Â Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â®Â²Ã Â¯ÂÃ Â®â€¢Ã Â®Â³Ã Â¯Â',
                    'Ã Â¶Â­Ã Â·â‚¬Ã Â¶Â­Ã Â·Å  Ã Â¶Å¡Ã Â·Å Ã¢â‚¬ÂÃ Â¶Â»Ã Â·â€™Ã Â¶ÂºÃ Â·Â',
                  ),
                  onSelected: (action) {
                    Navigator.pop(sheetContext);
                    _handleMessageMoreAction(action, message);
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'copy',
                      child: ListTile(
                        leading: const Icon(Icons.copy_outlined),
                        title: Text(
                          _text(
                            'Copy',
                            'Ã Â®Â¨Ã Â®â€¢Ã Â®Â²Ã Â¯â€ Ã Â®Å¸Ã Â¯Â',
                            'Ã Â¶Â´Ã Â·â€™Ã Â¶Â§Ã Â¶Â´Ã Â¶Â­Ã Â·Å  Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                          ),
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'pin',
                      child: ListTile(
                        leading: const Icon(Icons.push_pin_outlined),
                        title: Text(
                          _pinnedMessageKeys.contains(_messageStateKey(message))
                              ? _text(
                                  'Unpin',
                                  'Ã Â®ÂªÃ Â®Â¿Ã Â®Â©Ã Â¯Â Ã Â®Â¨Ã Â¯â‚¬Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â¯Â',
                                  'Ã Â¶â€¡Ã Â¶Â¸Ã Â·â€™Ã Â¶Â«Ã Â·â€œÃ Â¶Â¸ Ã Â¶â€°Ã Â·â‚¬Ã Â¶Â­Ã Â·Å  Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                                )
                              : _text(
                                  'Pin',
                                  'Ã Â®ÂªÃ Â®Â¿Ã Â®Â©Ã Â¯Â Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯Â',
                                  'Ã Â¶â€¡Ã Â¶Â¸Ã Â·â€™Ã Â¶Â«Ã Â·â€œÃ Â¶Â¸',
                                ),
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'star',
                      child: ListTile(
                        leading: const Icon(Icons.star_border),
                        title: Text(
                          _starredMessageKeys.contains(
                                _messageStateKey(message),
                              )
                              ? _text(
                                  'Unstar',
                                  'Ã Â®Â¨Ã Â®Å¸Ã Â¯ÂÃ Â®Å¡Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿Ã Â®Â°Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â¯Ë† Ã Â®Â¨Ã Â¯â‚¬Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â¯Â',
                                  'Ã Â¶Â­Ã Â¶Â»Ã Â·â€Ã Â·â‚¬ Ã Â¶â€°Ã Â·â‚¬Ã Â¶Â­Ã Â·Å  Ã Â¶Å¡Ã Â¶Â»Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                                )
                              : _text(
                                  'Star',
                                  'Ã Â®Â¨Ã Â®Å¸Ã Â¯ÂÃ Â®Å¡Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿Ã Â®Â°Ã Â®Â®Ã Â®Â¿Ã Â®Å¸Ã Â¯Â',
                                  'Ã Â¶Â­Ã Â¶Â»Ã Â·â€ Ã Â¶Â¯Ã Â¶Â¸Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
                                ),
                        ),
                      ),
                    ),
                  ],
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.more_vert),
                      Text(
                        _text(
                          'More',
                          'Ã Â®Â®Ã Â¯â€¡Ã Â®Â²Ã Â¯ÂÃ Â®Â®Ã Â¯Â',
                          'Ã Â¶Â­Ã Â·â‚¬Ã Â¶Â­Ã Â·Å ',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _handleMessageAction(String action, MemberChatMessage message) {
    switch (action) {
      case 'select':
        _toggleMessageSelection(message);
      case 'info':
        unawaited(_showMessageDetails(message));
      case 'forward':
        unawaited(_forwardMessage(message));
      case 'delete':
        unawaited(_confirmDeleteMessage(message));
    }
  }

  void _handleMessageMoreAction(String action, MemberChatMessage message) {
    switch (action) {
      case 'copy':
        unawaited(_copyMessage(message));
      case 'pin':
        _toggleMessagePin(message);
      case 'star':
        _toggleMessageStar(message);
    }
  }

  Future<void> _showMessageDetails(MemberChatMessage message) async {
    final isMine = message.senderId == widget.adminId;
    final status = isMine
        ? switch (_store.deliveryStatusFor(messageId: message.id)) {
            ChatDeliveryStatus.sent => _text(
              'Sent · not delivered (demo)',
              'à®…à®©à¯à®ªà¯à®ªà®ªà¯à®ªà®Ÿà¯à®Ÿà®¤à¯ Â· à®µà®´à®™à¯à®•à®ªà¯à®ªà®Ÿà®µà®¿à®²à¯à®²à¯ˆ (à®®à®¾à®¤à®¿à®°à®¿)',
              'à¶ºà·à·€à·–à·€à· Â· à¶½à¶¶à· à¶¯à·“ à¶±à·à¶­ (à¶†à¶¯à¶»à·Šà·)',
            ),
            ChatDeliveryStatus.delivered => _text(
              'Delivered (demo)',
              'à®µà®´à®™à¯à®•à®ªà¯à®ªà®Ÿà¯à®Ÿà®¤à¯ (à®®à®¾à®¤à®¿à®°à®¿)',
              'à¶½à¶¶à· à¶¯à·“ à¶‡à¶­ (à¶†à¶¯à¶»à·Šà·)',
            ),
            ChatDeliveryStatus.read => _text(
              'Read (demo)',
              'à®ªà®Ÿà®¿à®•à¯à®•à®ªà¯à®ªà®Ÿà¯à®Ÿà®¤à¯ (à®®à®¾à®¤à®¿à®°à®¿)',
              'à¶šà·’à¶ºà·€à· à¶‡à¶­ (à¶†à¶¯à¶»à·Šà·)',
            ),
          }
        : _store.isMessageRead(
            groupId: widget.chatGroupId,
            conversationId: _conversationId,
            readerId: widget.adminId,
            messageId: message.id,
          )
        ? _text(
            'Seen by you',
            'à®¨à¯€à®™à¯à®•à®³à¯ à®ªà®¾à®°à¯à®¤à¯à®¤à®¤à¯',
            'à¶”à¶¶ à¶¯à·”à¶§à·”à·€à·',
          )
        : _text(
            'Not read yet',
            'à®‡à®©à¯à®©à¯à®®à¯ à®ªà®Ÿà®¿à®•à¯à®•à®µà®¿à®²à¯à®²à¯ˆ',
            'à¶­à·€à¶¸ à¶šà·’à¶ºà·€à· à¶±à·à¶­',
          );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.visibility_outlined),
            const SizedBox(width: 8),
            Text(
              _text(
                'Message info',
                'à®šà¯†à®¯à¯à®¤à®¿ à®µà®¿à®µà®°à®®à¯',
                'à¶´à¶«à·’à·€à·’à¶© à·€à·’à·ƒà·Šà¶­à¶»',
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message.senderName),
            const SizedBox(height: 8),
            Text(
              DateFormat(
                'EEE, d MMM yyyy Â· h:mm a',
                _dateLocale,
              ).format(message.sentAt),
            ),
            const SizedBox(height: 8),
            Text(status),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_text('Close', 'à®®à¯‚à®Ÿà¯', 'à·€à·ƒà¶±à·Šà¶±')),
          ),
        ],
      ),
    );
  }

  Future<void> _copyMessage(MemberChatMessage message) async {
    final text = message.type == ChatMessageType.text
        ? message.content
        : message.fileName ?? message.content;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      _showMessage(
        _text(
          'Message copied',
          'Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿ Ã Â®Â¨Ã Â®â€¢Ã Â®Â²Ã Â¯â€ Ã Â®Å¸Ã Â¯ÂÃ Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â',
          'Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â©Ã Â¶Âº Ã Â¶Â´Ã Â·â€™Ã Â¶Â§Ã Â¶Â´Ã Â¶Â­Ã Â·Å  Ã Â¶Å¡Ã Â·â€¦Ã Â·Â',
        ),
      );
    }
  }

  void _toggleMessagePin(MemberChatMessage message) {
    final key = _messageStateKey(message);
    final pinned = !_pinnedMessageKeys.contains(key);
    setState(() {
      if (pinned) {
        _pinnedMessageKeys.add(key);
      } else {
        _pinnedMessageKeys.remove(key);
      }
    });
    _showMessage(
      pinned
          ? _text(
              'Message pinned',
              'Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿ Ã Â®ÂªÃ Â®Â¿Ã Â®Â©Ã Â¯Â Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¯Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â',
              'Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â©Ã Â¶Âº Ã Â¶â€¡Ã Â¶Â¸Ã Â·â€™Ã Â¶Â«Ã Â·â€Ã Â·â‚¬Ã Â·Â',
            )
          : _text(
              'Message unpinned',
              'Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿ Ã Â®ÂªÃ Â®Â¿Ã Â®Â©Ã Â¯Â Ã Â®Â¨Ã Â¯â‚¬Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â',
              'Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â©Ã Â¶Âº Ã Â¶â€°Ã Â·â‚¬Ã Â¶Â­Ã Â·Å  Ã Â¶Å¡Ã Â·â€¦Ã Â·Â',
            ),
    );
  }

  void _toggleMessageStar(MemberChatMessage message) {
    final key = _messageStateKey(message);
    final starred = !_starredMessageKeys.contains(key);
    setState(() {
      if (starred) {
        _starredMessageKeys.add(key);
      } else {
        _starredMessageKeys.remove(key);
      }
    });
    _showMessage(
      starred
          ? _text(
              'Message starred',
              'Ã Â®Å¡Ã Â¯â€ Ã Â®Â¯Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿ Ã Â®Â¨Ã Â®Å¸Ã Â¯ÂÃ Â®Å¡Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿Ã Â®Â°Ã Â®Â®Ã Â®Â¿Ã Â®Å¸Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â',
              'Ã Â¶Â´Ã Â¶Â«Ã Â·â€™Ã Â·â‚¬Ã Â·â€™Ã Â¶Â©Ã Â¶Âº Ã Â¶Â­Ã Â¶Â»Ã Â·â€ Ã Â¶Â¯Ã Â·ÂÃ Â¶Â¸Ã Â·Å Ã Â¶Â¸Ã Â·Â',
            )
          : _text(
              'Star removed',
              'Ã Â®Â¨Ã Â®Å¸Ã Â¯ÂÃ Â®Å¡Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â®Â¿Ã Â®Â°Ã Â®Â®Ã Â¯Â Ã Â®Â¨Ã Â¯â‚¬Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â',
              'Ã Â¶Â­Ã Â¶Â»Ã Â·â€Ã Â·â‚¬ Ã Â¶â€°Ã Â·â‚¬Ã Â¶Â­Ã Â·Å  Ã Â¶Å¡Ã Â·â€¦Ã Â·Â',
            ),
    );
  }

  Future<void> _forwardMessage(MemberChatMessage message) async {
    final targets = widget.forwardTargets.where((target) {
      final targetId =
          target.conversationIdOverride ??
          _store.conversationKey(
            memberId: widget.adminId,
            contactId: target.contact.id,
          );
      return target.groupId != widget.chatGroupId ||
          targetId != _conversationId;
    }).toList();
    if (targets.isEmpty) {
      _showMessage(
        _text(
          'No other chats are available to forward to',
          'Ã Â®Â®Ã Â¯ÂÃ Â®Â©Ã Â¯ÂÃ Â®Â©Ã Â®Â©Ã Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®Âª Ã Â®ÂµÃ Â¯â€¡Ã Â®Â±Ã Â¯Â Ã Â®â€¦Ã Â®Â°Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â¯Ë†Ã Â®â€¢Ã Â®Â³Ã Â¯Â Ã Â®â€¡Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†',
          'Ã Â¶ÂºÃ Â·Å“Ã Â¶Â¸Ã Â·â€ Ã Â¶Å¡Ã Â·â€™Ã Â¶Â»Ã Â·â€œÃ Â¶Â¸Ã Â¶Â§ Ã Â·â‚¬Ã Â·â„¢Ã Â¶Â±Ã Â¶Â­Ã Â·Å  Ã Â¶Å¡Ã Â¶Â­Ã Â·ÂÃ Â¶Â¶Ã Â·Æ’Ã Â·Å  Ã Â¶Â±Ã Â·ÂÃ Â¶Â­',
        ),
      );
      return;
    }

    final target = await showModalBottomSheet<AdminChatForwardTarget>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.65,
        child: ListView(
          children: [
            for (final item in targets)
              ListTile(
                leading: CircleAvatar(
                  child: item.contact.type == ChatContactType.group
                      ? const Icon(Icons.groups)
                      : Text(item.name.isEmpty ? '?' : item.name[0]),
                ),
                title: Text(item.name),
                subtitle: Text(
                  item.contact.type == ChatContactType.group
                      ? _text(
                          'Group',
                          'Ã Â®â€¢Ã Â¯ÂÃ Â®Â´Ã Â¯Â',
                          'Ã Â¶Å¡Ã Â¶Â«Ã Â·Å Ã Â¶Â©Ã Â·ÂÃ Â¶ÂºÃ Â¶Â¸',
                        )
                      : _text(
                          'Contact',
                          'Ã Â®Â¤Ã Â¯Å Ã Â®Å¸Ã Â®Â°Ã Â¯ÂÃ Â®ÂªÃ Â¯Â',
                          'Ã Â·Æ’Ã Â¶Â¸Ã Â·Å Ã Â¶Â¶Ã Â¶Â±Ã Â·Å Ã Â¶Â°Ã Â¶Â­Ã Â·ÂÃ Â·â‚¬',
                        ),
                ),
                onTap: () => Navigator.pop(sheetContext, item),
              ),
          ],
        ),
      ),
    );
    if (!mounted || target == null) return;

    final conversationId =
        target.conversationIdOverride ??
        _store.conversationKey(
          memberId: widget.adminId,
          contactId: target.contact.id,
        );
    if (message.type == ChatMessageType.text) {
      _store.sendText(
        groupId: target.groupId,
        senderId: widget.adminId,
        senderName: widget.adminName,
        conversationId: conversationId,
        text: message.content,
      );
    } else {
      final bytes = message.attachmentBytes;
      if (bytes == null || bytes.isEmpty) {
        _showMessage(
          _text(
            'This attachment cannot be forwarded',
            'Ã Â®â€¡Ã Â®Â¨Ã Â¯ÂÃ Â®Â¤ Ã Â®â€¡Ã Â®Â£Ã Â¯Ë†Ã Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â¯Ë† Ã Â®Â®Ã Â¯ÂÃ Â®Â©Ã Â¯ÂÃ Â®Â©Ã Â®Â©Ã Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®Âª Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®Â¾Ã Â®Â¤Ã Â¯Â',
            'Ã Â¶Â¸Ã Â·â„¢Ã Â¶Â¸ Ã Â¶â€¡Ã Â¶Â¸Ã Â·â€Ã Â¶Â«Ã Â·â€Ã Â¶Â¸ Ã Â¶ÂºÃ Â·Å“Ã Â¶Â¸Ã Â·â€ Ã Â¶Å¡Ã Â·â€¦ Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡',
          ),
        );
        return;
      }
      _store.sendAttachment(
        groupId: target.groupId,
        senderId: widget.adminId,
        senderName: widget.adminName,
        conversationId: conversationId,
        fileName: message.fileName ?? message.content,
        bytes: bytes,
        type: message.type,
      );
    }
    _showMessage(
      '${_text('Forwarded to', 'Ã Â®Â®Ã Â¯ÂÃ Â®Â©Ã Â¯ÂÃ Â®Â©Ã Â®Â©Ã Â¯ÂÃ Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®ÂªÃ Â¯ÂÃ Â®ÂªÃ Â®Å¸Ã Â¯ÂÃ Â®Å¸Ã Â®Â¤Ã Â¯Â', 'Ã Â¶ÂºÃ Â·Å“Ã Â¶Â¸Ã Â·â€ Ã Â¶Å¡Ã Â·â€¦Ã Â·Å¡')} ${target.name}',
    );
  }

  Future<void> _confirmDeleteMessage(MemberChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _text(
            'Delete message?',
            'à®šà¯†à®¯à¯à®¤à®¿à®¯à¯ˆ à®¨à¯€à®•à¯à®•à®µà®¾?',
            'à¶´à¶«à·’à·€à·’à¶©à¶º à¶¸à¶šà¶±à·Šà¶±à¶¯?',
          ),
        ),
        content: Text(
          _text(
            'This removes the message from this conversation only.',
            'à®‡à®¨à¯à®¤ à®‰à®°à¯ˆà®¯à®¾à®Ÿà®²à®¿à®²à¯ à®‡à®°à¯à®¨à¯à®¤à¯ à®®à®Ÿà¯à®Ÿà¯à®®à¯ à®šà¯†à®¯à¯à®¤à®¿ à®¨à¯€à®•à¯à®•à®ªà¯à®ªà®Ÿà¯à®®à¯.',
            'à¶¸à·™à¶¸ à¶šà¶­à·à¶¶à·„à·™à¶±à·Š à¶´à¶¸à¶«à¶šà·Š à¶´à¶«à·’à·€à·’à¶©à¶º à¶‰à·€à¶­à·Š à·€à·š.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              _text(
                'Cancel',
                'à®°à®¤à¯à®¤à¯ à®šà¯†à®¯à¯',
                'à¶…à·€à¶½à¶‚à¶œà·” à¶šà¶»à¶±à·Šà¶±',
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              _text('Delete', 'à®¨à¯€à®•à¯à®•à¯', 'à¶¸à¶šà¶±à·Šà¶±'),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final key = _messageStateKey(message);
    _pinnedMessageKeys.remove(key);
    _starredMessageKeys.remove(key);
    _store.deleteMessage(
      groupId: widget.chatGroupId,
      conversationId: _conversationId,
      messageId: message.id,
    );
  }

  MemberChatMessage? _messageForReply(String messageId) {
    for (final message in _messages) {
      if (message.id == messageId) return message;
    }
    return null;
  }

  Widget _buildMessage(MemberChatMessage message) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final isMine = message.senderId == widget.adminId;
    final isGroup = widget.contact.type == ChatContactType.group;
    final repliedMessage = message.replyToMessageId == null
        ? null
        : _messageForReply(message.replyToMessageId!);
    const themeColors = {
      'blue': Color(0xFF3478F6),
      'purple': Color(0xFF7556D9),
      'green': Color(0xFF218C65),
      'orange': Color(0xFFD97706),
    };
    final customThemeColor = themeColors[_selectedChatTheme];
    final messageKey = _messageStateKey(message);
    final isPinned = _pinnedMessageKeys.contains(messageKey);
    final isStarred = _starredMessageKeys.contains(messageKey);
    final isActiveSearchMatch = _isCurrentSearchMatch(message);
    final bubbleColor = isMine
        ? customThemeColor ??
              (isDark ? const Color(0xFF005C4B) : const Color(0xFFD9FDD3))
        : (isDark ? const Color(0xFF202C33) : const Color(0xFFFFFFFF));

    final isSelected = _selectedMessageIds.contains(message.id);
    return GestureDetector(
      onLongPress: () => _showMessageActions(message),
      onTap: _hasSelectedMessages
          ? () => _toggleMessageSelection(message)
          : null,
      child: Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          key: isActiveSearchMatch ? _activeSearchMessageKey : null,
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          margin: const EdgeInsets.only(bottom: 5),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 5),
          decoration: BoxDecoration(
            color: isSelected ? colors.primaryContainer : bubbleColor,
            border: isSelected
                ? Border.all(color: colors.primary, width: 3)
                : isActiveSearchMatch
                ? Border.all(color: colors.primary, width: 2)
                : null,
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
              if (isPinned || isStarred)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isPinned)
                        Icon(
                          Icons.push_pin,
                          size: 14,
                          color: isMine ? Colors.white : colors.primary,
                        ),
                      if (isPinned && isStarred) const SizedBox(width: 4),
                      if (isStarred)
                        Icon(
                          Icons.star,
                          size: 14,
                          color: isMine ? Colors.white : colors.primary,
                        ),
                    ],
                  ),
                ),
              if (!isMine && isGroup)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    message.senderName,
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (message.replyToMessageId != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: (isMine ? Colors.black : colors.primary).withValues(
                      alpha: 0.10,
                    ),
                    border: const Border(
                      left: BorderSide(color: AppColors.accent, width: 3),
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        repliedMessage?.senderName ?? 'Message',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        repliedMessage?.content ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              if (message.type == ChatMessageType.text)
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 10,
                  runSpacing: 3,
                  children: [
                    Text(
                      message.content,
                      style: TextStyle(
                        color: isMine
                            ? (isDark && customThemeColor == null
                                  ? Colors.white
                                  : customThemeColor == null
                                  ? const Color(0xFF111B21)
                                  : Colors.white)
                            : colors.onSurface,
                        fontSize: 14,
                      ),
                    ),
                    _buildMessageMeta(message, isMine),
                  ],
                )
              else ...[
                _buildAttachment(message),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: _buildMessageMeta(message, isMine),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String get _dateLocale => switch (_activeLanguage) {
    'ta' => 'ta_IN',
    'si' => 'si_LK',
    _ => 'en_US',
  };

  bool _sameCalendarDay(DateTime first, DateTime second) {
    final firstLocal = first.toLocal();
    final secondLocal = second.toLocal();
    return firstLocal.year == secondLocal.year &&
        firstLocal.month == secondLocal.month &&
        firstLocal.day == secondLocal.day;
  }

  Widget _buildDateSeparator(DateTime timestamp) {
    final date = timestamp.toLocal();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final messageDay = DateTime.utc(date.year, date.month, date.day);
    final daysAgo = today.difference(messageDay).inDays;
    final label = daysAgo == 0
        ? _text('Today', 'Ã Â®â€¡Ã Â®Â©Ã Â¯ÂÃ Â®Â±Ã Â¯Â', 'Ã Â¶â€¦Ã Â¶Â¯')
        : daysAgo == 1
        ? _text(
            'Yesterday',
            'Ã Â®Â¨Ã Â¯â€¡Ã Â®Â±Ã Â¯ÂÃ Â®Â±Ã Â¯Â',
            'Ã Â¶Å Ã Â¶ÂºÃ Â·Å¡',
          )
        : DateFormat('EEEE, d MMMM y', _dateLocale).format(date);
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(label, style: Theme.of(context).textTheme.labelSmall),
      ),
    );
  }

  Widget _buildMessageMeta(MemberChatMessage message, bool isMine) {
    final colors = Theme.of(context).colorScheme;
    final deliveryStatus = _store.deliveryStatusFor(messageId: message.id);
    final tickColor = switch (deliveryStatus) {
      ChatDeliveryStatus.sent => colors.onSurfaceVariant,
      ChatDeliveryStatus.delivered => colors.onSurfaceVariant,
      ChatDeliveryStatus.read => const Color(0xFF53BDEB),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          DateFormat('h:mm a', _dateLocale).format(message.sentAt),
          style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant),
        ),
        if (isMine) ...[
          const SizedBox(width: 3),
          Icon(
            deliveryStatus == ChatDeliveryStatus.sent
                ? Icons.check
                : Icons.done_all,
            key: ValueKey('message-tick-${deliveryStatus.name}'),
            size: 15,
            color: tickColor,
          ),
        ],
      ],
    );
  }

  Widget _buildAttachment(MemberChatMessage message) {
    final bytes = message.attachmentBytes;
    if (bytes == null || bytes.isEmpty) {
      return Text(message.content);
    }
    if (message.type == ChatMessageType.voice) {
      return _VoiceMessagePlayback(bytes: bytes);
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
              child: Center(
                child: Text(
                  _text(
                    'Could not display image',
                    'Ã Â®ÂªÃ Â®Å¸Ã Â®Â¤Ã Â¯ÂÃ Â®Â¤Ã Â¯Ë†Ã Â®â€¢Ã Â¯Â Ã Â®â€¢Ã Â®Â¾Ã Â®Å¸Ã Â¯ÂÃ Â®Å¸ Ã Â®Â®Ã Â¯ÂÃ Â®Å¸Ã Â®Â¿Ã Â®Â¯Ã Â®ÂµÃ Â®Â¿Ã Â®Â²Ã Â¯ÂÃ Â®Â²Ã Â¯Ë†',
                    'Ã Â¶Â»Ã Â·â€“Ã Â¶Â´Ã Â¶Âº Ã Â¶Â´Ã Â·â„¢Ã Â¶Â±Ã Â·Å Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº Ã Â¶Â±Ã Â·Å“Ã Â·â€žÃ Â·ÂÃ Â¶Å¡Ã Â·â€™ Ã Â·â‚¬Ã Â·â€™Ã Â¶Âº',
                  ),
                ),
              ),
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
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.description_outlined,
              color: AppColors.accent,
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
                  style: const TextStyle(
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
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: _text(
              'Download',
              'Ã Â®ÂªÃ Â®Â¤Ã Â®Â¿Ã Â®ÂµÃ Â®Â¿Ã Â®Â±Ã Â®â€¢Ã Â¯ÂÃ Â®â€¢Ã Â¯Â',
              'Ã Â¶Â¶Ã Â·ÂÃ Â¶Å“Ã Â¶Â±Ã Â·Å Ã Â¶Â±',
            ),
            icon: const Icon(Icons.download_outlined),
            color: AppColors.accent,
            onPressed: () => _downloadAttachment(message),
          ),
        ],
      ),
    );
  }

  String _attachmentSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  void _openInformationPage({required String title, required Widget body}) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: body,
        ),
      ),
    );
  }

  void _showGroupInformation() {
    final group = widget.group!;
    _openInformationPage(
      title: 'Group info',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 20),
          Center(child: _avatar(isGroup: true, name: group.name, radius: 52)),
          const SizedBox(height: 16),
          Center(
            child: Text(
              group.name,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          Center(child: Text(group.description, textAlign: TextAlign.center)),
          const SizedBox(height: 24),
          Card(
            child: ListTile(
              leading: const Icon(Icons.people_outline),
              title: Text('${widget.groupMembers.length} members'),
              subtitle: Text(group.schedule),
            ),
          ),
          const SizedBox(height: 16),
          Text('Participants', style: Theme.of(context).textTheme.titleMedium),
          const Divider(),
          for (final member in widget.groupMembers)
            ListTile(
              leading: _avatar(isGroup: false, name: member.name, radius: 22),
              title: Text(member.name),
              subtitle: Text(member.email),
            ),
        ],
      ),
    );
  }

  void _showMemberInformation() {
    final member = widget.member;
    if (member == null) return;

    _openInformationPage(
      title: 'Contact info',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 24),
          Center(child: _avatar(isGroup: false, name: member.name, radius: 58)),
          const SizedBox(height: 16),
          Center(
            child: Text(
              member.name,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          Center(child: Text('${member.status} \u00B7 $_dummyPresenceLabel')),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Column(
                children: [
                  IconButton(
                    onPressed: () => _showMessage('Audio calls coming soon'),
                    icon: Icon(
                      Icons.call_outlined,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Theme.of(context).colorScheme.onSurface
                          : null,
                    ),
                  ),
                  const Text('Audio'),
                ],
              ),
              Column(
                children: [
                  IconButton(
                    onPressed: () => _showMessage('Video calls coming soon'),
                    icon: Icon(
                      Icons.videocam_outlined,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Theme.of(context).colorScheme.onSurface
                          : null,
                    ),
                  ),
                  const Text('Video'),
                ],
              ),
              Column(
                children: [
                  IconButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _showContactInformation();
                    },
                    icon: Icon(
                      Icons.search,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Theme.of(context).colorScheme.onSurface
                          : null,
                    ),
                  ),
                  const Text('Search'),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          if (member.email.isNotEmpty)
            ListTile(
              leading: Icon(
                Icons.email_outlined,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : null,
              ),
              title: const Text('Email'),
              subtitle: Text(member.email),
            ),
          if (member.phone.isNotEmpty)
            ListTile(
              leading: Icon(
                Icons.phone_outlined,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : null,
              ),
              title: const Text('Phone'),
              subtitle: Text(member.phone),
            ),
          if (member.groupName.isNotEmpty)
            ListTile(
              leading: Icon(
                Icons.groups_outlined,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : null,
              ),
              title: const Text('Group'),
              subtitle: Text(member.groupName),
            ),
        ],
      ),
    );
  }

  void _showContactInformation() {
    if (widget.group != null) {
      _showGroupInformation();
      return;
    }

    if (widget.member != null) {
      _showMemberInformation();
      return;
    }

    final phone = widget.contact.id.startsWith('saved:')
        ? widget.contact.id.substring('saved:'.length)
        : '';

    _openInformationPage(
      title: 'Contact info',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 24),
          Center(
            child: _avatar(
              isGroup: false,
              name: widget.contact.name,
              radius: 58,
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              widget.contact.name,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          const Center(child: Text('Saved local contact')),
          const SizedBox(height: 20),
          const Divider(),
          if (phone.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.phone_outlined),
              title: const Text('Phone'),
              subtitle: Text(phone),
            ),
        ],
      ),
    );
  }

  Widget _avatar({
    required bool isGroup,
    required String name,
    required double radius,
  }) {
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '?' : trimmed.characters.first;
    const teal = AppColors.accent;
    return CircleAvatar(
      radius: radius,
      backgroundColor: teal.withValues(alpha: 0.15),
      child: isGroup
          ? Icon(Icons.groups, color: teal, size: radius)
          : Text(
              initial.toUpperCase(),
              style: TextStyle(
                color: teal,
                fontSize: radius * 0.8,
                fontWeight: FontWeight.w600,
              ),
            ),
    );
  }
}

class _VoiceMessagePlayback extends StatefulWidget {
  const _VoiceMessagePlayback({required this.bytes});

  final Uint8List bytes;

  @override
  State<_VoiceMessagePlayback> createState() => _VoiceMessagePlaybackState();
}

class _VoiceMessagePlaybackState extends State<_VoiceMessagePlayback> {
  AudioPlayer? _player;
  StreamSubscription<void>? _completionSubscription;
  bool _isPlaying = false;

  @override
  void dispose() {
    unawaited(_completionSubscription?.cancel());
    if (_player != null) unawaited(_player!.dispose());
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    try {
      final player = _player ??= AudioPlayer();
      _completionSubscription ??= player.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _isPlaying = false);
      });
      if (_isPlaying) {
        await player.stop();
        if (mounted) setState(() => _isPlaying = false);
      } else {
        await player.play(BytesSource(widget.bytes, mimeType: 'audio/wav'));
        if (mounted) setState(() => _isPlaying = true);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play voice message: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: _isPlaying ? 'Pause voice message' : 'Play voice message',
          onPressed: _togglePlayback,
          icon: Icon(
            _isPlaying ? Icons.stop_circle_outlined : Icons.play_circle,
          ),
        ),
        Text('Voice message', style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}
