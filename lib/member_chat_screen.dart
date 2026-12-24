import 'services/chat_membership_service.dart';

import 'dart:async';

import 'chat_custom_sticker_store.dart';
import 'chat_custom_sticker_editor.dart';
import 'chat_photo_editor.dart';

import 'package:image/image.dart' as photo_img;

import 'chat_sticker_store.dart';
import 'services/chat_giphy_service.dart';
import 'chat_giphy_panel.dart';
import 'chat_group_store.dart';
import 'chat_contact_store.dart';

import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'chat_settings_store.dart';

import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material;

import 'chat_call_screen.dart';
import 'chat_contact_details_screen.dart';
import 'chat_media_screen.dart';
import 'chat_starred_messages_screen.dart';
import 'chat_forward_screen.dart';
import 'chat_forward_contact_service.dart';
import 'chat_theme_store.dart';
import 'chat_theme_screen.dart';
import 'chat_wallpaper_store.dart';
import 'chat_block_store.dart';
import 'chat_export_service.dart';
import 'chat_share_service.dart';

import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'inline_voice_recorder.dart';
import 'voice_message_player.dart';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';

import 'dart:typed_data';

import 'package:flutter/services.dart'
    show
        Clipboard,
        ClipboardData,
        LogicalKeyboardKey,
        HardwareKeyboard,
        KeyDownEvent;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import 'package:camera/camera.dart';

import 'chat_camera_screen.dart';

import 'app_settings.dart';
import 'member_chat_contact.dart';
import 'chat_profile_avatar.dart';
import 'mock_chat_store.dart';
import 'chat_message_info_screen.dart';
import 'chat_transliteration_service.dart';

class MemberChatScreen extends StatefulWidget {
  final int memberId;
  final int groupId;
  final String memberName;
  final MemberChatContact contact;
  final Future<List<MemberChatContact>> Function()? forwardContactsProvider;
  final String? conversationIdOverride;
  final String Function(String value)? translate;
  final Future<void> Function()? onOpenContactDetails;
  final Future<int?> Function(List<MemberChatMessage> messages)?
  onForwardMessages;
  final ChatDeliveryStatus Function()? deliveryStatusProvider;
  final bool isAdmin;

  const MemberChatScreen({
    super.key,
    required this.memberId,
    required this.groupId,
    required this.memberName,
    required this.contact,
    this.forwardContactsProvider,
    this.conversationIdOverride,
    this.translate,
    this.onOpenContactDetails,
    this.onForwardMessages,
    this.deliveryStatusProvider,
    this.isAdmin = false,
  });

  @override
  State<MemberChatScreen> createState() => _MemberChatScreenState();
}

class _MemberChatScreenState extends State<MemberChatScreen> {
  final _controller = TextEditingController();
  final _chatSearchController = TextEditingController();

  bool _chatSearchOpen = false;
  String _chatSearchQuery = '';
  final _messageFocus = FocusNode();
  bool _emojiPanelOpen = false;
  bool _voiceRecordingOpen = false;
  int _emojiTab = 0;
  int _customStickerRevision = 0;
  bool _openMyStickers = false;
  VoidCallback? _openEmojiSearch;
  final _scrollController = ItemScrollController();
  final _store = MockChatStore.instance;

  String _tr(String value) =>
      widget.translate?.call(value) ?? AppSettings.instance.tr(value);

  bool _isBlocked = false;
  bool _blockLoading = true;
  bool _blockSaving = false;

  StreamSubscription<bool>? _membershipSubscription;

  bool _membershipLoading = false;
  bool _membershipAllowed = true;
  bool _membershipError = false;

  bool get _chatRestricted =>
      _isBlocked ||
      _blockLoading ||
      _blockSaving ||
      _membershipLoading ||
      !_membershipAllowed;

  void _watchChatMembership() {
    if (!_conversationId.startsWith('fb:')) return;

    _membershipLoading = true;
    _membershipAllowed = false;

    _membershipSubscription =
        ChatMembershipService.watchAccess(
          otherEmail: _conversationId.substring(3),
          isAdmin: widget.isAdmin,
        ).listen(
          (allowed) {
            if (!mounted) return;

            setState(() {
              _membershipLoading = false;
              _membershipAllowed = allowed;
              _membershipError = false;

              if (!allowed) {
                _emojiPanelOpen = false;
              }
            });

            if (!allowed) {
              _messageFocus.unfocus();
            }
          },
          onError: (Object error) {
            if (!mounted) return;

            setState(() {
              _membershipLoading = false;
              _membershipAllowed = false;
              _membershipError = true;
              _emojiPanelOpen = false;
            });

            _messageFocus.unfocus();
            debugPrint('Chat membership: $error');
          },
        );
  }

  late final String _conversationId;

  ChatThemeOption _chatTheme = ChatThemeStore.find('default');
  bool _chatThemeLoading = true;
  bool _chatThemeSaving = false;
  Uint8List? _chatWallpaper;

  @override
  void initState() {
    super.initState();

    _conversationId =
        widget.conversationIdOverride ??
        _store.conversationKey(
          memberId: widget.memberId,
          contactId: widget.contact.id,
        );
    _store.markConversationRead(
      groupId: widget.groupId,
      conversationId: _conversationId,
      readerId: widget.memberId,
    );
    if (_conversationId.startsWith('fb:')) {
      _store.openFbChat(_conversationId);
      _watchChatMembership();
    }
    _loadChatTheme();
    _loadBlockedStatus();
    _loadTypingLanguage();
  }

  final stt.SpeechToText _typingSpeech = stt.SpeechToText();

  Future<void> _startVoiceTyping() async {
    if (_chatRestricted ||
        _selectionMode ||
        _voiceRecordingOpen ||
        _isEditingMessage) {
      return;
    }

    final draft = _controller.text.trimRight();

    final language = switch (_typingLanguage) {
      'Tamil' => 'ta',
      'Sinhala' => 'si',
      'Tanglish' => 'ta',
      _ => 'en',
    };

    _messageFocus.unfocus();

    setState(() {
      _emojiPanelOpen = false;
      _emojiTab = 0;
      _openEmojiSearch = null;
    });

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ChatVoiceTypingDialog(
        speech: _typingSpeech,
        language: language,
        tanglish: _typingLanguage == 'Tanglish',
      ),
    );

    if (!mounted ||
        result == null ||
        result.trim().isEmpty ||
        _chatRestricted ||
        _selectionMode ||
        _voiceRecordingOpen ||
        _isEditingMessage) {
      return;
    }

    final text = draft.isEmpty ? result : '$draft $result';

    setState(() {
      _controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    });
  }

  String _typingLanguage = 'English';

  Future<void> _loadTypingLanguage() async {
    try {
      final language = await ChatSettingsStore.getLanguage(
        memberId: widget.memberId,
        groupId: widget.groupId,
        contactId: widget.contact.id,
      );
      if (mounted) setState(() => _typingLanguage = language);
    } catch (_) {
      /* Keep default language. */
    }
  }

  Future<void> _chooseTypingLanguage() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(_tr('Typing language')),
        children: [
          for (final language in ChatSettingsStore.languages)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, language),
              child: Text(language),
            ),
        ],
      ),
    );
    if (!mounted || selected == null || _chatRestricted) return;
    try {
      await ChatSettingsStore.setLanguage(
        memberId: widget.memberId,
        groupId: widget.groupId,
        contactId: widget.contact.id,
        language: selected,
      );
      if (mounted) setState(() => _typingLanguage = selected);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_tr('Could not update chat'))));
      }
    }
  }

  @override
  void dispose() {
    _membershipSubscription?.cancel();

    if (_conversationId.startsWith('fb:')) {
      _store.closeFbChat(_conversationId);
    }
    _typingSpeech.cancel();
    _controller.dispose();
    _chatSearchController.dispose();

    _messageFocus.dispose();
    super.dispose();
  }

  void _sendMessage() {
    if (_chatRestricted || _selectionMode || _voiceRecordingOpen) return;

    if (_isEditingMessage) {
      _saveEditedMessage();
      return;
    }
    final text = ChatTransliterationService.convert(
      _controller.text.trim(),
      _typingLanguage,
    );

    if (text.isEmpty) return;

    _store.sendText(
      groupId: widget.groupId,
      senderId: widget.memberId,
      senderName: widget.memberName,
      conversationId: _conversationId,
      text: text,
      deliveryStatus:
          widget.deliveryStatusProvider?.call() ?? ChatDeliveryStatus.sent,
      replyToMessageId: _findReplyMessage(_replyToMessageId)?.id,
    );

    _controller.clear();

    setState(() {
      _replyToMessageId = null;
      _selectedMessageIds.clear();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.isAttached) return;

      _scrollController.scrollTo(
        index: 0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  final _searchScrollController = ItemScrollController();
  int _searchResultIndex = 0;

  List<int> get _searchMatches {
    final query = _chatSearchQuery.trim();

    if (query.isEmpty) return [];

    final pattern = RegExp(RegExp.escape(query), caseSensitive: false);

    final messages = _store
        .messagesFor(
          groupId: widget.groupId,
          conversationId: _conversationId,
          viewerId: widget.memberId,
        )
        .reversed
        .toList();

    return [
      for (int i = 0; i < messages.length; i++)
        if (messages[i].type == ChatMessageType.text &&
            pattern.hasMatch(messages[i].content))
          i,
    ];
  }

  void _scrollToSearchResult() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chatSearchOpen) return;

      final matches = _searchMatches;

      if (matches.isEmpty || !_searchScrollController.isAttached) {
        return;
      }

      final index = _searchResultIndex.clamp(0, matches.length - 1).toInt();

      _searchScrollController.scrollTo(
        index: matches[index],
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        alignment: 0.35,
      );
    });
  }

  void _moveSearchResult(int direction) {
    final matches = _searchMatches;

    if (matches.isEmpty) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _searchResultIndex = (_searchResultIndex + direction)
          .clamp(0, matches.length - 1)
          .toInt();
    });

    _scrollToSearchResult();
  }

  bool _isSelectedSearchMessage(MemberChatMessage message) {
    if (!_chatSearchOpen) return false;

    final matches = _searchMatches;

    if (matches.isEmpty) return false;

    final messages = _store
        .messagesFor(
          groupId: widget.groupId,
          conversationId: _conversationId,
          viewerId: widget.memberId,
        )
        .reversed
        .toList();

    final index = _searchResultIndex.clamp(0, matches.length - 1).toInt();

    return messages[matches[index]].id == message.id;
  }

  int get _chatSearchCount {
    final query = _chatSearchQuery.trim();

    if (query.isEmpty) return 0;

    final pattern = RegExp(RegExp.escape(query), caseSensitive: false);

    return _store
        .messagesFor(
          groupId: widget.groupId,
          conversationId: _conversationId,
          viewerId: widget.memberId,
        )
        .where(
          (message) =>
              message.type == ChatMessageType.text &&
              pattern.hasMatch(message.content),
        )
        .length;
  }

  void _openChatSearch() {
    _messageFocus.unfocus();

    setState(() {
      _emojiPanelOpen = false;
      _chatSearchOpen = true;
    });
  }

  void _closeChatSearch() {
    _chatSearchController.clear();
    FocusScope.of(context).unfocus();

    setState(() {
      _chatSearchOpen = false;
      _chatSearchQuery = '';
    });
  }

  Widget _buildSearchText(MemberChatMessage message) {
    final colors = Theme.of(context).colorScheme;
    final text = message.content;
    final query = _chatSearchQuery.trim();

    final style = TextStyle(color: colors.onSurface, fontSize: 14);

    if (!_chatSearchOpen || query.isEmpty) {
      return Text(text, style: style);
    }

    final matches = RegExp(
      RegExp.escape(query),
      caseSensitive: false,
    ).allMatches(text);

    final spans = <TextSpan>[];
    int start = 0;

    for (final match in matches) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }

      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: const TextStyle(
            backgroundColor: Color(0xFFFFE082),
            color: Colors.black,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

      start = match.end;
    }

    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }

    return Text.rich(TextSpan(style: style, children: spans));
  }

  Future<void> _loadBlockedStatus() async {
    try {
      final blocked = await ChatBlockStore.isBlocked(
        memberId: widget.memberId,
        contactId: widget.contact.id,
      );

      if (!mounted) return;

      setState(() {
        _isBlocked = blocked;
        _blockLoading = false;
      });
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not load blocked status');
      }
    }
  }

  Future<void> _toggleChatBlock() async {
    if (_blockSaving ||
        _blockLoading ||
        widget.contact.type == ChatContactType.group) {
      return;
    }

    final shouldBlock = !_isBlocked;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          '${_tr(shouldBlock ? 'Block' : 'Unblock')} ${_displayContact.name}?',
        ),
        content: Text(
          _tr(
            shouldBlock
                ? 'You will not be able to send messages or make calls to this contact.'
                : 'You will be able to send messages and make calls to this contact again.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(false);
            },
            child: Text(_tr('Cancel')),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(
              _tr(shouldBlock ? 'Block' : 'Unblock'),
              style: TextStyle(
                color: shouldBlock ? Colors.red : const Color(0xFF1B9A85),
              ),
            ),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    _messageFocus.unfocus();

    setState(() {
      _blockSaving = true;
      _emojiPanelOpen = false;
      _voiceRecordingOpen = false;
    });

    try {
      await ChatBlockStore.setBlocked(
        memberId: widget.memberId,
        contactId: widget.contact.id,
        blocked: shouldBlock,
      );

      if (!mounted) return;

      setState(() {
        _isBlocked = shouldBlock;
      });

      _showComingSoon(shouldBlock ? 'Contact blocked' : 'Contact unblocked');
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not update blocked status');
      }
    } finally {
      if (mounted) {
        setState(() {
          _blockSaving = false;
        });
      }
    }
  }

  MemberChatContact? _updatedProfile;

  MemberChatContact get _displayContact => _updatedProfile ?? widget.contact;

  Future<void> _refreshContactProfile() async {
    final contact = widget.contact;

    try {
      MemberChatContact? updated;

      if (contact.id.startsWith('group:custom:')) {
        final groups = await ChatGroupStore.load(
          memberId: widget.memberId,
          classGroupId: widget.groupId,
        );

        for (final group in groups) {
          if (group.id == contact.id) {
            updated = MemberChatContact(
              id: contact.id,
              name: group.name,
              type: contact.type,
              photoBase64: group.photoBase64,
              photoUrl: contact.photoUrl,
            );
            break;
          }
        }
      } else if (contact.id.startsWith('saved:')) {
        final contacts = await ChatContactStore.load(widget.memberId);

        final phone = ChatContactStore.normalizePhone(contact.id.substring(6));

        for (final person in contacts) {
          if (ChatContactStore.normalizePhone(person.phone) == phone) {
            updated = MemberChatContact(
              id: contact.id,
              name: person.name,
              type: contact.type,
              photoBase64: person.photoBase64,
              photoUrl: contact.photoUrl,
            );
            break;
          }
        }
      }

      if (!mounted || widget.contact.id != contact.id) return;

      if (updated != null) {
        setState(() => _updatedProfile = updated);
      }
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not refresh profile');
      }
    }
  }

  Future<void> _openContactDetails() async {
    final onOpenContactDetails = widget.onOpenContactDetails;
    if (onOpenContactDetails != null) {
      await onOpenContactDetails();
      return;
    }

    final messages = _store.messagesFor(
      groupId: widget.groupId,
      conversationId: _conversationId,
      viewerId: widget.memberId,
    );

    final mediaCount = messages
        .where((message) => message.attachmentBytes != null)
        .length;

    final selected = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (pageContext) => ChatContactDetailsScreen(
          ownerMemberId: widget.memberId,
          classGroupId: widget.groupId,
          contact: _displayContact,
          mediaCount: mediaCount,
          isBlocked: _chatRestricted,
          onAction: (action) {
            Navigator.of(pageContext).pop(action);
          },
        ),
      ),
    );

    if (!mounted) return;

    if (selected == 'profile_removed') {
      Navigator.of(context).pop();
      return;
    }

    await _refreshContactProfile();

    if (!mounted || selected == null) return;

    switch (selected) {
      case 'audio':
      case 'video':
        if (_chatRestricted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatCallScreen(
              contactName: _displayContact.name,
              isVideoCall: selected == 'video',
            ),
          ),
        );
        break;

      case 'search':
      case 'media':
        await _handleChatMenu(selected);
        break;

      case 'starred':
        await _openStarredMessages();
        break;

      case 'export':
        await _exportChat();
        break;

      case 'clear':
        await _clearChat();
        break;

      case 'theme':
        await _openChatTheme();
        break;

      case 'block':
        await _toggleChatBlock();
        break;
    }
  }

  Future<void> _loadChatTheme() async {
    try {
      final theme = await ChatThemeStore.load(
        memberId: widget.memberId,
        groupId: widget.groupId,
        conversationId: _conversationId,
      );

      final wallpaper = await ChatWallpaperStore.load(
        memberId: widget.memberId,
        groupId: widget.groupId,
        conversationId: _conversationId,
      );

      if (!mounted) return;

      setState(() {
        _chatTheme = theme;
        _chatWallpaper = wallpaper;
        _chatThemeLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _chatThemeLoading = false;
      });

      _showComingSoon('Could not load chat theme');
    }
  }

  Future<void> _openChatTheme() async {
    if (_chatThemeLoading || _chatThemeSaving) return;

    _messageFocus.unfocus();

    setState(() {
      _chatThemeSaving = true;
    });

    try {
      final selected = await Navigator.of(context).push<ChatThemeResult>(
        MaterialPageRoute<ChatThemeResult>(
          builder: (_) => ChatThemeScreen(
            currentTheme: _chatTheme,
            currentWallpaper: _chatWallpaper,
            translate: _tr,
          ),
        ),
      );

      if (!mounted || selected == null) return;

      await ChatThemeStore.save(
        memberId: widget.memberId,
        groupId: widget.groupId,
        conversationId: _conversationId,
        themeId: selected.theme.id,
      );

      if (selected.wallpaper == null) {
        await ChatWallpaperStore.remove(
          memberId: widget.memberId,
          groupId: widget.groupId,
          conversationId: _conversationId,
        );
      } else {
        await ChatWallpaperStore.save(
          memberId: widget.memberId,
          groupId: widget.groupId,
          conversationId: _conversationId,
          bytes: selected.wallpaper!,
        );
      }

      if (!mounted) return;

      setState(() {
        _chatTheme = selected.theme;
        _chatWallpaper = selected.wallpaper;
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_tr('Chat theme updated'))));
    } catch (_) {
      if (mounted) {
        await _loadChatTheme();

        if (mounted) {
          _showComingSoon('Could not save all chat theme settings');
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _chatThemeSaving = false;
        });
      }
    }
  }

  Widget _buildWallpaperBackground({
    required Widget child,
    required bool isDark,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _chatTheme.background(isDark),
        image: _chatWallpaper == null
            ? null
            : DecorationImage(
                image: MemoryImage(_chatWallpaper!),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                  isDark
                      ? Colors.black.withValues(alpha: 0.35)
                      : Colors.white.withValues(alpha: 0.12),
                  BlendMode.srcOver,
                ),
              ),
      ),
      child: child,
    );
  }

  Future<void> _openChatMedia() async {
    _messageFocus.unfocus();

    final messages = _store.messagesFor(
      groupId: widget.groupId,
      conversationId: _conversationId,
      viewerId: widget.memberId,
    );

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatMediaScreen(
          messages: messages,
          onPreview: _previewImage,
          onDownload: _downloadAttachment,
          translate: _tr,
        ),
      ),
    );
  }

  Future<void> _handleChatMenu(String option) async {
    if (option == 'more') {
      await _showMoreChatMenu();
      return;
    }

    switch (option) {
      case 'contact':
        await _openContactDetails();
        break;
      case 'search':
        _openChatSearch();
        break;
      case 'media':
        await _openChatMedia();
        break;
    }
  }

  Future<void> _openStarredMessages() async {
    _messageFocus.unfocus();

    setState(() {
      _emojiPanelOpen = false;
      _selectedMessageIds.clear();
    });

    final messageId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => ChatStarredMessagesScreen(
          memberId: widget.memberId,
          groupId: widget.groupId,
          conversationId: _conversationId,
          contactName: _displayContact.name,
          translate: _tr,
        ),
      ),
    );

    if (!mounted || messageId == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _jumpToOriginalMessage(messageId);
    });
  }

  Future<void> _showMoreChatMenu() async {
    final width = MediaQuery.of(context).size.width;

    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(width - 220, 55, 8, 0),
      items: [
        PopupMenuItem(value: 'starred', child: Text(_tr('Starred messages'))),
        PopupMenuItem(value: 'theme', child: Text(_tr('Chat theme'))),
        if (widget.contact.type != ChatContactType.group)
          PopupMenuItem(
            value: 'block',
            enabled: !_blockLoading && !_blockSaving,
            child: Text(_tr(_isBlocked ? 'Unblock' : 'Block')),
          ),
        PopupMenuItem(value: 'clear', child: Text(_tr('Clear chat'))),
        PopupMenuItem(value: 'export', child: Text(_tr('Export chat'))),
      ],
    );

    if (!mounted || selected == null) return;

    switch (selected) {
      case 'theme':
        await _openChatTheme();
        break;
      case 'block':
        await _toggleChatBlock();
        break;
      case 'starred':
        await _openStarredMessages();
        break;
      case 'clear':
        await _clearChat();
        break;
      case 'export':
        await _exportChat();
        break;
    }
  }

  bool _exportingChat = false;

  Future<void> _exportChat() async {
    if (_exportingChat) return;

    final messages = _store.messagesFor(
      groupId: widget.groupId,
      conversationId: _conversationId,
      viewerId: widget.memberId,
    );

    if (messages.isEmpty) {
      _showComingSoon('No messages to export');
      return;
    }

    _messageFocus.unfocus();

    setState(() {
      _exportingChat = true;
      _emojiPanelOpen = false;
    });

    try {
      final includeMedia = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_tr('Export chat')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_tr('Choose how you want to export your chat history.')),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.description_outlined,
                  color: Color(0xFF1B9A85),
                  size: 30,
                ),
                title: Text(_tr('Without media')),
                subtitle: Text(
                  _tr('Export chat history as a text file (.txt)'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(dialogContext).pop(false);
                },
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.folder_zip_outlined,
                  color: Color(0xFF1B9A85),
                  size: 30,
                ),
                title: Text(_tr('Include media')),
                subtitle: Text(_tr('Export messages and attachments (.zip)')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(dialogContext).pop(true);
                },
              ),
              const SizedBox(height: 8),
              Text(
                _tr('Exported files are not password protected.'),
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
              child: Text(_tr('Cancel')),
            ),
          ],
        ),
      );

      if (!mounted || includeMedia == null) return;

      final currentMessages = _store.messagesFor(
        groupId: widget.groupId,
        conversationId: _conversationId,
        viewerId: widget.memberId,
      );

      if (currentMessages.isEmpty) {
        _showComingSoon('No messages to export');
        return;
      }

      if (includeMedia) {
        final totalBytes = currentMessages.fold<int>(
          0,
          (total, message) => total + (message.attachmentBytes?.length ?? 0),
        );

        if (totalBytes > ChatExportService.maxMediaBytes) {
          _showComingSoon('Media export exceeds 50 MB. Choose Without media.');
          return;
        }
      }

      final result = ChatExportService.createExport(
        contactName: _displayContact.name,
        messages: currentMessages,
        includeMedia: includeMedia,
      );

      if (!mounted) return;

      await FilePicker.saveFile(
        fileName: result.fileName,
        bytes: result.bytes,
        dialogTitle: _tr('Export chat'),
      );
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not export chat');
      }
    } finally {
      if (mounted) {
        setState(() {
          _exportingChat = false;
        });
      }
    }
  }

  Future<void> _clearChat() async {
    final messages = _store.messagesFor(
      groupId: widget.groupId,
      conversationId: _conversationId,
      viewerId: widget.memberId,
    );

    if (messages.isEmpty) {
      _showComingSoon('No messages to clear');
      return;
    }

    _messageFocus.unfocus();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('Clear this chat?')),
        content: Text(
          _tr(
            'All messages and attachments will be cleared from your chat history. This action cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(false);
            },
            child: Text(_tr('Cancel')),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(
              _tr('Clear chat'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    _chatSearchController.clear();

    setState(() {
      _chatSearchOpen = false;
      _chatSearchQuery = '';
      _searchResultIndex = 0;
      _emojiPanelOpen = false;
      _voiceRecordingOpen = false;
    });

    _store.clearChat(
      memberId: widget.memberId,
      groupId: widget.groupId,
      conversationId: _conversationId,
    );

    _showComingSoon('Chat cleared successfully');
  }

  String _membershipText(String en, String ta, String si) {
    if (AppSettings.instance.isTamil) return ta;
    if (AppSettings.instance.isSinhala) return si;
    return en;
  }

  Widget _buildMembershipComposer() {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      color: colors.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_membershipLoading)
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(Icons.lock_outline, size: 32, color: colors.onSurfaceVariant),
          const SizedBox(height: 10),
          Text(
            _membershipLoading
                ? _membershipText(
                    'Checking membership',
                    'à®‰à®±à¯à®ªà¯à®ªà®¿à®©à®°à¯ à®¨à®¿à®²à¯ˆ à®šà®°à®¿à®ªà®¾à®°à¯à®•à¯à®•à®ªà¯à®ªà®Ÿà¯à®•à®¿à®±à®¤à¯',
                    'à·ƒà·à¶¸à·à¶¢à·’à¶šà¶­à·Šà·€à¶º à¶´à¶»à·“à¶šà·Šà·‚à· à¶šà¶»à¶¸à·’à¶±à·Š',
                  )
                : _membershipText(
                    'Messaging unavailable',
                    'à®šà¯†à®¯à¯à®¤à®¿ à®…à®©à¯à®ªà¯à®ª à®®à¯à®Ÿà®¿à®¯à®¾à®¤à¯',
                    'à¶´à¶«à·’à·€à·’à¶© à¶ºà·à·€à·’à¶º à¶±à·œà·„à·à¶š',
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
          if (!_membershipLoading) ...[
            const SizedBox(height: 8),
            Text(
              _membershipError
                  ? _membershipText(
                      'Unable to verify membership. Please check your connection.',
                      'à®‰à®±à¯à®ªà¯à®ªà®¿à®©à®°à¯ à®¨à®¿à®²à¯ˆà®¯à¯ˆ à®‰à®±à¯à®¤à®¿à®ªà¯à®ªà®Ÿà¯à®¤à¯à®¤ à®®à¯à®Ÿà®¿à®¯à®µà®¿à®²à¯à®²à¯ˆ. à®‡à®£à¯ˆà®¯ à®‡à®£à¯ˆà®ªà¯à®ªà¯ˆà®šà¯ à®šà®°à®¿à®ªà®¾à®°à¯à®•à¯à®•à®µà¯à®®à¯.',
                      'à·ƒà·à¶¸à·à¶¢à·’à¶šà¶­à·Šà·€à¶º à¶­à·„à·€à·”à¶»à·” à¶šà·… à¶±à·œà·„à·à¶š. à¶…à¶±à·Šà¶­à¶»à·Šà¶¢à·à¶½ à·ƒà¶¸à·Šà¶¶à¶±à·Šà¶°à¶­à·à·€à¶º à¶´à¶»à·“à¶šà·Šà·‚à· à¶šà¶»à¶±à·Šà¶±.',
                    )
                  : _membershipText(
                      'An active and verified class membership is required to send messages.',
                      'à®šà¯†à®¯à¯à®¤à®¿à®•à®³à¯ˆ à®…à®©à¯à®ªà¯à®ª à®‰à®±à¯à®¤à®¿à®ªà¯à®ªà®Ÿà¯à®¤à¯à®¤à®ªà¯à®ªà®Ÿà¯à®Ÿ à®µà®•à¯à®ªà¯à®ªà¯ à®‰à®±à¯à®ªà¯à®ªà®¿à®©à®°à¯ à®¨à®¿à®²à¯ˆ à®…à®µà®šà®¿à®¯à®®à¯.',
                      'à¶´à¶«à·’à·€à·’à¶© à¶ºà·à·€à·“à¶¸à¶§ à¶­à·„à·€à·”à¶»à·” à¶šà·… à·ƒà¶šà·Šâ€à¶»à·“à¶º à¶´à¶±à·Šà¶­à·’ à·ƒà·à¶¸à·à¶¢à·’à¶šà¶­à·Šà·€à¶ºà¶šà·Š à¶…à·€à·à·Šâ€à¶º à·€à·š.',
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBlockedComposer() {
    if (_membershipLoading || !_membershipAllowed) {
      return _buildMembershipComposer();
    }

    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      color: colors.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_blockLoading || _blockSaving) ...[
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(height: 10),
            Text(_tr('Checking blocked status')),
            if (_blockLoading)
              TextButton(
                onPressed: _loadBlockedStatus,
                child: Text(_tr('Retry')),
              ),
          ] else ...[
            Icon(Icons.block, size: 30, color: colors.onSurfaceVariant),
            const SizedBox(height: 8),
            Text(
              _tr('You blocked this contact'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _tr('Unblock to send messages and make calls.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _toggleChatBlock,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF1B9A85),
                  side: const BorderSide(color: Color(0xFF1B9A85)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(_tr('Unblock')),
              ),
            ),
          ],
        ],
      ),
    );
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

    return flutter_material.PopScope<Object?>(
      canPop:
          !_selectionMode &&
          !_chatSearchOpen &&
          !_emojiPanelOpen &&
          !_voiceRecordingOpen &&
          !_isEditingMessage &&
          _replyToMessageId == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _handleChatBack();
        }
      },
      child: Scaffold(
        backgroundColor: _chatTheme.background(isDark),
        appBar: _selectionMode
            ? _buildSelectionAppBar()
            : _chatSearchOpen
            ? AppBar(
                automaticallyImplyLeading: false,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: _tr('Close search'),
                  onPressed: _closeChatSearch,
                ),
                title: TextField(
                  controller: _chatSearchController,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: _tr('Search messages'),
                    border: InputBorder.none,
                  ),
                  onChanged: (value) {
                    setState(() {
                      _chatSearchQuery = value;
                      _searchResultIndex = 0;
                    });
                    _scrollToSearchResult();
                  },
                ),
                actions: [
                  IconButton(
                    tooltip: _tr('Previous match'),
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: _chatSearchCount > 0
                        ? () => _moveSearchResult(1)
                        : null,
                  ),
                  IconButton(
                    tooltip: _tr('Next match'),
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: _chatSearchCount > 0
                        ? () => _moveSearchResult(-1)
                        : null,
                  ),
                  IconButton(
                    tooltip: _tr('Clear search'),
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _chatSearchController.clear();
                      setState(() {
                        _chatSearchQuery = '';
                      });
                    },
                  ),
                ],
              )
            : AppBar(
                titleSpacing: 0,
                actions: [
                  IconButton(
                    tooltip: _tr('Video call'),
                    iconSize: 26,
                    icon: const Icon(Icons.videocam_outlined),
                    onPressed: _chatRestricted
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ChatCallScreen(
                                  contactName: _displayContact.name,
                                  isVideoCall: true,
                                ),
                              ),
                            );
                          },
                  ),
                  IconButton(
                    tooltip: _tr('Audio call'),
                    iconSize: 24,
                    icon: const Icon(Icons.call_outlined),
                    onPressed: _chatRestricted
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ChatCallScreen(
                                  contactName: _displayContact.name,
                                  isVideoCall: false,
                                ),
                              ),
                            );
                          },
                  ),
                  PopupMenuButton<String>(
                    tooltip: _tr('More options'),
                    icon: const Icon(Icons.more_vert),
                    onSelected: _handleChatMenu,
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'contact',
                        child: Text(_tr('View contact')),
                      ),
                      PopupMenuItem(
                        value: 'search',
                        child: Text(_tr('Search')),
                      ),
                      PopupMenuItem(
                        value: 'media',
                        child: Text(_tr('Media, links and docs')),
                      ),
                      PopupMenuItem(
                        value: 'more',
                        child: Row(
                          children: [
                            Expanded(child: Text(_tr('More'))),
                            const Icon(Icons.chevron_right, size: 20),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                title: InkWell(
                  onTap: _openContactDetails,
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    children: [
                      ChatProfileAvatar(
                        name: _displayContact.name,
                        photoBase64: _displayContact.photoBase64,
                        photoUrl: _displayContact.photoUrl,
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
                              _displayContact.name,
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
              ),
        body: _buildWallpaperBackground(
          isDark: isDark,
          child: SafeArea(
            child: Column(
              children: [
                if (!_chatSearchOpen)
                  ListenableBuilder(
                    listenable: _store,
                    builder: (context, child) => _buildPinnedMessageBanner(),
                  ),
                if (_chatSearchOpen)
                  ListenableBuilder(
                    listenable: _store,
                    builder: (context, child) {
                      final count = _chatSearchCount;

                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 16,
                        ),
                        color: colors.surface,
                        child: Text(
                          _chatSearchQuery.trim().isEmpty
                              ? _tr('Search messages')
                              : count == 0
                              ? _tr('No matches found')
                              : '${_searchResultIndex.clamp(0, count - 1) + 1} ${_tr('of')} $count ${_tr('matches')}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: _store,
                    builder: (context, child) {
                      final messages = _store.messagesFor(
                        groupId: widget.groupId,
                        conversationId: _conversationId,
                        viewerId: widget.memberId,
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
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      Widget buildMessageItem(BuildContext context, int index) {
                        final message = messages[messages.length - 1 - index];

                        final messageIndex = messages.length - 1 - index;

                        final date = message.sentAt.toLocal();

                        final previousDate = messageIndex > 0
                            ? messages[messageIndex - 1].sentAt.toLocal()
                            : null;

                        final showDate =
                            previousDate == null ||
                            date.year != previousDate.year ||
                            date.month != previousDate.month ||
                            date.day != previousDate.day;

                        if (!showDate) {
                          return _buildMessage(message);
                        }

                        final now = DateTime.now();
                        final today = DateTime(now.year, now.month, now.day);
                        final yesterday = DateTime(
                          now.year,
                          now.month,
                          now.day - 1,
                        );

                        final messageDay = DateTime(
                          date.year,
                          date.month,
                          date.day,
                        );

                        final dateLabel = messageDay == today
                            ? _tr('Today')
                            : messageDay == yesterday
                            ? _tr('Yesterday')
                            : DateFormat('dd MMMM yyyy').format(date);

                        return Column(
                          children: [
                            Center(
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  dateLabel,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                            _buildMessage(message),
                          ],
                        );
                      }

                      if (_chatSearchOpen) {
                        return ScrollablePositionedList.builder(
                          itemScrollController: _searchScrollController,
                          reverse: true,
                          padding: const EdgeInsets.all(12),
                          itemCount: messages.length,
                          itemBuilder: buildMessageItem,
                        );
                      }

                      return ScrollablePositionedList.builder(
                        itemScrollController: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.all(12),
                        itemCount: messages.length,
                        itemBuilder: buildMessageItem,
                      );
                    },
                  ),
                ),
                if (!_selectionMode && _isEditingMessage)
                  ListenableBuilder(
                    listenable: _store,
                    builder: (context, child) => _buildEditPreview(),
                  ),
                if (!_selectionMode &&
                    !_chatRestricted &&
                    !_isEditingMessage &&
                    _replyToMessageId != null)
                  ListenableBuilder(
                    listenable: _store,
                    builder: (context, child) => _buildReplyPreview(),
                  ),
                if (!_chatRestricted && !_selectionMode && !_voiceRecordingOpen)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: _isEditingMessage
                              ? null
                              : _startVoiceTyping,
                          icon: const Icon(Icons.mic_none, size: 18),
                          label: Text(_tr('Voice typing')),
                        ),
                        TextButton.icon(
                          onPressed: _chooseTypingLanguage,
                          icon: const Icon(Icons.language, size: 18),
                          label: Text(_typingLanguage),
                        ),
                      ],
                    ),
                  ),
                if (_chatRestricted)
                  _buildBlockedComposer()
                else if (_voiceRecordingOpen)
                  InlineVoiceRecorder(
                    onSend: _sendVoiceRecording,
                    onCancel: _cancelVoiceRecording,
                  )
                else if (!_selectionMode)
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
                                  icon: Icon(
                                    _emojiPanelOpen
                                        ? Icons.keyboard_outlined
                                        : Icons.emoji_emotions_outlined,
                                    color:
                                        widget.isAdmin &&
                                            Theme.of(context).brightness ==
                                                Brightness.dark
                                        ? colors.onSurface
                                        : null,
                                  ),
                                  onPressed: _showEmojiPicker,
                                ),
                                Expanded(
                                  child: Focus(
                                    onKeyEvent: (_, event) {
                                      if (event.logicalKey !=
                                              LogicalKeyboardKey.enter &&
                                          event.logicalKey !=
                                              LogicalKeyboardKey.numpadEnter) {
                                        return KeyEventResult.ignored;
                                      }
                                      if (HardwareKeyboard
                                              .instance
                                              .isShiftPressed ||
                                          (_controller
                                                  .value
                                                  .composing
                                                  .isValid &&
                                              !_controller
                                                  .value
                                                  .composing
                                                  .isCollapsed)) {
                                        return KeyEventResult.ignored;
                                      }
                                      if (event is KeyDownEvent) {
                                        _sendMessage();
                                      }
                                      return KeyEventResult.handled;
                                    },
                                    child: TextField(
                                      controller: _controller,
                                      focusNode: _messageFocus,
                                      onTap: () {
                                        if (_emojiPanelOpen) {
                                          setState(() {
                                            _emojiPanelOpen = false;
                                            _emojiTab = 0;
                                            _openEmojiSearch = null;
                                          });
                                        }
                                      },
                                      minLines: 1,
                                      maxLines: 5,
                                      onChanged: (value) {
                                        final selection = _controller.selection;

                                        if (!_isEditingMessage &&
                                            selection.isCollapsed &&
                                            selection.baseOffset ==
                                                value.length &&
                                            !_controller
                                                .value
                                                .composing
                                                .isValid &&
                                            value.endsWith(' ')) {
                                          final converted =
                                              ChatTransliterationService.convert(
                                                value,
                                                _typingLanguage,
                                              );

                                          if (converted != value) {
                                            _controller
                                                .value = TextEditingValue(
                                              text: converted,
                                              selection:
                                                  TextSelection.collapsed(
                                                    offset: converted.length,
                                                  ),
                                            );
                                          }
                                        }

                                        setState(() {});
                                      },
                                      decoration: InputDecoration(
                                        hintText: switch (_typingLanguage) {
                                          'Tamil' => 'à®šà¯†à®¯à¯à®¤à®¿',
                                          'Sinhala' => 'à¶´à¶«à·’à·€à·’à¶©à¶º',
                                          'Tanglish' => 'Message type pannunga',
                                          _ => 'Message',
                                        },
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        filled: false,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              vertical: 13,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (!_isEditingMessage)
                                  IconButton(
                                    tooltip: _tr('Attachment'),
                                    iconSize: 26,
                                    padding: const EdgeInsets.all(6),
                                    constraints: const BoxConstraints(
                                      minWidth: 38,
                                      minHeight: 48,
                                    ),
                                    icon: Icon(
                                      Icons.attach_file,
                                      color:
                                          widget.isAdmin &&
                                              Theme.of(context).brightness ==
                                                  Brightness.dark
                                          ? colors.onSurface
                                          : null,
                                    ),
                                    onPressed: _showAttachmentMenu,
                                  ),
                                if (!_isEditingMessage)
                                  IconButton(
                                    tooltip: _tr('Camera'),
                                    iconSize: 26,
                                    padding: const EdgeInsets.all(6),
                                    constraints: const BoxConstraints(
                                      minWidth: 38,
                                      minHeight: 48,
                                    ),
                                    icon: Icon(
                                      Icons.camera_alt_outlined,
                                      color:
                                          widget.isAdmin &&
                                              Theme.of(context).brightness ==
                                                  Brightness.dark
                                          ? colors.onSurface
                                          : null,
                                    ),
                                    onPressed: () => _pickAttachment('Camera'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Material(
                          color: teal,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: _tr(
                              _isEditingMessage
                                  ? 'Save edit'
                                  : _controller.text.trim().isEmpty
                                  ? 'Voice message'
                                  : 'Send',
                            ),
                            iconSize: 24,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            color: Colors.white,
                            icon: Icon(
                              _isEditingMessage
                                  ? Icons.check
                                  : _controller.text.trim().isEmpty
                                  ? Icons.mic_none
                                  : Icons.send_rounded,
                            ),
                            onPressed: _isEditingMessage
                                ? (_controller.text.trim().isEmpty
                                      ? null
                                      : _saveEditedMessage)
                                : _controller.text.trim().isEmpty
                                ? _openVoiceRecorder
                                : _sendMessage,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (!_selectionMode && !_chatRestricted && _emojiPanelOpen)
                  _buildEmojiPanel(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _voiceDiscardDialogOpen = false;

  Future<void> _handleChatBack() async {
    if (!mounted) return;

    if (_selectionMode) {
      _clearMessageSelection();
      return;
    }

    if (_chatSearchOpen) {
      _closeChatSearch();
      return;
    }

    if (_emojiPanelOpen) {
      setState(() {
        _emojiPanelOpen = false;
        _openEmojiSearch = null;
      });
      return;
    }

    if (_voiceRecordingOpen) {
      if (_voiceDiscardDialogOpen) return;

      _voiceDiscardDialogOpen = true;

      try {
        final discard = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(_tr('Discard voice recording?')),
            content: Text(
              _tr(
                'Your current voice recording will be lost if you discard it.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(false);
                },
                child: Text(_tr('Keep recording')),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(true);
                },
                child: Text(_tr('Discard')),
              ),
            ],
          ),
        );

        if (mounted && discard == true && _voiceRecordingOpen) {
          _cancelVoiceRecording();
        }
      } finally {
        _voiceDiscardDialogOpen = false;
      }

      return;
    }

    if (_isEditingMessage) {
      _messageFocus.unfocus();
      _cancelEditMessage();
      return;
    }

    if (_replyToMessageId != null) {
      _messageFocus.unfocus();
      _cancelReply();
      return;
    }
  }

  void _showEmojiPicker() {
    if (_chatRestricted || _selectionMode || _voiceRecordingOpen) return;

    if (_emojiPanelOpen) {
      setState(() {
        _emojiPanelOpen = false;
        _openEmojiSearch = null;
        _emojiTab = 0;
      });
      _messageFocus.requestFocus();
    } else {
      _messageFocus.unfocus();
      setState(() {
        _emojiPanelOpen = true;
        _emojiTab = 0;
        _openMyStickers = false;
        _openEmojiSearch = null;
      });
    }
  }

  Widget _buildEmojiSearchBar(
    Config config,
    EmojiViewState state,
    VoidCallback showSearchView,
  ) {
    _openEmojiSearch = showSearchView;
    return const SizedBox.shrink();
  }

  void _deleteEmojiCharacter() {
    final text = _controller.text;
    final selection = _controller.selection;

    if (text.isEmpty) return;

    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;

    if (start != end) {
      _controller.value = TextEditingValue(
        text: text.replaceRange(start, end, ''),
        selection: TextSelection.collapsed(offset: start),
      );
    } else if (start > 0) {
      final before = text.substring(0, start);
      final remaining = before.characters.skipLast(1).toString();

      _controller.value = TextEditingValue(
        text: remaining + text.substring(start),
        selection: TextSelection.collapsed(offset: remaining.length),
      );
    }

    setState(() {});
  }

  Widget _buildEmojiPanel() {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final background = isDark ? const Color(0xFF151B1D) : colors.surface;

    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;

    final availableHeight = screenHeight - keyboardHeight;

    final panelHeight = _emojiTab == 0
        ? (keyboardHeight > 0
              ? 180.0
              : (screenHeight * 0.40).clamp(220.0, 340.0).toDouble())
        : (keyboardHeight > 0
              ? (availableHeight * 0.55).clamp(0.0, 280.0).toDouble()
              : (screenHeight * 0.48).clamp(260.0, 420.0).toDouble());

    return flutter_material.Material(
      color: background,
      child: SizedBox(
        height: panelHeight,
        child: Column(
          children: [
            const SizedBox(height: 6),
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: _tr('Search'),
                    icon: const Icon(Icons.search),
                    onPressed: _emojiTab == 0
                        ? () => _openEmojiSearch?.call()
                        : null,
                  ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: Container(
                          height: 40,
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          foregroundDecoration: BoxDecoration(
                            border: Border.all(color: colors.outline, width: 1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Row(
                            children: List.generate(_isEditingMessage ? 1 : 3, (
                              index,
                            ) {
                              final selected = _emojiTab == index;
                              final foreground = selected
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant;

                              return Expanded(
                                child: Semantics(
                                  button: true,
                                  selected: selected,
                                  label: _tr(
                                    index == 0
                                        ? 'Emoji'
                                        : index == 1
                                        ? 'GIF'
                                        : 'Stickers',
                                  ),
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      FocusScope.of(context).unfocus();
                                      setState(() {
                                        if (_emojiTab != index) {
                                          _openMyStickers = false;
                                          _openEmojiSearch = null;
                                        }
                                        _emojiTab = index;
                                      });
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? const Color(0xFF1B9A85)
                                                  .withValues(
                                                    alpha: isDark ? 0.25 : 0.15,
                                                  )
                                            : background,
                                        border: index == 0
                                            ? null
                                            : Border(
                                                left: BorderSide(
                                                  color: colors.outline
                                                      .withValues(alpha: 0.5),
                                                ),
                                              ),
                                      ),
                                      alignment: Alignment.center,
                                      child: index == 1
                                          ? Text(
                                              'GIF',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: foreground,
                                              ),
                                            )
                                          : Icon(
                                              index == 0
                                                  ? Icons
                                                        .emoji_emotions_outlined
                                                  : Icons
                                                        .sticky_note_2_outlined,
                                              size: 21,
                                              color: foreground,
                                            ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _tr('Backspace'),
                    icon: const Icon(Icons.backspace_outlined),
                    onPressed: _deleteEmojiCharacter,
                  ),
                ],
              ),
            ),
            Expanded(
              child: _emojiTab == 0
                  ? EmojiPicker(
                      textEditingController: _controller,
                      onEmojiSelected: (_, _) {
                        if (mounted) setState(() {});
                      },
                      config: Config(
                        height: null,
                        checkPlatformCompatibility: true,
                        emojiViewConfig: EmojiViewConfig(
                          columns: 8,
                          emojiSizeMax: 30,
                          backgroundColor: background,
                          noRecents: Center(
                            child: Text(
                              _tr('No recent emojis'),
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                          ),
                        ),
                        skinToneConfig: const SkinToneConfig(
                          rememberSkinTone: true,
                        ),
                        viewOrderConfig: const ViewOrderConfig(
                          top: EmojiPickerItem.searchBar,
                          middle: EmojiPickerItem.emojiView,
                          bottom: EmojiPickerItem.categoryBar,
                        ),
                        categoryViewConfig: CategoryViewConfig(
                          initCategory: Category.SMILEYS,
                          backgroundColor: background,
                          indicatorColor: const Color(0xFF1B9A85),
                          iconColor: colors.onSurfaceVariant,
                          iconColorSelected: const Color(0xFF1B9A85),
                          dividerColor: Colors.transparent,
                        ),
                        bottomActionBarConfig: BottomActionBarConfig(
                          customBottomActionBar: _buildEmojiSearchBar,
                        ),
                        searchViewConfig: SearchViewConfig(
                          backgroundColor: background,
                          buttonIconColor: colors.onSurface,
                          hintText: _tr('Search emojis'),
                          inputTextStyle: TextStyle(color: colors.onSurface),
                        ),
                      ),
                    )
                  : ChatGiphyPanel(
                      key: ValueKey((_emojiTab, _customStickerRevision)),
                      openMyStickers: _openMyStickers,
                      stickers: _emojiTab == 2,
                      memberId: widget.memberId,
                      translate: _tr,
                      onSelected: _sendGiphyMedia,
                      onCustomSelected: _sendCustomSticker,
                      onChooseFile: () {
                        if (_emojiTab == 2) {
                          _createCustomSticker();
                        } else {
                          setState(() => _emojiPanelOpen = false);
                          _pickAttachment('GIF');
                        }
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createCustomSticker({Uint8List? sourceBytes}) async {
    if (!mounted ||
        _chatRestricted ||
        _isEditingMessage ||
        _selectionMode ||
        _voiceRecordingOpen ||
        _pickingAttachment) {
      return;
    }

    _pickingAttachment = true;

    try {
      FocusScope.of(context).unfocus();

      const maxBytes = 10 * 1024 * 1024;
      final Uint8List bytes;

      if (sourceBytes != null) {
        if (sourceBytes.length > maxBytes) {
          throw StateError('Image is too large');
        }

        bytes = Uint8List.fromList(sourceBytes);
      } else {
        final file = await FilePicker.pickFile(type: FileType.image);

        if (!mounted || file == null) return;

        final builder = BytesBuilder(copy: false);

        await for (final chunk in file.readAsByteStream()) {
          if (!mounted) return;

          if (builder.length + chunk.length > maxBytes) {
            throw StateError('Image is too large');
          }

          builder.add(chunk);
        }

        bytes = builder.takeBytes();
      }

      if (!mounted || _chatRestricted) return;

      if (bytes.isEmpty) {
        throw StateError('Empty image');
      }

      setState(() {
        _emojiPanelOpen = false;
        _openEmojiSearch = null;
      });

      final stickerBytes = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute<Uint8List>(
          builder: (_) =>
              ChatCustomStickerEditor(imageBytes: bytes, translate: _tr),
        ),
      );

      if (!mounted || stickerBytes == null || _chatRestricted) {
        return;
      }

      await ChatCustomStickerStore.add(widget.memberId, stickerBytes);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tr('Sticker saved successfully'))),
      );

      if (!_chatRestricted &&
          !_isEditingMessage &&
          !_selectionMode &&
          !_voiceRecordingOpen) {
        setState(() {
          _emojiTab = 2;
          _openMyStickers = true;
          _customStickerRevision++;
          _emojiPanelOpen = true;
        });
      }
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not create custom sticker');
      }
    } finally {
      _pickingAttachment = false;
    }
  }

  void _sendCustomSticker(ChatCustomSticker sticker) {
    if (!mounted ||
        _chatRestricted ||
        _isEditingMessage ||
        _selectionMode ||
        _voiceRecordingOpen ||
        _pickingAttachment) {
      return;
    }

    if (sticker.bytes.isEmpty ||
        sticker.bytes.length > ChatCustomStickerStore.maxStickerBytes) {
      _showComingSoon('Invalid sticker');
      return;
    }

    _pickingAttachment = true;

    try {
      FocusScope.of(context).unfocus();

      _store.sendAttachment(
        groupId: widget.groupId,
        senderId: widget.memberId,
        senderName: widget.memberName,
        conversationId: _conversationId,
        replyToMessageId: _findReplyMessage(_replyToMessageId)?.id,
        fileName: sticker.name,
        bytes: sticker.bytes,
        type: ChatMessageType.image,
      );

      setState(() {
        _emojiPanelOpen = false;
        _emojiTab = 0;
        _openEmojiSearch = null;
        _replyToMessageId = null;
        _selectedMessageIds.clear();
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.isAttached) {
          return;
        }

        _scrollController.scrollTo(
          index: 0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not send custom sticker');
      }
    } finally {
      _pickingAttachment = false;
    }
  }

  Future<void> _sendGiphyMedia(ChatGiphyItem item) async {
    if (!mounted ||
        _chatRestricted ||
        _isEditingMessage ||
        _selectionMode ||
        _voiceRecordingOpen ||
        _pickingAttachment) {
      return;
    }

    _pickingAttachment = true;

    final isSticker = _emojiTab == 2;
    final replyId = _replyToMessageId;
    final service = ChatGiphyService();

    try {
      FocusScope.of(context).unfocus();

      final bytes = await service.downloadMedia(item);

      if (!mounted ||
          _chatRestricted ||
          _isEditingMessage ||
          _selectionMode ||
          _voiceRecordingOpen) {
        return;
      }

      final prefix = isSticker ? 'sticker' : 'gif';
      final safeId = item.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');

      _store.sendAttachment(
        groupId: widget.groupId,
        senderId: widget.memberId,
        senderName: widget.memberName,
        conversationId: _conversationId,
        replyToMessageId: _findReplyMessage(replyId)?.id,
        fileName: '${prefix}_$safeId.gif',
        bytes: bytes,
        type: ChatMessageType.image,
      );

      if (isSticker) {
        try {
          await ChatStickerStore.addRecent(widget.memberId, item);
        } catch (_) {
          // A collection save failure must not undo a sent message.
        }
      }

      if (!mounted) return;

      setState(() {
        _emojiPanelOpen = false;
        _emojiTab = 0;
        _openEmojiSearch = null;

        if (_replyToMessageId == replyId) {
          _replyToMessageId = null;
        }

        _selectedMessageIds.clear();
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.isAttached) return;

        _scrollController.scrollTo(
          index: 0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not send GIF or sticker');
      }
    } finally {
      service.dispose();
      _pickingAttachment = false;
    }
  }

  bool _pickingAttachment = false;

  Future<void> _pickAttachment(String option) async {
    if (_chatRestricted || _isEditingMessage) return;
    if (_pickingAttachment) return;

    _pickingAttachment = true;

    try {
      if (option == 'Camera') {
        final photo = await Navigator.of(context).push<XFile>(
          MaterialPageRoute<XFile>(builder: (_) => const ChatCameraScreen()),
        );

        if (!mounted || photo == null) return;

        if (await photo.length() > 10 * 1024 * 1024) {
          _showComingSoon('Maximum file size is 10 MB');
          return;
        }

        final bytes = await photo.readAsBytes();

        if (!mounted) return;

        if (_chatRestricted) return;
        _store.sendAttachment(
          groupId: widget.groupId,
          senderId: widget.memberId,
          senderName: widget.memberName,
          conversationId: _conversationId,
          replyToMessageId: _findReplyMessage(_replyToMessageId)?.id,
          fileName: photo.name,
          bytes: bytes,
          type: ChatMessageType.image,
        );

        if (mounted) {
          setState(() {
            _replyToMessageId = null;
            _selectedMessageIds.clear();
          });
        }
      } else {
        final file = await FilePicker.pickFile(
          type: option == 'Photo'
              ? FileType.image
              : ['Document', 'GIF', 'Sticker'].contains(option)
              ? FileType.custom
              : FileType.any,
          allowedExtensions: switch (option) {
            'Document' => [
              'pdf',
              'doc',
              'docx',
              'txt',
              'ppt',
              'pptx',
              'xls',
              'xlsx',
            ],
            'GIF' => ['gif'],
            'Sticker' => ['png', 'webp'],
            _ => null,
          },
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

        if (_chatRestricted) return;
        _store.sendAttachment(
          groupId: widget.groupId,
          senderId: widget.memberId,
          senderName: widget.memberName,
          conversationId: _conversationId,
          replyToMessageId: _findReplyMessage(_replyToMessageId)?.id,
          fileName: file.name,
          bytes: bytes,
          type: ['Photo', 'GIF', 'Sticker'].contains(option)
              ? ChatMessageType.image
              : ChatMessageType.document,
        );

        if (mounted) {
          setState(() {
            _replyToMessageId = null;
            _selectedMessageIds.clear();
          });
        }
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.isAttached) return;

        _scrollController.scrollTo(
          index: 0,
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

  Future<void> _runPhotoViewerAction(
    MemberChatMessage message,
    String action,
  ) async {
    if (!mounted || _voiceRecordingOpen) return;

    final available = _store
        .messagesFor(
          groupId: widget.groupId,
          conversationId: _conversationId,
          viewerId: widget.memberId,
        )
        .any((item) => item.id == message.id && !item.isDeleted);

    if (!available) return;

    if (action == 'Edit photo') {
      await _editChatPhoto(message);
      return;
    }

    if (action == 'Create sticker') {
      final bytes = message.attachmentBytes;

      if (bytes == null || bytes.isEmpty) return;

      await _createCustomSticker(sourceBytes: bytes);
      return;
    }

    if (action == 'Show in chat') {
      await _jumpToOriginalMessage(message.id);
      return;
    }

    setState(() {
      _emojiPanelOpen = false;
      _openEmojiSearch = null;
      _selectedMessageIds
        ..clear()
        ..add(message.id);
    });

    try {
      if (action == 'Forward') {
        await _forwardSelectedMessages();
      } else if (action == 'Delete') {
        await _deleteSelectedMessages();
      } else {
        await _handleSelectedMessageAction(action);
      }
    } finally {
      if (mounted &&
          _selectedMessageIds.length == 1 &&
          _selectedMessageIds.contains(message.id)) {
        _clearMessageSelection();
      }
    }
  }

  bool get _canSendEditedPhoto =>
      mounted &&
      !_chatRestricted &&
      !_isEditingMessage &&
      !_selectionMode &&
      !_voiceRecordingOpen;

  Future<void> _editChatPhoto(MemberChatMessage message) async {
    if (!mounted || _pickingAttachment || message.isDeleted) {
      return;
    }

    final sourceBytes = message.attachmentBytes;

    if (sourceBytes == null || sourceBytes.isEmpty) return;

    _pickingAttachment = true;

    try {
      _messageFocus.unfocus();

      final editedBytes = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute<Uint8List>(
          builder: (_) => ChatPhotoEditor(
            imageBytes: Uint8List.fromList(sourceBytes),
            translate: _tr,
          ),
        ),
      );

      if (!mounted || editedBytes == null || editedBytes.isEmpty) {
        return;
      }

      final decoded = photo_img.decodeImage(editedBytes);

      if (decoded == null) {
        throw StateError('Invalid edited image');
      }

      final bytes = Uint8List.fromList(
        photo_img.encodePng(photo_img.bakeOrientation(decoded)),
      );

      if (!mounted) return;

      if (bytes.length > 10 * 1024 * 1024) {
        _showComingSoon('Maximum file size is 10 MB');
        return;
      }

      final fileName = 'edited_${DateTime.now().millisecondsSinceEpoch}.png';

      await _showEditedPhotoActions(bytes, fileName);
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not edit photo');
      }
    } finally {
      _pickingAttachment = false;
    }
  }

  Future<void> _showEditedPhotoActions(Uint8List bytes, String fileName) async {
    while (mounted) {
      final action = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: const Color(0xFF101619),
            title: Text(
              _tr('Edit photo'),
              style: const TextStyle(color: Colors.white),
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          MediaQuery.of(dialogContext).size.height * 0.45,
                    ),
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 5,
                      child: Image.memory(bytes, fit: BoxFit.contain),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _attachmentSize(bytes.length),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(_tr('Cancel')),
              ),
              TextButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop('save'),
                icon: const Icon(Icons.download_outlined),
                label: Text(_tr('Save photo')),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
              ),
              FilledButton.icon(
                onPressed: !_canSendEditedPhoto
                    ? null
                    : () => Navigator.of(dialogContext).pop('send'),
                icon: const Icon(Icons.send),
                label: Text(_tr('Send photo')),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
                  foregroundColor: const Color(0xFF101619),
                ),
              ),
            ],
          );
        },
      );

      if (!mounted || action == null) return;

      if (action == 'save') {
        await _saveEditedPhoto(bytes, fileName);
        continue;
      }

      if (action == 'send') {
        final sent = _sendEditedPhoto(bytes, fileName);

        if (sent) return;
      }
    }
  }

  Future<void> _saveEditedPhoto(Uint8List bytes, String fileName) async {
    if (!mounted || bytes.isEmpty) return;

    try {
      final savedPath = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        dialogTitle: _tr('Save photo'),
      );

      if (!mounted || savedPath == null) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_tr('Photo saved'))));
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not save photo');
      }
    }
  }

  bool _sendEditedPhoto(Uint8List bytes, String fileName) {
    if (!_canSendEditedPhoto || bytes.isEmpty) {
      return false;
    }

    if (bytes.length > 10 * 1024 * 1024) {
      _showComingSoon('Maximum file size is 10 MB');
      return false;
    }

    try {
      _store.sendAttachment(
        groupId: widget.groupId,
        senderId: widget.memberId,
        senderName: widget.memberName,
        conversationId: _conversationId,
        fileName: fileName,
        bytes: bytes,
        type: ChatMessageType.image,
      );

      if (!mounted) return true;

      setState(() {
        _emojiPanelOpen = false;
        _openEmojiSearch = null;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.isAttached) return;

        _scrollController.scrollTo(
          index: 0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });

      return true;
    } catch (_) {
      if (mounted) {
        _showComingSoon('Could not send photo');
      }

      return false;
    }
  }

  Future<void> _previewImage(MemberChatMessage message) async {
    final bytes = message.attachmentBytes;

    if (bytes == null || bytes.isEmpty || message.isDeleted) {
      return;
    }

    if (_selectionMode) {
      _toggleMessageSelection(message);
      return;
    }

    _messageFocus.unfocus();

    final action = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (viewerContext) {
          final starred = _store.isStarred(
            memberId: widget.memberId,
            messageId: message.id,
          );

          final pinned = _store.isPinned(
            memberId: widget.memberId,
            groupId: widget.groupId,
            conversationId: _conversationId,
            messageId: message.id,
          );
          final sender = message.senderId == widget.memberId
              ? _tr('You')
              : message.senderName;

          final date = MaterialLocalizations.of(viewerContext)
              .formatFullDate(message.sentAt.toLocal());

          final time = MaterialLocalizations.of(
            viewerContext,
          ).formatTimeOfDay(TimeOfDay.fromDateTime(message.sentAt.toLocal()));

          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: const Color(0xFF101619),
              foregroundColor: Colors.white,
              leading: IconButton(
                tooltip: _tr('Back'),
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pop(viewerContext),
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sender,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17),
                  ),
                  Text(
                    '$date, $time',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: _tr('Download'),
                  icon: const Icon(Icons.download),
                  onPressed: () => _downloadAttachment(message),
                ),
                IconButton(
                  tooltip: _tr('Forward'),
                  icon: const Icon(Icons.forward_outlined),
                  onPressed: () => Navigator.pop(viewerContext, 'Forward'),
                ),
                PopupMenuButton<String>(
                  tooltip: _tr('More'),
                  icon: const Icon(Icons.more_vert),
                  color: const Color(0xFF20272B),
                  onSelected: (value) => Navigator.pop(viewerContext, value),
                  itemBuilder: (_) => [
                    for (final item in [
                      ('Share', Icons.share_outlined),
                      (
                        starred ? 'Unstar' : 'Star',
                        starred ? Icons.star : Icons.star_border,
                      ),
                      ('Show in chat', Icons.chat_bubble_outline),
                      ('Create sticker', Icons.add_photo_alternate_outlined),
                      ('Edit photo', Icons.edit_outlined),
                      (pinned ? 'Unpin' : 'Pin', Icons.push_pin_outlined),
                      ('Delete', Icons.delete_outline),
                    ])
                      PopupMenuItem<String>(
                        value: item.$1,
                        child: Row(
                          children: [
                            Icon(item.$2, color: Colors.white70),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                _tr(item.$1),
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
            body: SafeArea(
              child: Center(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Image.memory(
                    bytes,
                    width: double.infinity,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white,
                        size: 48,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    if (!mounted || action == null) return;

    await _runPhotoViewerAction(message, action);
  }

  void _openVoiceRecorder() {
    if (_chatRestricted || _isEditingMessage) return;
    _messageFocus.unfocus();

    setState(() {
      _emojiPanelOpen = false;
      _voiceRecordingOpen = true;
    });
  }

  void _cancelVoiceRecording() {
    if (!mounted) return;

    setState(() {
      _voiceRecordingOpen = false;
    });
  }

  void _sendVoiceRecording(Uint8List bytes) {
    if (_chatRestricted || _isEditingMessage) return;
    if (!mounted) return;

    _cancelVoiceRecording();

    if (bytes.isEmpty) return;

    if (bytes.length > 10 * 1024 * 1024) {
      _showComingSoon('Maximum file size is 10 MB');
      return;
    }

    if (_chatRestricted) return;
    _store.sendAttachment(
      groupId: widget.groupId,
      senderId: widget.memberId,
      senderName: widget.memberName,
      conversationId: _conversationId,
      replyToMessageId: _findReplyMessage(_replyToMessageId)?.id,
      fileName: 'voice_${DateTime.now().millisecondsSinceEpoch}.wav',
      bytes: bytes,
      type: ChatMessageType.voice,
    );

    if (mounted) {
      setState(() {
        _replyToMessageId = null;
        _selectedMessageIds.clear();
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.isAttached) return;

      _scrollController.scrollTo(
        index: 0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Widget _buildMessageContent(MemberChatMessage message) {
    if (message.isDeleted) {
      final colors = Theme.of(context).colorScheme;
      final isMine = message.senderId == widget.memberId;

      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block, size: 16, color: colors.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              _tr(
                isMine
                    ? 'You deleted this message'
                    : 'This message was deleted',
              ),
              style: TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }

    if (message.type == ChatMessageType.voice &&
        message.attachmentBytes != null &&
        message.attachmentBytes!.isNotEmpty) {
      return VoiceMessagePlayer(
        key: ValueKey(message.id),
        bytes: message.attachmentBytes!,
      );
    }

    final colors = Theme.of(context).colorScheme;
    final bytes = message.attachmentBytes;

    if (bytes == null || bytes.isEmpty) {
      return _buildSearchText(message);
    }

    if (message.type == ChatMessageType.image) {
      return GestureDetector(
        onTap: () => _previewImage(message),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.memory(
            bytes,
            width:
                (message.fileName ?? message.content).toLowerCase().startsWith(
                  'sticker_',
                )
                ? 130
                : 250,
            height:
                (message.fileName ?? message.content).toLowerCase().startsWith(
                  'sticker_',
                )
                ? 130
                : 220,
            fit: BoxFit.contain,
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

  final Set<String> _selectedMessageIds = <String>{};

  bool get _selectionMode => _selectedMessageIds.isNotEmpty;

  void _toggleMessageSelection(MemberChatMessage message) {
    if (_voiceRecordingOpen) return;

    _messageFocus.unfocus();

    setState(() {
      _emojiPanelOpen = false;
      _openEmojiSearch = null;

      if (_selectedMessageIds.contains(message.id)) {
        _selectedMessageIds.remove(message.id);
      } else {
        _selectedMessageIds.add(message.id);
      }
    });
  }

  List<MemberChatMessage> get _selectedMessages {
    return _store
        .messagesFor(
          groupId: widget.groupId,
          conversationId: _conversationId,
          viewerId: widget.memberId,
        )
        .where((message) => _selectedMessageIds.contains(message.id))
        .toList();
  }

  Future<void> _deleteSelectedMessages() async {
    final messages = _selectedMessages;

    if (messages.isEmpty) {
      _clearMessageSelection();
      return;
    }

    final messageIds = messages.map((message) => message.id).toSet();

    final canDeleteForEveryone = messages.every(
      (message) => message.senderId == widget.memberId && !message.isDeleted,
    );

    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          messages.length == 1
              ? _tr('Delete message?')
              : '${_tr('Delete')} ${messages.length} ${_tr('messages')}?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canDeleteForEveryone)
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop('everyone');
                },
                child: Text(
                  _tr('Delete for everyone'),
                  style: const TextStyle(color: Color(0xFF1B9A85)),
                ),
              ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop('me');
              },
              child: Text(
                _tr('Delete for me'),
                style: const TextStyle(color: Color(0xFF1B9A85)),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
              child: Text(_tr('Cancel')),
            ),
          ],
        ),
      ),
    );

    if (!mounted || action == null) return;

    if (action == 'everyone') {
      final deleted = _store.deleteForEveryone(
        memberId: widget.memberId,
        groupId: widget.groupId,
        conversationId: _conversationId,
        messageIds: messageIds,
      );

      if (!deleted) {
        _showComingSoon('Could not delete selected messages');
        return;
      }
    } else if (action == 'me') {
      _store.deleteForMe(
        memberId: widget.memberId,
        groupId: widget.groupId,
        conversationId: _conversationId,
        messageIds: messageIds,
      );
    } else {
      return;
    }

    _clearMessageSelection();

    if (_chatSearchOpen) {
      setState(() {
        _searchResultIndex = 0;
      });

      _scrollToSearchResult();
    }
  }

  String? _editingMessageId;
  TextEditingValue? _draftBeforeEdit;
  String? _replyBeforeEdit;

  bool get _isEditingMessage => _editingMessageId != null;

  void _startEditMessage() {
    if (_chatRestricted || _voiceRecordingOpen || _pickingAttachment) {
      return;
    }

    final messages = _selectedMessages;

    if (messages.length != 1 || _selectedMessageIds.length != 1) {
      return;
    }

    final message = messages.first;

    if (message.isDeleted ||
        message.senderId != widget.memberId ||
        message.type != ChatMessageType.text) {
      return;
    }

    if (_isEditingMessage) {
      _showComingSoon('Finish or cancel the current edit');
      return;
    }

    _draftBeforeEdit = _controller.value;
    _replyBeforeEdit = _replyToMessageId;

    _chatSearchController.clear();

    setState(() {
      _editingMessageId = message.id;
      _replyToMessageId = null;
      _selectedMessageIds.clear();
      _emojiPanelOpen = false;
      _emojiTab = 0;
      _openEmojiSearch = null;
      _chatSearchOpen = false;
      _chatSearchQuery = '';
      _searchResultIndex = 0;

      _controller.value = TextEditingValue(
        text: message.content,
        selection: TextSelection.collapsed(offset: message.content.length),
      );
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _chatRestricted || !_isEditingMessage) {
        return;
      }

      _messageFocus.requestFocus();
    });
  }

  void _cancelEditMessage() {
    if (!_isEditingMessage) return;

    setState(() {
      _controller.value = _draftBeforeEdit ?? TextEditingValue.empty;

      _replyToMessageId = _findReplyMessage(_replyBeforeEdit)?.id;

      _editingMessageId = null;
      _draftBeforeEdit = null;
      _replyBeforeEdit = null;
      _emojiPanelOpen = false;
      _emojiTab = 0;
      _openEmojiSearch = null;
      _selectedMessageIds.clear();
    });
  }

  void _saveEditedMessage() {
    if (_chatRestricted || _selectionMode || !_isEditingMessage) return;

    final messageId = _editingMessageId;
    final text = ChatTransliterationService.convert(
      _controller.text.trim(),
      _typingLanguage,
    );

    if (messageId == null || text.isEmpty) return;

    final original = _findReplyMessage(messageId);

    if (original == null ||
        original.senderId != widget.memberId ||
        original.type != ChatMessageType.text) {
      _cancelEditMessage();
      _showComingSoon('Original message unavailable');
      return;
    }

    final changed = original.content != text;

    final success = _store.editMessage(
      memberId: widget.memberId,
      groupId: widget.groupId,
      conversationId: _conversationId,
      messageId: messageId,
      newText: text,
    );

    if (!mounted) return;

    if (!success) {
      _showComingSoon('Could not edit message');
      return;
    }

    _cancelEditMessage();

    if (changed) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_tr('Message edited'))));
    }
  }

  String? _replyToMessageId;

  MemberChatMessage? _findReplyMessage(String? messageId) {
    if (messageId == null) return null;

    final messages = _store.messagesFor(
      groupId: widget.groupId,
      conversationId: _conversationId,
      viewerId: widget.memberId,
    );

    for (final message in messages) {
      if (message.id == messageId && !message.isDeleted) {
        return message;
      }
    }

    return null;
  }

  void _startReply(MemberChatMessage message) {
    if (_isEditingMessage) {
      _showComingSoon('Finish or cancel the current edit');
      return;
    }

    if (_chatRestricted || _voiceRecordingOpen || message.isDeleted) {
      return;
    }

    if (_findReplyMessage(message.id) == null) return;

    _chatSearchController.clear();

    setState(() {
      _replyToMessageId = message.id;
      _selectedMessageIds.clear();
      _emojiPanelOpen = false;
      _chatSearchOpen = false;
      _chatSearchQuery = '';
      _searchResultIndex = 0;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _chatRestricted) return;
      _messageFocus.requestFocus();
    });
  }

  void _cancelReply() {
    setState(() {
      _replyToMessageId = null;
    });
  }

  String _replyMessageLabel(MemberChatMessage message) {
    return switch (message.type) {
      ChatMessageType.text => message.content,
      ChatMessageType.image => _tr('Photo'),
      ChatMessageType.voice => _tr('Voice message'),
      ChatMessageType.document => message.fileName ?? _tr('Document'),
    };
  }

  Widget _buildEditPreview() {
    final original = _findReplyMessage(_editingMessageId);
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFF1B9A85),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: Color(0xFF1B9A85),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _tr('Edit message'),
                        style: const TextStyle(
                          color: Color(0xFF1B9A85),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  original?.content ?? _tr('Original message unavailable'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: _tr('Cancel edit'),
            icon: const Icon(Icons.close),
            onPressed: _cancelEditMessage,
          ),
        ],
      ),
    );
  }

  Widget _buildPinnedMessageBanner() {
    final message = _store.pinnedMessageFor(
      memberId: widget.memberId,
      groupId: widget.groupId,
      conversationId: _conversationId,
    );

    if (message == null) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainerHighest,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: _selectionMode
                  ? null
                  : () => _jumpToOriginalMessage(message.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.push_pin, color: Colors.teal, size: 20),
                    const SizedBox(width: 10),
                    Container(
                      width: 3,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.teal,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _tr('Pinned message'),
                            style: const TextStyle(
                              color: Colors.teal,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _replyMessageLabel(message),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (message.type == ChatMessageType.image &&
                        message.attachmentBytes != null &&
                        message.attachmentBytes!.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(
                          message.attachmentBytes!,
                          width: 42,
                          height: 42,
                          cacheWidth: 100,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(Icons.image),
                        ),
                      )
                    else if (message.type == ChatMessageType.voice)
                      const Icon(Icons.mic, size: 22)
                    else if (message.type == ChatMessageType.document)
                      const Icon(Icons.description, size: 22),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: _tr('Unpin'),
            icon: const Icon(Icons.close, size: 20),
            onPressed: _selectionMode
                ? null
                : () {
                    final success = _store.unpinMessage(
                      memberId: widget.memberId,
                      groupId: widget.groupId,
                      conversationId: _conversationId,
                      messageId: message.id,
                    );

                    if (!success || !mounted) return;

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(_tr('Message unpinned'))),
                    );
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildReplyPreview() {
    final message = _findReplyMessage(_replyToMessageId);

    if (message == null) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFF1B9A85),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message.senderId == widget.memberId
                      ? _tr('You')
                      : message.senderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF1B9A85),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _replyMessageLabel(message),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (message.type == ChatMessageType.image &&
              message.attachmentBytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.memory(
                message.attachmentBytes!,
                width: 44,
                height: 44,
                fit: BoxFit.cover,
                cacheWidth: 100,
                errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
              ),
            ),
          if (message.type == ChatMessageType.voice)
            const Icon(Icons.mic_outlined),
          if (message.type == ChatMessageType.document)
            const Icon(Icons.description_outlined),
          IconButton(
            tooltip: _tr('Cancel reply'),
            icon: const Icon(Icons.close, size: 20),
            onPressed: _cancelReply,
          ),
        ],
      ),
    );
  }

  Future<List<MemberChatContact>> _loadForwardContacts() async {
    final provider = widget.forwardContactsProvider;

    if (provider == null) {
      return ChatForwardContactService.load(
        memberId: widget.memberId,
        groupId: widget.groupId,
      );
    }

    final contacts = await provider();
    final uniqueContacts = <String, MemberChatContact>{};

    for (final contact in contacts) {
      final blocked = await ChatBlockStore.isBlocked(
        memberId: widget.memberId,
        contactId: contact.id,
      );

      if (blocked) continue;

      uniqueContacts.putIfAbsent(contact.id, () => contact);
    }

    final result = uniqueContacts.values.toList();
    final latestTimes = <String, int>{};

    for (final contact in result) {
      final messages = _store.messagesFor(
        groupId: widget.groupId,
        viewerId: widget.memberId,
        conversationId: _store.conversationKey(
          memberId: widget.memberId,
          contactId: contact.id,
        ),
      );

      latestTimes[contact.id] = messages.isEmpty
          ? 0
          : messages.last.sentAt.millisecondsSinceEpoch;
    }

    result.sort((a, b) {
      final recentOrder = (latestTimes[b.id] ?? 0).compareTo(
        latestTimes[a.id] ?? 0,
      );

      if (recentOrder != 0) {
        return recentOrder;
      }

      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    debugPrint('[FORWARD DEBUG] Available contacts: ${result.length}');

    return result;
  }

  bool _forwardingMessages = false;

  Future<void> _forwardSelectedMessages() async {
    debugPrint('[FORWARD DEBUG] Button action started');
    if (_forwardingMessages) return;

    final messages = _selectedMessages;

    debugPrint('[FORWARD DEBUG] Selected IDs: ${_selectedMessageIds.length}');
    debugPrint('[FORWARD DEBUG] Valid messages: ${messages.length}');

    if (messages.isEmpty ||
        messages.length != _selectedMessageIds.length ||
        messages.any((message) => message.isDeleted)) {
      return;
    }

    final messageIds = messages.map((message) => message.id).toSet();

    _messageFocus.unfocus();

    setState(() {
      _forwardingMessages = true;
      _emojiPanelOpen = false;
    });

    try {
      final forwardHandler = widget.onForwardMessages;
      if (forwardHandler != null) {
        final forwardedCount = await forwardHandler(messages);
        if (!mounted) return;
        if (forwardedCount == null) return;
        if (forwardedCount == 0) {
          _showComingSoon('Could not forward messages');
          return;
        }

        _clearMessageSelection();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_tr('Messages forwarded'))));
        return;
      }

      final contacts = await _loadForwardContacts();

      if (!mounted) return;

      debugPrint('[FORWARD DEBUG] Contacts loaded: ${contacts.length}');

      if (contacts.isEmpty) {
        _showComingSoon('No contacts available');
        return;
      }

      debugPrint('[FORWARD DEBUG] Opening forward screen');

      final selectedIds = await Navigator.of(context).push<Set<String>>(
        MaterialPageRoute<Set<String>>(
          builder: (_) => ChatForwardScreen(
            contacts: contacts,
            messageCount: messageIds.length,
            translate: _tr,
          ),
        ),
      );

      if (!mounted || selectedIds == null || selectedIds.isEmpty) {
        return;
      }

      final availableContacts = await _loadForwardContacts();

      if (!mounted) return;

      final validContactIds = availableContacts
          .map((contact) => contact.id)
          .toSet();

      if (!validContactIds.containsAll(selectedIds)) {
        _showComingSoon('Some selected contacts are no longer available');
        return;
      }

      final selectedContacts = availableContacts
          .where((contact) => selectedIds.contains(contact.id))
          .toList();

      for (final contact in selectedContacts) {
        if (contact.type != ChatContactType.teacher || widget.isAdmin) {
          continue;
        }

        if (!contact.id.startsWith('fbteacher:')) {
          _showComingSoon('Some selected contacts are no longer available');
          return;
        }

        final allowed = await ChatMembershipService.checkAccess(
          otherEmail: contact.id.substring('fbteacher:'.length),
          isAdmin: false,
        );

        if (!mounted) return;

        if (!allowed) {
          _showComingSoon('Some selected contacts are no longer available');
          return;
        }
      }

      final targetConversationIds = <String>{};

      for (final contactId in selectedIds) {
        final blocked = await ChatBlockStore.isBlocked(
          memberId: widget.memberId,
          contactId: contactId,
        );

        if (!mounted) return;

        if (blocked) {
          _showComingSoon('Cannot forward messages to blocked contacts');
          return;
        }

        targetConversationIds.add(
          _store.conversationKey(
            memberId: widget.memberId,
            contactId: contactId,
          ),
        );
      }

      final forwardedCount = _store.forwardMessages(
        memberId: widget.memberId,
        memberName: widget.memberName,
        groupId: widget.groupId,
        sourceConversationId: _conversationId,
        messageIds: messageIds,
        targetConversationIds: targetConversationIds,
      );

      if (!mounted) return;

      if (forwardedCount == 0) {
        _showComingSoon('Could not forward messages');
        return;
      }

      _clearMessageSelection();

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_tr('Messages forwarded'))));

      if (targetConversationIds.contains(_conversationId)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _chatSearchOpen || !_scrollController.isAttached) {
            return;
          }

          _scrollController.scrollTo(
            index: 0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        });
      }
    } catch (error, stackTrace) {
      debugPrint('[FORWARD DEBUG] Error: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;

      _showComingSoon('Could not forward messages');
    } finally {
      if (mounted) {
        setState(() {
          _forwardingMessages = false;
        });
      }
    }
  }

  bool _copyingMessages = false;

  Future<void> _copySelectedMessages() async {
    if (_copyingMessages) return;

    final messages = _selectedMessages.toList();

    if (messages.isEmpty ||
        messages.length != _selectedMessageIds.length ||
        messages.any(
          (message) =>
              message.isDeleted || message.type != ChatMessageType.text,
        )) {
      return;
    }

    messages.sort((a, b) {
      final timeOrder = a.sentAt.compareTo(b.sentAt);

      if (timeOrder != 0) return timeOrder;

      final aId = int.tryParse(a.id.split('_').last) ?? 0;
      final bId = int.tryParse(b.id.split('_').last) ?? 0;

      return aId.compareTo(bId);
    });

    final copiedIds = messages.map((message) => message.id).toSet();

    final text = messages.map((message) => message.content).join('\n');

    _copyingMessages = true;

    try {
      await Clipboard.setData(ClipboardData(text: text));

      if (!mounted) return;

      if (_selectedMessageIds.length == copiedIds.length &&
          _selectedMessageIds.containsAll(copiedIds)) {
        _clearMessageSelection();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(messages.length == 1 ? 'Message copied' : 'Messages copied'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_tr('Could not copy messages'))));
    } finally {
      _copyingMessages = false;
    }
  }

  bool _sharingMessages = false;

  bool _canShareAttachments(List<MemberChatMessage> messages) {
    return messages.isNotEmpty &&
        messages.length == _selectedMessageIds.length &&
        messages.every(
          (message) =>
              !message.isDeleted &&
              message.type != ChatMessageType.text &&
              message.attachmentBytes != null &&
              message.attachmentBytes!.isNotEmpty,
        );
  }

  Future<void> _shareSelectedMessages() async {
    if (!_canShareAttachments(_selectedMessages)) return;

    if (_sharingMessages) return;

    final messages = _selectedMessages.toList();

    if (messages.isEmpty ||
        messages.length != _selectedMessageIds.length ||
        messages.any((message) => message.isDeleted)) {
      return;
    }

    final selectedIds = messages.map((message) => message.id).toSet();

    final size = MediaQuery.sizeOf(context);

    final origin = Rect.fromLTWH(size.width / 2, 24, 1, 1);

    _sharingMessages = true;

    try {
      final result = await ChatShareService.shareMessages(
        messages: messages,
        sharePositionOrigin: origin,
      );

      if (!mounted) return;

      if (result.status == ShareResultStatus.dismissed) {
        return;
      }

      if (result.status == ShareResultStatus.success) {
        if (_selectedMessageIds.length == selectedIds.length &&
            _selectedMessageIds.containsAll(selectedIds)) {
          _clearMessageSelection();
        }

        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_tr('Share completed'))));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_tr('Share result unavailable'))),
        );
      }
    } catch (error) {
      if (!mounted) return;

      debugPrint('[SHARE DEBUG] $error');

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_tr('Could not share messages'))));
    } finally {
      _sharingMessages = false;
    }
  }

  Future<void> _handleSelectedMessageAction(String action) async {
    if (action == 'Share') {
      await _shareSelectedMessages();
      return;
    }

    if (action == 'Edit') {
      _startEditMessage();
      return;
    }

    if (action == 'Pin' || action == 'Unpin') {
      final messages = _selectedMessages;

      if (messages.length != 1 ||
          _selectedMessageIds.length != 1 ||
          messages.first.isDeleted) {
        return;
      }

      final message = messages.first;

      final success = action == 'Pin'
          ? _store.pinMessage(
              memberId: widget.memberId,
              groupId: widget.groupId,
              conversationId: _conversationId,
              messageId: message.id,
            )
          : _store.unpinMessage(
              memberId: widget.memberId,
              groupId: widget.groupId,
              conversationId: _conversationId,
              messageId: message.id,
            );

      if (!mounted) return;

      if (!success) {
        _showComingSoon('Could not update pinned message');
        return;
      }

      _clearMessageSelection();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(action == 'Pin' ? 'Message pinned' : 'Message unpinned'),
          ),
        ),
      );

      return;
    }

    if (action == 'Message info') {
      final messages = _selectedMessages;

      if (messages.length != 1 ||
          _selectedMessageIds.length != 1 ||
          messages.first.isDeleted) {
        return;
      }

      final message = messages.first;

      _messageFocus.unfocus();

      _clearMessageSelection();

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (context) => ChatMessageInfoScreen(
            message: message,
            memberId: widget.memberId,
            translate: _tr,
          ),
        ),
      );

      return;
    }

    if (action == 'Copy') {
      await _copySelectedMessages();
      return;
    }

    if (action == 'Forward') {
      await _forwardSelectedMessages();
      return;
    }

    if (action == 'Reply') {
      final messages = _selectedMessages;

      if (messages.length == 1) {
        _startReply(messages.first);
      }

      return;
    }

    if (_selectedMessages.isEmpty) {
      _clearMessageSelection();
      return;
    }

    if (action == 'Star' || action == 'Unstar') {
      final messages = _selectedMessages;

      if (messages.isEmpty ||
          messages.length != _selectedMessageIds.length ||
          messages.any((message) => message.isDeleted)) {
        return;
      }

      final starred = action == 'Star';

      final success = _store.setMessagesStarred(
        memberId: widget.memberId,
        groupId: widget.groupId,
        conversationId: _conversationId,
        messageIds: messages.map((message) => message.id).toSet(),
        starred: starred,
      );

      if (!mounted) return;

      if (!success) {
        _showComingSoon('Could not update starred messages');
        return;
      }

      _clearMessageSelection();
      return;
    }

    if (action == 'Delete') {
      await _deleteSelectedMessages();
      return;
    }

    _showComingSoon(action);
  }

  MemberChatMessage? get _reactionTarget {
    if (_chatRestricted || _selectedMessageIds.length != 1) {
      return null;
    }

    final messages = _selectedMessages;

    if (messages.length != 1 || messages.first.isDeleted) {
      return null;
    }

    return messages.first;
  }

  void _applyMessageReaction(String messageId, String emoji) {
    final target = _reactionTarget;

    if (target == null || target.id != messageId) return;

    final success = _store.toggleReaction(
      memberId: widget.memberId,
      memberName: widget.memberName,
      groupId: widget.groupId,
      conversationId: _conversationId,
      messageId: messageId,
      emoji: emoji,
    );

    if (!mounted) return;

    if (!success) {
      _showComingSoon('Could not update reaction');
      return;
    }

    _clearMessageSelection();
  }

  Future<void> _openReactionEmojiPicker(String messageId) async {
    if (_reactionTarget?.id != messageId) return;

    _messageFocus.unfocus();

    final colors = Theme.of(context).colorScheme;

    final emoji = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      builder: (sheetContext) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.48,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _tr('React to message'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _tr('Close'),
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: EmojiPicker(
                    onEmojiSelected: (_, emoji) {
                      Navigator.of(sheetContext).pop(emoji.emoji);
                    },
                    config: Config(
                      height: null,
                      checkPlatformCompatibility: true,
                      emojiViewConfig: EmojiViewConfig(
                        columns: 8,
                        emojiSizeMax: 30,
                        backgroundColor: colors.surface,
                      ),
                      categoryViewConfig: CategoryViewConfig(
                        backgroundColor: colors.surface,
                        iconColor: colors.onSurfaceVariant,
                        iconColorSelected: Colors.teal,
                        indicatorColor: Colors.teal,
                      ),
                      bottomActionBarConfig: const BottomActionBarConfig(
                        enabled: false,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || emoji == null) return;

    _applyMessageReaction(messageId, emoji);
  }

  Widget _buildReactionBar() {
    final message = _reactionTarget;

    if (message == null) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;

    final selectedEmoji = _store.memberReaction(
      memberId: widget.memberId,
      groupId: widget.groupId,
      conversationId: _conversationId,
      messageId: message.id,
    );

    const quickEmojis = [
      '\u{1F44D}',
      '\u2764\uFE0F',
      '\u{1F602}',
      '\u{1F62E}',
      '\u{1F622}',
      '\u{1F64F}',
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final emoji in quickEmojis)
              Material(
                color: selectedEmoji == emoji
                    ? Colors.teal.withValues(alpha: 0.18)
                    : Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _applyMessageReaction(message.id, emoji),
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Text(emoji, style: const TextStyle(fontSize: 25)),
                  ),
                ),
              ),
            IconButton(
              tooltip: _tr('More emojis'),
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => _openReactionEmojiPicker(message.id),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildSelectionAppBar() {
    final single = _selectedMessageIds.length == 1;
    final messages = _selectedMessages;

    final allStarred =
        messages.isNotEmpty &&
        messages.every(
          (message) => _store.isStarred(
            memberId: widget.memberId,
            messageId: message.id,
          ),
        );

    final hasDeletedMessages = messages.any((message) => message.isDeleted);

    final canUseActions =
        messages.isNotEmpty &&
        messages.length == _selectedMessageIds.length &&
        !hasDeletedMessages;

    final canEdit =
        single &&
        messages.length == 1 &&
        messages.first.senderId == widget.memberId &&
        messages.first.type == ChatMessageType.text;

    final canCopy =
        messages.isNotEmpty &&
        messages.every((message) => message.type == ChatMessageType.text);

    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      leadingWidth: 44,
      leading: IconButton(
        tooltip: _tr('Close selection'),
        icon: const Icon(Icons.arrow_back),
        onPressed: _clearMessageSelection,
      ),
      title: Text(
        '${_selectedMessageIds.length}',
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
      ),
      actions: [
        if (single && canUseActions)
          IconButton(
            tooltip: _tr('Reply'),
            icon: const Icon(Icons.reply),
            onPressed: _chatRestricted
                ? null
                : () => _handleSelectedMessageAction('Reply'),
          ),
        if (canUseActions)
          IconButton(
            tooltip: _tr(allStarred ? 'Unstar' : 'Star'),
            icon: Icon(allStarred ? Icons.star : Icons.star_border),
            onPressed: () =>
                _handleSelectedMessageAction(allStarred ? 'Unstar' : 'Star'),
          ),
        IconButton(
          tooltip: _tr('Delete'),
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _handleSelectedMessageAction('Delete'),
        ),
        if (canUseActions)
          IconButton(
            tooltip: _tr('Forward'),
            icon: const Icon(Icons.forward),
            onPressed: () => _handleSelectedMessageAction('Forward'),
          ),
        if (canUseActions)
          PopupMenuButton<String>(
            tooltip: _tr('More options'),
            icon: const Icon(Icons.more_vert),
            onSelected: _handleSelectedMessageAction,
            itemBuilder: (context) => [
              if (canCopy)
                PopupMenuItem(value: 'Copy', child: Text(_tr('Copy'))),
              if (canEdit && !_chatRestricted)
                PopupMenuItem(value: 'Edit', child: Text(_tr('Edit'))),
              if (single && canUseActions)
                PopupMenuItem(
                  value:
                      _store.isPinned(
                        memberId: widget.memberId,
                        groupId: widget.groupId,
                        conversationId: _conversationId,
                        messageId: messages.first.id,
                      )
                      ? 'Unpin'
                      : 'Pin',
                  child: Text(
                    _tr(
                      _store.isPinned(
                            memberId: widget.memberId,
                            groupId: widget.groupId,
                            conversationId: _conversationId,
                            messageId: messages.first.id,
                          )
                          ? 'Unpin'
                          : 'Pin',
                    ),
                  ),
                ),
              if (single && canUseActions)
                PopupMenuItem(
                  value: 'Message info',
                  child: Text(_tr('Message info')),
                ),
              if (canUseActions && _canShareAttachments(messages))
                PopupMenuItem(value: 'Share', child: Text(_tr('Share'))),
            ],
          ),
      ],
    );
  }

  void _clearMessageSelection() {
    setState(() {
      _selectedMessageIds.clear();
    });
  }

  String? _swipingMessageId;
  double _replySwipeOffset = 0;

  void _resetReplySwipe() {
    if (!mounted) return;

    setState(() {
      _swipingMessageId = null;
      _replySwipeOffset = 0;
    });
  }

  Widget _buildMessage(MemberChatMessage message) {
    final isSelected = _selectedMessageIds.contains(message.id);

    final canSwipe =
        !_selectionMode &&
        !_chatRestricted &&
        !_voiceRecordingOpen &&
        !_chatSearchOpen &&
        !message.isDeleted;

    final offset = _swipingMessageId == message.id ? _replySwipeOffset : 0.0;

    return GestureDetector(
      key: ValueKey(message.id),
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _toggleMessageSelection(message),
      onTap: _selectionMode ? () => _toggleMessageSelection(message) : null,
      onHorizontalDragStart: canSwipe
          ? (_) {
              setState(() {
                _swipingMessageId = message.id;
                _replySwipeOffset = 0;
              });
            }
          : null,
      onHorizontalDragUpdate: canSwipe
          ? (details) {
              if (_swipingMessageId != message.id) return;

              setState(() {
                _replySwipeOffset = (_replySwipeOffset + details.delta.dx)
                    .clamp(0.0, 80.0)
                    .toDouble();
              });
            }
          : null,
      onHorizontalDragEnd: canSwipe
          ? (_) {
              final shouldReply =
                  _swipingMessageId == message.id && _replySwipeOffset >= 55;

              _resetReplySwipe();

              if (shouldReply && !_selectionMode) {
                _startReply(message);
              }
            }
          : null,
      onHorizontalDragCancel: canSwipe ? _resetReplySwipe : null,
      child: Container(
        width: double.infinity,
        color: isSelected
            ? const Color(0xFF1B9A85).withValues(alpha: 0.22)
            : Colors.transparent,
        child: Stack(
          alignment: Alignment.centerLeft,
          clipBehavior: Clip.hardEdge,
          children: [
            if (offset > 8)
              Positioned(
                left: 10,
                child: Opacity(
                  opacity: (offset / 55).clamp(0.0, 1.0).toDouble(),
                  child: const CircleAvatar(
                    radius: 18,
                    backgroundColor: Color(0xFF1B9A85),
                    child: Icon(Icons.reply, color: Colors.white, size: 21),
                  ),
                ),
              ),
            AnimatedContainer(
              duration: offset == 0
                  ? const Duration(milliseconds: 160)
                  : Duration.zero,
              transform: Matrix4.translationValues(offset, 0, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: message.senderId == widget.memberId
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (!_chatSearchOpen &&
                      _selectedMessageIds.length == 1 &&
                      _selectedMessageIds.contains(message.id) &&
                      !message.isDeleted &&
                      !_chatRestricted)
                    _buildReactionBar(),
                  AbsorbPointer(
                    absorbing: _selectionMode,
                    child: _buildMessageBubble(message),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _highlightedMessageId;
  int _quoteNavigationVersion = 0;

  Future<void> _jumpToOriginalMessage(String? messageId) async {
    if (_selectionMode || messageId == null) return;

    final original = _findReplyMessage(messageId);

    if (original == null) {
      _showComingSoon('Original message unavailable');
      return;
    }

    final messages = _store
        .messagesFor(
          groupId: widget.groupId,
          conversationId: _conversationId,
          viewerId: widget.memberId,
        )
        .reversed
        .toList();

    final index = messages.indexWhere((message) => message.id == messageId);

    if (index < 0) return;

    final controller = _chatSearchOpen
        ? _searchScrollController
        : _scrollController;

    if (!controller.isAttached) return;

    final version = ++_quoteNavigationVersion;

    _messageFocus.unfocus();

    setState(() {
      _highlightedMessageId = messageId;
      _emojiPanelOpen = false;
    });

    try {
      await controller.scrollTo(
        index: index,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
        alignment: 0.35,
      );

      await Future<void>.delayed(const Duration(seconds: 2));
    } finally {
      if (mounted && version == _quoteNavigationVersion) {
        setState(() {
          _highlightedMessageId = null;
        });
      }
    }
  }

  Widget _buildQuotedMessage(MemberChatMessage message) {
    final original = _findReplyMessage(message.replyToMessageId);
    final colors = Theme.of(context).colorScheme;

    final accent = original?.senderId == widget.memberId
        ? const Color(0xFF2196F3)
        : const Color(0xFF1B9A85);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 4,
            height: 38,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (original != null) ...[
                  Text(
                    original.senderId == widget.memberId
                        ? _tr('You')
                        : original.senderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  original == null
                      ? _tr('Original message unavailable')
                      : _replyMessageLabel(original),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: original == null
                        ? FontStyle.italic
                        : FontStyle.normal,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (original != null &&
              original.type == ChatMessageType.image &&
              original.attachmentBytes != null) ...[
            const SizedBox(width: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Image.memory(
                original.attachmentBytes!,
                width: 42,
                height: 42,
                cacheWidth: 100,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
              ),
            ),
          ],
          if (original?.type == ChatMessageType.voice) ...[
            const SizedBox(width: 8),
            const Icon(Icons.mic_outlined, size: 20),
          ],
          if (original?.type == ChatMessageType.document) ...[
            const SizedBox(width: 8),
            const Icon(Icons.description_outlined, size: 20),
          ],
        ],
      ),
    );
  }

  Widget _buildMessageMetadata(MemberChatMessage message) {
    final colors = Theme.of(context).colorScheme;

    final starred =
        !message.isDeleted &&
        _store.isStarred(memberId: widget.memberId, messageId: message.id);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (starred) ...[
          Icon(Icons.star, size: 12, color: colors.onSurfaceVariant),
          const SizedBox(width: 4),
        ],
        if (!message.isDeleted && message.isEdited) ...[
          Text(
            _tr('Edited'),
            style: TextStyle(
              fontSize: 10,
              fontStyle: FontStyle.italic,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 4),
        ],
        if (!message.isDeleted &&
            _store.isPinned(
              memberId: widget.memberId,
              groupId: widget.groupId,
              conversationId: _conversationId,
              messageId: message.id,
            )) ...[
          Icon(Icons.push_pin, size: 12, color: colors.onSurfaceVariant),
          const SizedBox(width: 4),
        ],
        Text(
          DateFormat('h:mm a').format(message.sentAt),
          style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant),
        ),
        if (!message.isDeleted && message.senderId == widget.memberId) ...[
          const SizedBox(width: 4),
          Icon(
            _store.deliveryStatusFor(messageId: message.id) ==
                    ChatDeliveryStatus.sent
                ? Icons.check
                : Icons.done_all,
            size: 15,
            color:
                _store.deliveryStatusFor(messageId: message.id) ==
                    ChatDeliveryStatus.read
                ? const Color(0xFF53BDEB)
                : colors.onSurfaceVariant,
          ),
        ],
      ],
    );
  }

  Future<void> _openReactionDetails(MemberChatMessage message) async {
    if (_selectionMode || message.isDeleted) return;

    _messageFocus.unfocus();

    String? selectedFilter;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, updateSheet) {
            return ListenableBuilder(
              listenable: _store,
              builder: (context, child) {
                final colors = Theme.of(context).colorScheme;

                final reactions = _store.reactionsFor(
                  memberId: widget.memberId,
                  groupId: widget.groupId,
                  conversationId: _conversationId,
                  messageId: message.id,
                );

                final counts = <String, int>{};

                for (final emoji in reactions.values) {
                  counts[emoji] = (counts[emoji] ?? 0) + 1;
                }

                final activeFilter = counts.containsKey(selectedFilter)
                    ? selectedFilter
                    : null;

                final members =
                    reactions.entries
                        .where(
                          (entry) =>
                              activeFilter == null ||
                              entry.value == activeFilter,
                        )
                        .toList()
                      ..sort((a, b) {
                        if (a.key == b.key) return 0;
                        if (a.key == widget.memberId) return -1;
                        if (b.key == widget.memberId) return 1;
                        return a.key.compareTo(b.key);
                      });

                return SafeArea(
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height * 0.55,
                    child: Column(
                      children: [
                        const SizedBox(height: 10),
                        Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: colors.outlineVariant,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _tr('Reactions'),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: _tr('Close'),
                                icon: const Icon(Icons.close),
                                onPressed: () =>
                                    Navigator.of(sheetContext).pop(),
                              ),
                            ],
                          ),
                        ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: Text(
                                  '${_tr('All')} ${reactions.length}',
                                ),
                                selected: activeFilter == null,
                                onSelected: (_) {
                                  updateSheet(() => selectedFilter = null);
                                },
                              ),
                              for (final entry in counts.entries)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: ChoiceChip(
                                    label: Text('${entry.key} ${entry.value}'),
                                    selected: activeFilter == entry.key,
                                    onSelected: (_) {
                                      updateSheet(
                                        () => selectedFilter = entry.key,
                                      );
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Divider(height: 1),
                        Expanded(
                          child: members.isEmpty
                              ? Center(child: Text(_tr('No reactions')))
                              : ListView.builder(
                                  itemCount: members.length,
                                  itemBuilder: (context, index) {
                                    final entry = members[index];

                                    final isMe = entry.key == widget.memberId;

                                    final storedName = _store
                                        .reactionMemberName(
                                          memberId: widget.memberId,
                                          groupId: widget.groupId,
                                          conversationId: _conversationId,
                                          messageId: message.id,
                                          reactorId: entry.key,
                                        );

                                    final name = isMe
                                        ? _tr('You')
                                        : storedName?.trim().isNotEmpty == true
                                        ? storedName!
                                        : '${_tr('Member')} ${entry.key}';

                                    return ListTile(
                                      leading: CircleAvatar(
                                        child: Text(
                                          name.isEmpty
                                              ? '?'
                                              : String.fromCharCode(
                                                  name.runes.first,
                                                ).toUpperCase(),
                                        ),
                                      ),
                                      title: Text(name),
                                      subtitle: isMe && !_chatRestricted
                                          ? Text(_tr('Tap to remove'))
                                          : null,
                                      trailing: Text(
                                        entry.value,
                                        style: const TextStyle(fontSize: 25),
                                      ),
                                      onTap: isMe && !_chatRestricted
                                          ? () {
                                              final current = _store
                                                  .memberReaction(
                                                    memberId: widget.memberId,
                                                    groupId: widget.groupId,
                                                    conversationId:
                                                        _conversationId,
                                                    messageId: message.id,
                                                  );

                                              if (_chatRestricted ||
                                                  current != entry.value) {
                                                return;
                                              }

                                              final success = _store
                                                  .toggleReaction(
                                                    memberId: widget.memberId,
                                                    memberName:
                                                        widget.memberName,
                                                    groupId: widget.groupId,
                                                    conversationId:
                                                        _conversationId,
                                                    messageId: message.id,
                                                    emoji: entry.value,
                                                  );

                                              if (!success) return;

                                              updateSheet(
                                                () => selectedFilter = null,
                                              );
                                            }
                                          : null,
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildReactionBadge(MemberChatMessage message) {
    if (message.isDeleted) {
      return const SizedBox.shrink();
    }

    final counts = _store.reactionCounts(
      memberId: widget.memberId,
      groupId: widget.groupId,
      conversationId: _conversationId,
      messageId: message.id,
    );

    if (counts.isEmpty) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;

    final total = counts.values.fold<int>(0, (sum, count) => sum + count);

    final emojis = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final myReaction = _store.memberReaction(
      memberId: widget.memberId,
      groupId: widget.groupId,
      conversationId: _conversationId,
      messageId: message.id,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _selectionMode ? null : () => _openReactionDetails(message),
      child: Container(
        margin: const EdgeInsets.only(left: 6, right: 6, bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: myReaction != null
              ? Color.alphaBlend(
                  Colors.teal.withValues(alpha: 0.12),
                  colors.surface,
                )
              : colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: myReaction != null
                ? Colors.teal.withValues(alpha: 0.5)
                : colors.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in emojis.take(3))
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Text(entry.key, style: const TextStyle(fontSize: 14)),
              ),
            const SizedBox(width: 3),
            Text(
              '$total',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(MemberChatMessage message) {
    final isMine = message.senderId == widget.memberId;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: isMine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        _buildOriginalMessageBubble(message),
        _buildReactionBadge(message),
      ],
    );
  }

  Widget _buildOriginalMessageBubble(MemberChatMessage message) {
    final colors = Theme.of(context).colorScheme;

    final isDark = colors.brightness == Brightness.dark;

    final isMine = message.senderId == widget.memberId;

    final bubbleColor = isMine ? _chatTheme.bubble(isDark) : colors.surface;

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
          border:
              (_isSelectedSearchMessage(message) ||
                  _highlightedMessageId == message.id)
              ? Border.all(color: const Color(0xFF1B9A85), width: 2)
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
            if (!message.isDeleted && message.isForwarded)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.forward,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        _tr('Forwarded'),
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (!message.isDeleted && message.replyToMessageId != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _selectionMode
                    ? null
                    : () => _jumpToOriginalMessage(message.replyToMessageId),
                child: _buildQuotedMessage(message),
              ),
            if (message.type == ChatMessageType.text)
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 10,
                runSpacing: 3,
                children: [
                  _buildMessageContent(message),
                  _buildMessageMetadata(message),
                ],
              )
            else ...[
              _buildMessageContent(message),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: _buildMessageMetadata(message),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChatVoiceTypingDialog extends StatefulWidget {
  const _ChatVoiceTypingDialog({
    this.tanglish = false,
    required this.speech,
    required this.language,
  });

  final stt.SpeechToText speech;
  final String language;
  final bool tanglish;

  @override
  State<_ChatVoiceTypingDialog> createState() => _ChatVoiceTypingDialogState();
}

class _ChatVoiceTypingDialogState extends State<_ChatVoiceTypingDialog> {
  String _words = '';
  String? _error;
  bool _starting = true;
  bool _listening = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _listen();
    });
  }

  Future<void> _listen() async {
    try {
      final ready = await widget.speech.initialize(
        debugLogging: true,
        onStatus: (status) {
          if (!mounted || _closing) return;

          setState(() {
            _listening = status == 'listening';
          });
        },
        onError: (error) {
          if (!mounted || _closing) return;

          setState(() {
            _listening = false;
            _starting = false;
            _error = error.errorMsg;
          });
        },
      );

      if (!mounted || _closing) return;

      if (!ready) {
        setState(() {
          _error = AppSettings.instance.tr(
            'Speech recognition unavailable. Check microphone permission.',
          );
        });
        return;
      }

      final locales = await widget.speech.locales();

      debugPrint('VOICE TARGET: ${widget.language}');

      for (final locale in locales) {
        debugPrint('VOICE LOCALE: ${locale.localeId} - ${locale.name}');
      }

      if (!mounted || _closing) return;

      String? localeId;

      for (final locale in locales) {
        final code = locale.localeId.toLowerCase().replaceAll('_', '-');

        if (code == widget.language || code.startsWith('${widget.language}-')) {
          localeId = locale.localeId;

          if (code == '${widget.language}-lk') break;
        }
      }

      localeId ??= switch (widget.language) {
        'ta' => 'ta-IN',
        'si' => 'si-LK',
        _ => 'en-US',
      };

      setState(() => _listening = true);

      debugPrint('VOICE SELECTED LOCALE: $localeId');
      await widget.speech.listen(
        listenOptions: stt.SpeechListenOptions(localeId: localeId),
        onResult: (result) {
          if (!mounted || _closing) return;

          setState(() {
            _words = widget.tanglish
                ? ChatTransliterationService.toTanglish(result.recognizedWords)
                : result.recognizedWords;

            if (result.finalResult) {
              _listening = false;
            }
          });
        },
      );

      if (mounted && !_closing) {
        setState(() {
          _listening = widget.speech.isListening;
        });
      }
    } catch (_) {
      if (mounted && !_closing) {
        setState(() {
          _listening = false;
          _error = AppSettings.instance.tr('Could not start voice typing.');
        });
      }
    } finally {
      if (mounted && !_closing) {
        setState(() => _starting = false);
      }
    }
  }

  Future<void> _finish(bool accept) async {
    if (_closing) return;

    setState(() => _closing = true);

    try {
      if (accept) {
        await widget.speech.stop();
      } else {
        await widget.speech.cancel();
      }
    } catch (_) {
      // Keep the recognized draft if stopping fails.
    }

    if (mounted) {
      Navigator.of(context).pop(accept ? _words : null);
    }
  }

  @override
  void dispose() {
    widget.speech.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(AppSettings.instance.tr('Voice typing')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mic,
              size: 48,
              color: _listening ? colors.error : colors.primary,
            ),
            const SizedBox(height: 12),
            Text(
              _error ??
                  (_starting
                      ? AppSettings.instance.tr('Starting microphone...')
                      : _listening
                      ? AppSettings.instance.tr('Listening...')
                      : AppSettings.instance.tr('Review your text')),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            if (_words.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(child: Text(_words)),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _closing || _starting ? null : () => _finish(false),
            child: Text(AppSettings.instance.tr('Cancel')),
          ),
          TextButton(
            onPressed: _closing || _starting || _words.isEmpty
                ? null
                : () => _finish(true),
            child: Text(AppSettings.instance.tr('Use text')),
          ),
        ],
      ),
    );
  }
}

