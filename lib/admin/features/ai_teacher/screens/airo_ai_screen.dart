import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:intl/intl.dart';

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../../../chat_camera_screen.dart';
import '../../../../airo_history.dart';
import '../../../../member_chat_contact.dart';
import '../../../../chat_forward_screen.dart';
import '../../../../chat_block_store.dart';
import '../../../../mock_chat_store.dart';
import '../../../../services/chat_service.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/localization/admin_localizations.dart';

class AiroAiScreen extends ConsumerStatefulWidget {
  const AiroAiScreen({
    super.key,
    this.memberId,
    this.groupId,
    this.memberName,
    this.forwardContactsProvider,
  });

  final String? memberName;
  final List<MemberChatContact> Function()? forwardContactsProvider;
  final int? memberId;
  final int? groupId;
  @override
  ConsumerState<AiroAiScreen> createState() => _AiroAiScreenState();
}

class _AiroAiScreenState extends ConsumerState<AiroAiScreen> {
  bool get _isMemberAi => widget.memberId != null && widget.groupId != null;

  Future<void> _showMessageActions(
    BuildContext messageContext,
    AiroMessage message,
  ) async {
    debugPrint(
      'AI MENU: user=${message.user}, member=$_isMemberAi, '
      'busy=$_busy, loading=$_loading, historyFailed=$_historyFailed',
    );

    if (!_isMemberAi || _busy || _loading || _historyFailed) return;

    final box = messageContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()
            as RenderBox?;

    if (box == null || overlay == null || !box.hasSize) return;

    var position = box.localToGlobal(Offset.zero, ancestor: overlay);

    final requiredTop = MediaQuery.of(context).viewPadding.top + 88.0;

    if (position.dy < requiredTop && _scroll.hasClients) {
      final scrollPosition = _scroll.position;

      final target = (scrollPosition.pixels - (requiredTop - position.dy))
          .clamp(scrollPosition.minScrollExtent, scrollPosition.maxScrollExtent)
          .toDouble();

      await _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );

      if (!mounted || !messageContext.mounted || !box.attached) {
        return;
      }

      position = box.localToGlobal(Offset.zero, ancestor: overlay);
    }

    final colors = Theme.of(context).colorScheme;
    final screenWidth = overlay.size.width;
    final menuWidth = (screenWidth - 16).clamp(0.0, 280.0).toDouble();

    const menuHeight = 72.0;
    const gap = 8.0;

    final safeTop = MediaQuery.of(context).padding.top;
    final top = position.dy - menuHeight - gap;

    debugPrint(
      'AI MENU POSITION: user=${message.user}, top=$top, safeTop=$safeTop',
    );

    if (top < safeTop) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Scroll down slightly to open message actions'),
        ),
      );
      return;
    }

    final preferredLeft = message.user
        ? position.dx + box.size.width - menuWidth
        : position.dx;

    final left = preferredLeft
        .clamp(8.0, screenWidth - menuWidth - 8)
        .toDouble();

    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close message actions',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 100),
      pageBuilder: (dialogContext, _, _) {
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              height: menuHeight,
              child: Material(
                color: colors.surface,
                elevation: 8,
                borderRadius: BorderRadius.circular(14),
                child: Row(
                  children: [
                    Expanded(child: _messageActionButton('Reply', Icons.reply)),
                    Expanded(
                      child: _messageActionButton('Forward', Icons.forward),
                    ),
                    Expanded(child: _messageActionButton('Copy', Icons.copy)),
                    Expanded(
                      child: _messageActionButton(
                        'Delete',
                        Icons.delete_outline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || action == null) return;

    if (action == 'Forward') {
      await _forwardAiMessage(message);
      return;
    }

    if (action == 'Reply') {
      setState(() => _replyMessage = message);
      _replyFocus.requestFocus();
      return;
    }

    if (action == 'Delete') {
      await _deleteAiMessage(message);
      return;
    }

    if (action == 'Copy') {
      await Clipboard.setData(ClipboardData(text: message.text));

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Message copied')));
    }
  }

  String _aiActionLabel(String action) {
    final language =
        _language ?? normalizeAdminLanguage(ref.read(languageProvider));

    switch (action) {
      case 'Reply':
        return adminUiText(
          language,
          english: 'Reply',
          tamil: 'பதிலளி',
          sinhala: 'පිළිතුරු',
        );
      case 'Forward':
        return adminUiText(
          language,
          english: 'Forward',
          tamil: 'அனுப்பு',
          sinhala: 'යොමු කරන්න',
        );
      case 'Copy':
        return adminUiText(
          language,
          english: 'Copy',
          tamil: 'நகலெடு',
          sinhala: 'පිටපත්',
        );
      case 'Delete':
        return adminUiText(
          language,
          english: 'Delete',
          tamil: 'நீக்கு',
          sinhala: 'මකන්න',
        );
      default:
        return action;
    }
  }

  Widget _messageActionButton(String action, IconData icon) {
    final color = action == 'Delete'
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.onSurface;

    return Builder(
      builder: (menuContext) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => Navigator.of(menuContext).pop(action),
        child: SizedBox(
          width: 64,
          height: 56,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 4),
              Text(
                _aiActionLabel(action),
                style: TextStyle(fontSize: 11, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteAiMessage(AiroMessage message) async {
    if (!_isMemberAi || _busy || _historyFailed) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text(
          'This message will be removed from your AI conversation.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true || _busy) return;

    final index = _messages.indexOf(message);
    if (index < 0) return;

    final previousFeedback = _feedback[message];

    setState(() {
      _busy = true;
      _messages.removeAt(index);
      if (_replyMessage == message) {
        _replyMessage = null;
      }
      _feedback.remove(message);
    });

    try {
      await _saveHistory();
    } catch (_) {
      if (mounted) {
        setState(() {
          _messages.insert(index, message);
          if (previousFeedback != null) {
            _feedback[message] = previousFeedback;
          }
          _error = 'Could not delete message.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  bool _forwardingAiMessage = false;

  Future<List<MemberChatContact>> _loadAiForwardContacts() async {
    final memberId = widget.memberId;
    final provider = widget.forwardContactsProvider;

    if (memberId == null || provider == null) {
      return <MemberChatContact>[];
    }

    final contacts = <MemberChatContact>[];
    final seen = <String>{};

    for (final contact in provider()) {
      if (!seen.add(contact.id)) continue;

      final blocked = await ChatBlockStore.isBlocked(
        memberId: memberId,
        contactId: contact.id,
      );

      if (!blocked) contacts.add(contact);
    }

    return contacts;
  }

  Future<void> _forwardAiMessage(AiroMessage message) async {
    final memberId = widget.memberId;
    final groupId = widget.groupId;
    final memberName = widget.memberName;

    if (!_isMemberAi ||
        _busy ||
        _forwardingAiMessage ||
        memberId == null ||
        groupId == null ||
        memberName == null ||
        message.text.trim().isEmpty) {
      return;
    }

    _forwardingAiMessage = true;
    FocusScope.of(context).unfocus();

    try {
      final contacts = await _loadAiForwardContacts();

      if (!mounted) return;

      if (contacts.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('No contacts available')));
        return;
      }

      final selected = await Navigator.of(context).push<Set<String>>(
        MaterialPageRoute<Set<String>>(
          builder: (_) =>
              ChatForwardScreen(contacts: contacts, messageCount: 1),
        ),
      );

      if (!mounted || selected == null || selected.isEmpty) return;

      final latestContacts = await _loadAiForwardContacts();
      final available = {
        for (final contact in latestContacts) contact.id: contact,
      };

      final store = MockChatStore.instance;
      var sent = 0;
      var failed = 0;

      for (final id in selected) {
        if (!mounted) return;

        final contact = available[id];

        if (contact == null) {
          failed++;
          continue;
        }

        try {
          final blocked = await ChatBlockStore.isBlocked(
            memberId: memberId,
            contactId: id,
          );

          if (!mounted) return;

          if (blocked) {
            failed++;
            continue;
          }

          final conversationId = store.conversationKey(
            memberId: memberId,
            contactId: contact.id,
          );

          if (conversationId.startsWith('fb:')) {
            await sendChatText(
              otherEmail: conversationId.substring(3),
              senderName: memberName,
              text: message.text,
            );
          } else {
            store.sendText(
              groupId: groupId,
              senderId: memberId,
              senderName: memberName,
              conversationId: conversationId,
              text: message.text,
            );
          }

          sent++;
        } catch (_) {
          failed++;
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failed == 0
                ? 'Message forwarded to $sent chat(s)'
                : 'Forwarded: $sent, Failed: $failed',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not forward message')),
      );
    } finally {
      _forwardingAiMessage = false;
    }
  }

  Widget _wrapAiMessageBubble(AiroMessage message, Widget child) {
    if (!_isMemberAi) return child;

    return Builder(
      builder: (messageContext) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showMessageActions(messageContext, message),
        child: child,
      ),
    );
  }

  Widget _buildSavedReplyQuote(AiroMessage message) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: colors.primary, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message.replyUser == true ? 'You' : 'Airo AI',
            style: TextStyle(
              color: colors.primary,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message.replyText ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }

  AiroMessage? _replyMessage;
  final _replyFocus = FocusNode();

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <AiroMessage>[];
  final Map<AiroMessage, int> _feedback = {};
  bool _searchOpen = false;
  String _searchQuery = '';
  bool _loading = true;
  bool _historyFailed = false;
  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      if (widget.memberId != null && widget.groupId != null) {
        final items = await AiroHistory.load(widget.memberId!, widget.groupId!);
        if (!mounted) return;
        _messages.addAll(items);
      }
    } catch (_) {
      _historyFailed = true;
      _error =
          'Could not load conversation history. Reopen this chat to retry.';
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _bottom();
      }
    }
  }

  Future<void> _saveHistory() async {
    if (widget.memberId != null && widget.groupId != null) {
      await AiroHistory.save(widget.memberId!, widget.groupId!, _messages);
    }
  }

  Future<void> _chooseOption(String value) async {
    if (value != 'clear') {
      setState(() => _language = value);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New conversation'),
        content: const Text('Clear your current AI conversation?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true || _busy) return;

    final previous = List<AiroMessage>.of(_messages);
    setState(() {
      _busy = true;
      _messages.clear();
      _replyMessage = null;
      _error = null;
    });
    try {
      await _saveHistory();
    } catch (_) {
      if (mounted) {
        setState(() {
          _messages.addAll(previous);
          _error = 'Could not clear history.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _attachmentName;
  Uint8List? _photoBytes;
  bool _picking = false;
  Future<void> _pickAttachment(String kind) async {
    if (_busy || _picking) return;
    setState(() => _picking = true);
    try {
      String name;
      Uint8List? bytes;
      if (kind == 'Camera') {
        final photo = await Navigator.of(context).push<XFile>(
          MaterialPageRoute(builder: (_) => const ChatCameraScreen()),
        );
        if (photo == null || !mounted) return;
        if (await photo.length() > 10 * 1024 * 1024) {
          throw StateError('File too large');
        }
        name = photo.name;
        bytes = await photo.readAsBytes();
      } else {
        final file = await FilePicker.pickFile(
          type: kind == 'Photos' ? FileType.image : FileType.custom,
          allowedExtensions: kind == 'Document'
              ? ['pdf', 'doc', 'docx', 'txt', 'ppt', 'pptx', 'xls', 'xlsx']
              : null,
        );
        if (file == null || !mounted) return;
        name = file.name;
        final buffer = BytesBuilder();
        await for (final chunk in file.readAsByteStream()) {
          if (buffer.length + chunk.length > 10 * 1024 * 1024) {
            throw StateError('File too large');
          }
          buffer.add(chunk);
        }
        if (kind == 'Photos') bytes = buffer.takeBytes();
      }
      if (mounted) {
        setState(() {
          _attachmentName = name;
          _photoBytes = bytes;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open attachment (maximum 10 MB).'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  bool _busy = false;
  bool _stopRequested = false;

  void _stopResponse() {
    if (!_busy || _stopRequested) return;
    setState(() {
      _stopRequested = true;
      _error = 'Response stopped.';
    });
  }

  final stt.SpeechToText _speech = stt.SpeechToText();

  bool _listening = false;
  bool _voiceStarting = false;
  bool _voiceReady = false;
  int _voiceSession = 0;

  Future<void> _toggleVoiceInput(String language) async {
    if (_voiceStarting) return;

    if (_listening) {
      try {
        await _speech.stop();
      } finally {
        if (mounted) {
          setState(() => _listening = false);
        }
      }
      return;
    }

    if (_busy || _loading || _historyFailed || _picking) return;

    final session = ++_voiceSession;

    setState(() {
      _voiceStarting = true;
      _error = null;
    });

    try {
      if (!_voiceReady) {
        _voiceReady = await _speech.initialize(
          onStatus: (status) {
            if (!mounted) return;

            setState(() {
              _listening = status == 'listening';
            });
          },
          onError: (error) {
            if (!mounted) return;

            setState(() {
              _listening = false;
              _error = 'Voice input: ${error.errorMsg}';
            });
          },
        );
      }

      if (!mounted || session != _voiceSession) return;

      if (!_voiceReady) {
        setState(() {
          _error =
              'Speech recognition unavailable. Check microphone permission.';
        });
        return;
      }

      final selectedLanguage = _language ?? normalizeAdminLanguage(language);

      final locales = await _speech.locales();

      if (!mounted || session != _voiceSession) return;

      String? localeId;

      for (final locale in locales) {
        final code = locale.localeId.toLowerCase().replaceAll('_', '-');

        if (code == selectedLanguage || code.startsWith('$selectedLanguage-')) {
          localeId = locale.localeId;

          if (code == '$selectedLanguage-lk') break;
        }
      }

      if (localeId == null && kIsWeb) {
        localeId = switch (selectedLanguage) {
          'ta' => 'ta-IN',
          'si' => 'si-LK',
          _ => 'en-US',
        };
      }

      if (localeId == null) {
        setState(() {
          _error = 'Selected speech language is not supported on this device.';
        });
        return;
      }

      final draft = _input.text.trimRight();

      setState(() => _listening = true);

      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(localeId: localeId),
        onResult: (result) {
          if (!mounted || session != _voiceSession) return;

          final words = result.recognizedWords;

          if (words.isEmpty) return;

          final text = draft.isEmpty ? words : '$draft $words';

          _input.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _listening = false;
          _error = 'Could not start voice input.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _voiceStarting = false);
      }
    }
  }

  String? _language;
  String? _error;
  @override
  void dispose() {
    _voiceSession++;
    _speech.cancel();
    _replyFocus.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _bottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        final target = _scroll.position.maxScrollExtent;

        if ((_scroll.position.pixels - target).abs() > 1.0) {
          _scroll.animateTo(
            target,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      }
    });
  }

  Future<void> _send(String language) async {
    if (_listening || _voiceStarting) return;

    _voiceSession++;

    final prompt = _input.text.trim();
    final reply = _replyMessage;
    final aiPrompt = reply == null
        ? prompt
        : 'Referenced message:\n${reply.text}\n\nQuestion:\n$prompt';
    if (_listening ||
        _voiceStarting ||
        _busy ||
        _loading ||
        _historyFailed ||
        _picking ||
        _attachmentName != null ||
        prompt.isEmpty) {
      return;
    }
    setState(() {
      _messages.add((
        user: true,
        text: prompt,
        time: DateTime.now(),
        replyText: reply?.text,
        replyUser: reply?.user,
      ));
      _input.clear();
      _replyMessage = null;
      _busy = true;
      _stopRequested = false;
      _error = null;
    });
    _bottom();
    try {
      await _saveHistory();
      if (!mounted || _stopRequested) return;
      final answer = await ref
          .read(apiClientProvider)
          .askAiTeacher(
            prompt: aiPrompt,
            taskType: 'question',
            language: _language ?? normalizeAdminLanguage(language),
          );
      if (!mounted || _stopRequested) return;
      setState(
        () => _messages.add((
          user: false,
          text: answer,
          time: DateTime.now(),
          replyText: null,
          replyUser: null,
        )),
      );
      await _saveHistory();
    } catch (_) {
      if (mounted && !_stopRequested) {
        setState(() {
          _error = 'Could not get a response. Please try again.';
          if (_input.text.isEmpty) {
            _input.text = prompt;
            _replyMessage = reply;
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _bottom();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final visibleMessages = _messages
        .where(
          (message) =>
              message.text.toLowerCase().contains(_searchQuery.toLowerCase()),
        )
        .toList();
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back),
                ),
                Container(
                  width: 34,
                  height: 34,
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        Color(0xFF29CFFF),
                        Color(0xFF6558FF),
                        Color(0xFFDA54ED),
                        Color(0xFF29CFFF),
                      ],
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.surface,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Airo AI',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      Text('AI Assistant'),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Search conversation',
                  icon: Icon(_searchOpen ? Icons.close : Icons.search),
                  onPressed: () => setState(() {
                    _searchOpen = !_searchOpen;
                    _searchQuery = '';
                  }),
                ),
                PopupMenuButton<String>(
                  tooltip: 'AI options',
                  enabled:
                      !_busy &&
                      !_loading &&
                      !_historyFailed &&
                      !_listening &&
                      !_voiceStarting,
                  onSelected: _chooseOption,
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem(
                      value: 'en',
                      checked:
                          (_language ?? normalizeAdminLanguage(language)) ==
                          'en',
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'English',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    CheckedPopupMenuItem(
                      value: 'ta',
                      checked:
                          (_language ?? normalizeAdminLanguage(language)) ==
                          'ta',
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'தமிழ்',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    CheckedPopupMenuItem(
                      value: 'si',
                      checked:
                          (_language ?? normalizeAdminLanguage(language)) ==
                          'si',
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'සිංහල',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'clear',
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.add_comment_outlined, size: 18),
                            SizedBox(width: 8),
                            Expanded(child: Text('New conversation')),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 1),
            if (_searchOpen)
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  autofocus: true,
                  onChanged: (value) => setState(() => _searchQuery = value),
                  decoration: const InputDecoration(
                    hintText: 'Search conversation',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            padding: const EdgeInsets.all(12),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: SweepGradient(
                                colors: [
                                  Color(0xFF29CFFF),
                                  Color(0xFF6558FF),
                                  Color(0xFFDA54ED),
                                  Color(0xFF29CFFF),
                                ],
                              ),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: colors.surface,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'How can I help you?',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: _isMemberAi
                          ? const EdgeInsets.fromLTRB(16, 96, 16, 16)
                          : const EdgeInsets.all(16),
                      itemCount: visibleMessages.length,
                      itemBuilder: (context, index) {
                        final message = visibleMessages[index];
                        final messageDate = message.time.toLocal();
                        final now = DateTime.now();
                        final today = DateTime(now.year, now.month, now.day);
                        final yesterday = DateTime(
                          now.year,
                          now.month,
                          now.day - 1,
                        );
                        final day = DateTime(
                          messageDate.year,
                          messageDate.month,
                          messageDate.day,
                        );

                        final showDate =
                            index == 0 ||
                            !DateUtils.isSameDay(
                              visibleMessages[index - 1].time.toLocal(),
                              messageDate,
                            );

                        final formattedDate = DateFormat('dd MMM yyyy')
                            .format(messageDate);

                        final dateLabel = day == today
                            ? 'Today - $formattedDate'
                            : day == yesterday
                            ? 'Yesterday - $formattedDate'
                            : formattedDate;
                        return Align(
                          alignment: message.user
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: _wrapAiMessageBubble(
                            message,
                            Container(
                              constraints: const BoxConstraints(maxWidth: 650),
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: message.user
                                    ? colors.primaryContainer
                                    : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (showDate)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 10,
                                      ),
                                      child: Text(
                                        dateLabel,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colors.onSurfaceVariant,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  if (_isMemberAi && message.replyText != null)
                                    _buildSavedReplyQuote(message),
                                  _isMemberAi
                                      ? Text(message.text)
                                      : SelectableText(message.text),
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    widthFactor: 1,
                                    child: Text(
                                      DateFormat('h:mm a').format(messageDate),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  if (!message.user)
                                    Wrap(
                                      children: [
                                        IconButton(
                                          tooltip: 'Like',
                                          icon: Icon(
                                            _feedback[message] == 1
                                                ? Icons.thumb_up
                                                : Icons.thumb_up_outlined,
                                            size: 18,
                                          ),
                                          onPressed: () => setState(() {
                                            if (_feedback[message] == 1) {
                                              _feedback.remove(message);
                                            } else {
                                              _feedback[message] = 1;
                                            }
                                          }),
                                        ),
                                        IconButton(
                                          tooltip: 'Dislike',
                                          icon: Icon(
                                            _feedback[message] == -1
                                                ? Icons.thumb_down
                                                : Icons.thumb_down_outlined,
                                            size: 18,
                                          ),
                                          onPressed: () => setState(() {
                                            if (_feedback[message] == -1) {
                                              _feedback.remove(message);
                                            } else {
                                              _feedback[message] = -1;
                                            }
                                          }),
                                        ),
                                        IconButton(
                                          tooltip: 'Regenerate response',
                                          icon: const Icon(
                                            Icons.refresh,
                                            size: 18,
                                          ),
                                          onPressed:
                                              _listening ||
                                                  _voiceStarting ||
                                                  _busy ||
                                                  _loading ||
                                                  _historyFailed ||
                                                  _picking ||
                                                  _attachmentName != null
                                              ? null
                                              : () async {
                                                  final position = _messages
                                                      .indexOf(message);
                                                  for (
                                                    int i = position - 1;
                                                    i >= 0;
                                                    i--
                                                  ) {
                                                    if (_messages[i].user) {
                                                      if (_input.text
                                                          .trim()
                                                          .isNotEmpty) {
                                                        ScaffoldMessenger.of(
                                                          context,
                                                        ).showSnackBar(
                                                          const SnackBar(
                                                            content: Text(
                                                              'Send or clear your current draft first.',
                                                            ),
                                                          ),
                                                        );
                                                        return;
                                                      }
                                                      _input.text =
                                                          _messages[i].text;
                                                      await _send(language);
                                                      return;
                                                    }
                                                  }
                                                },
                                        ),
                                        IconButton(
                                          tooltip: 'Copy',
                                          icon: const Icon(
                                            Icons.copy,
                                            size: 18,
                                          ),
                                          onPressed: () => Clipboard.setData(
                                            ClipboardData(text: message.text),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Share',
                                          icon: const Icon(
                                            Icons.share,
                                            size: 18,
                                          ),
                                          onPressed: () async {
                                            await SharePlus.instance.share(
                                              ShareParams(text: message.text),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (_busy && !_stopRequested) const LinearProgressIndicator(),
            if (_busy && !_stopRequested)
              TextButton.icon(
                onPressed: _stopResponse,
                icon: const Icon(Icons.stop),
                label: const Text('Stop response'),
              ),
            if (_listening || _voiceStarting)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.mic, color: colors.error),
                    const SizedBox(width: 8),
                    Text(
                      _voiceStarting
                          ? 'Starting microphone...'
                          : 'Listening...',
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(_error!, style: TextStyle(color: colors.error)),
              ),
            if (_isMemberAi && _replyMessage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border(
                    left: BorderSide(color: colors.primary, width: 4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.reply, color: colors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _replyMessage!.user ? 'You' : 'Airo AI',
                            style: TextStyle(
                              color: colors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            _replyMessage!.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cancel reply',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _replyMessage = null),
                    ),
                  ],
                ),
              ),
            if (_attachmentName != null)
              Column(
                children: [
                  if (_photoBytes != null)
                    Image.memory(
                      _photoBytes!,
                      height: 100,
                      errorBuilder: (_, _, _) =>
                          const Text('Preview unavailable'),
                    ),
                  ListTile(
                    title: Text(_attachmentName!),
                    subtitle: const Text(
                      'Preview only: AI attachment upload is not supported by the current API.',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _attachmentName = null;
                        _photoBytes = null;
                      }),
                    ),
                  ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  PopupMenuButton<String>(
                    tooltip: 'Attach',
                    enabled:
                        !_busy &&
                        !_loading &&
                        !_historyFailed &&
                        !_picking &&
                        !_listening &&
                        !_voiceStarting,
                    icon: Icon(
                      Icons.add,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? (!_historyFailed &&
                                    !_picking &&
                                    !_listening &&
                                    !_voiceStarting
                                ? Theme.of(context).colorScheme.onSurface
                                : Theme.of(context).disabledColor)
                          : null,
                    ),
                    onSelected: _pickAttachment,
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'Photos',
                        child: Text('Photos'),
                      ),
                      const PopupMenuItem(
                        value: 'Document',
                        child: Text('Document'),
                      ),
                      const PopupMenuItem(
                        value: 'Camera',
                        child: Text('Camera'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Focus(
                      onKeyEvent: (_, event) {
                        if (event.logicalKey != LogicalKeyboardKey.enter &&
                            event.logicalKey !=
                                LogicalKeyboardKey.numpadEnter) {
                          return KeyEventResult.ignored;
                        }
                        if (HardwareKeyboard.instance.isShiftPressed ||
                            (_input.value.composing.isValid &&
                                !_input.value.composing.isCollapsed)) {
                          return KeyEventResult.ignored;
                        }
                        if (event is KeyDownEvent) {
                          _send(language);
                        }
                        return KeyEventResult.handled;
                      },
                      child: TextField(
                        controller: _input,
                        focusNode: _replyFocus,
                        enabled:
                            !_loading &&
                            !_historyFailed &&
                            !_listening &&
                            !_voiceStarting,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,

                        decoration: InputDecoration(
                          hintText: 'Ask anything',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: _listening ? 'Stop listening' : 'Voice input',
                    onPressed:
                        _busy ||
                            _loading ||
                            _historyFailed ||
                            _picking ||
                            _voiceStarting
                        ? null
                        : () => _toggleVoiceInput(language),
                    icon: Icon(
                      _listening ? Icons.mic_off : Icons.mic_none,
                      color: _listening ? colors.error : colors.primary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Send',
                    onPressed:
                        _listening ||
                            _voiceStarting ||
                            _busy ||
                            _loading ||
                            _historyFailed ||
                            _picking ||
                            _attachmentName != null
                        ? null
                        : () => _send(language),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
