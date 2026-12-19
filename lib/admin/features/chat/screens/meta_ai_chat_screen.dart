import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/services/admin_ai_history.dart';

class MetaAiChatScreen extends ConsumerStatefulWidget {
  const MetaAiChatScreen({super.key});

  @override
  ConsumerState<MetaAiChatScreen> createState() => _MetaAiChatScreenState();
}

class _MetaAiChatScreenState extends ConsumerState<MetaAiChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final stt.SpeechToText _speech = stt.SpeechToText();
  final List<AdminAiMessage> _messages = [];
  late final String _adminId;
  bool _historyLoading = true;
  bool _historyFailed = false;

  @override
  void initState() {
    super.initState();
    _adminId = ref.read(sessionProvider)?.user.id ?? '';
    _loadHistory();
  }

  bool get _sameAdmin =>
      mounted &&
      _adminId.isNotEmpty &&
      ref.read(sessionProvider)?.user.id == _adminId;

  Future<void> _loadHistory() async {
    try {
      final history = await AdminAiHistory.load(_adminId);
      if (!_sameAdmin) return;

      setState(() {
        _messages
          ..clear()
          ..addAll(history);
        _historyLoading = false;
        _historyFailed = false;
      });

      _scrollToLatest();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _historyLoading = false;
        _historyFailed = true;
      });
    }
  }

  Future<bool> _saveHistory() async {
    try {
      if (!_sameAdmin) return false;

      await AdminAiHistory.save(_adminId, List<AdminAiMessage>.of(_messages));

      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save AI conversation history'),
          ),
        );
      }
      return false;
    }
  }

  _TextAttachment? _attachment;
  bool _isSending = false;
  bool _isPickingAttachment = false;
  bool _isListening = false;
  bool _isStartingVoice = false;
  bool _speechReady = false;
  String _voiceDraft = '';

  String _text(
    String language, {
    required String english,
    required String tamil,
    required String sinhala,
  }) {
    return adminUiText(
      language,
      english: english,
      tamil: tamil,
      sinhala: sinhala,
    );
  }

  @override
  void dispose() {
    unawaited(_speech.cancel());
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendMessage() async {
    final message = _messageController.text.trim();
    final attachment = _attachment;
    if (!_sameAdmin ||
        _historyLoading ||
        _historyFailed ||
        (message.isEmpty && attachment == null) ||
        _isSending ||
        _isListening ||
        _isStartingVoice) {
      return;
    }

    final language = ref.read(languageProvider);
    setState(() {
      _messages.add(
        AdminAiMessage(
          text: message,
          isUser: true,
          attachmentName: attachment?.name,
        ),
      );
      _messageController.clear();
      _attachment = null;
      _isSending = true;
    });
    _scrollToLatest();

    final saved = await _saveHistory();
    if (!_sameAdmin) return;

    if (!saved) {
      setState(() => _isSending = false);
      return;
    }

    final conversation = _messages.skip(
      _messages.length > 12 ? _messages.length - 12 : 0,
    );
    final prompt = [
      'Continue this conversation as Airo AI. Reply to the latest user message.',
      for (final item in conversation)
        '${item.isUser ? 'User' : 'Assistant'}: ${item.text}',
      if (attachment != null) ...[
        if (message.isEmpty) 'Please help me with the attached file.',
        'Attached file: ${attachment.name}',
        'File contents:\n${attachment.contents}',
      ],
    ].join('\n\n');

    try {
      final response = await ref
          .read(apiClientProvider)
          .askAiTeacher(
            prompt: prompt,
            taskType: 'question',
            language: normalizeAdminLanguage(language),
          );
      if (!_sameAdmin) return;
      setState(
        () => _messages.add(AdminAiMessage(text: response, isUser: false)),
      );
    } catch (error) {
      if (!_sameAdmin) return;
      setState(() {
        _messages.add(
          AdminAiMessage(
            text: _text(
              language,
              english: 'I couldnâ€™t get a response: $error',
              tamil:
                  'à®ªà®¤à®¿à®²à¯ à®ªà¯†à®± à®®à¯à®Ÿà®¿à®¯à®µà®¿à®²à¯à®²à¯ˆ: $error',
              sinhala:
                  'à¶´à·Šâ€à¶»à¶­à·’à¶ à·à¶»à¶ºà¶šà·Š à¶½à¶¶à·à¶œà¶­ à¶±à·œà·„à·à¶šà·’ à·€à·’à¶º: $error',
            ),
            isUser: false,
            isError: true,
          ),
        );
      });
    } finally {
      if (_sameAdmin) {
        await _saveHistory();
      }
      if (mounted) {
        setState(() => _isSending = false);
        _scrollToLatest();
      }
    }
  }

  Future<void> _pickAttachment(String language) async {
    if (_isSending || _isPickingAttachment || _isListening) return;
    setState(() => _isPickingAttachment = true);
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const [
          'txt',
          'md',
          'csv',
          'json',
          'yaml',
          'yml',
          'xml',
          'html',
          'log',
        ],
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 512 * 1024) {
        throw const FormatException('File exceeds the 512 KB limit.');
      }
      final contents = utf8.decode(bytes);
      if (!mounted) return;
      setState(() => _attachment = _TextAttachment(file.name, contents));
    } on FormatException {
      if (!mounted) return;
      _showMessage(
        _text(
          language,
          english: 'Choose a readable text file under 512 KB.',
          tamil: '512 KB-à®•à¯à®•à¯à®³à¯ à®‰à®³à¯à®³ à®µà®¾à®šà®¿à®•à¯à®•à®•à¯à®•à¯‚à®Ÿà®¿à®¯ à®‰à®°à¯ˆà®•à¯ à®•à¯‹à®ªà¯à®ªà¯ˆà®¤à¯ à®¤à¯‡à®°à¯à®¨à¯à®¤à¯†à®Ÿà¯à®•à¯à®•à®µà¯à®®à¯.',
          sinhala: '512 KB à¶§ à¶…à¶©à·” à¶šà·’à¶ºà·€à·’à¶º à·„à·à¶šà·’ à¶´à·™à·… à¶œà·œà¶±à·”à·€à¶šà·Š à¶­à·à¶»à¶±à·Šà¶±.',
        ),
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        _text(
          language,
          english: 'Could not attach the file: $error',
          tamil:
              'à®•à¯‹à®ªà¯à®ªà¯ˆ à®‡à®£à¯ˆà®•à¯à®• à®®à¯à®Ÿà®¿à®¯à®µà®¿à®²à¯à®²à¯ˆ: $error',
          sinhala:
              'à¶œà·œà¶±à·”à·€ à¶…à¶¸à·”à¶«à·à¶œà¶­ à¶±à·œà·„à·à¶š: $error',
        ),
      );
    } finally {
      if (mounted) setState(() => _isPickingAttachment = false);
    }
  }

  Future<void> _toggleVoiceInput(String language) async {
    if (_isStartingVoice) return;
    if (_isListening) {
      try {
        await _speech.stop();
      } catch (error) {
        if (mounted) _showMessage('Could not stop voice input: $error');
      } finally {
        if (mounted) setState(() => _isListening = false);
      }
      return;
    }
    if (_isSending || _isPickingAttachment) return;

    setState(() => _isStartingVoice = true);
    try {
      if (!_speechReady) {
        _speechReady = await _speech.initialize(
          onStatus: (status) {
            if (mounted) {
              setState(() => _isListening = status == 'listening');
            }
          },
          onError: (error) {
            if (mounted) {
              setState(() => _isListening = false);
              _showMessage('Voice input: ${error.errorMsg}');
            }
          },
        );
      }
      if (!mounted) return;
      if (!_speechReady) {
        _showMessage(
          _text(
            language,
            english: 'Speech recognition is unavailable. Check microphone permission.',
            tamil: 'à®•à¯à®°à®²à¯ à®…à®±à®¿à®¤à®²à¯ à®•à®¿à®Ÿà¯ˆà®•à¯à®•à®µà®¿à®²à¯à®²à¯ˆ. à®®à¯ˆà®•à¯à®°à¯‹à®ƒà®ªà¯‹à®©à¯ à®…à®©à¯à®®à®¤à®¿à®¯à¯ˆà®šà¯ à®šà®°à®¿à®ªà®¾à®°à¯à®•à¯à®•à®µà¯à®®à¯.',
            sinhala: 'à·„à¶¬ à·„à¶³à·”à¶±à·à¶œà·à¶±à·“à¶¸ à¶½à¶¶à·à¶œà¶­ à¶±à·œà·„à·à¶š. à¶¸à¶ºà·’à¶šà·Šâ€à¶»à·†à·à¶± à¶…à·€à·ƒà¶»à¶º à¶´à¶»à·“à¶šà·Šà·‚à· à¶šà¶»à¶±à·Šà¶±.',
          ),
        );
        return;
      }

      final localeId = await _speechLocale(language);
      if (!mounted) return;
      if (localeId == null) {
        _showMessage(
          _text(
            language,
            english: 'Speech recognition is not available in this language.',
            tamil: 'à®‡à®¨à¯à®¤ à®®à¯Šà®´à®¿à®¯à®¿à®²à¯ à®•à¯à®°à®²à¯ à®…à®±à®¿à®¤à®²à¯ à®•à®¿à®Ÿà¯ˆà®•à¯à®•à®µà®¿à®²à¯à®²à¯ˆ.',
            sinhala: 'à¶¸à·™à¶¸ à¶·à·à·‚à·à·€à·™à¶±à·Š à·„à¶¬ à·„à¶³à·”à¶±à·à¶œà·à¶±à·“à¶¸ à¶½à¶¶à·à¶œà¶­ à¶±à·œà·„à·à¶š.',
          ),
        );
        return;
      }

      _voiceDraft = _messageController.text.trimRight();
      setState(() => _isListening = true);
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(localeId: localeId),
        onResult: (result) {
          if (!mounted || result.recognizedWords.isEmpty) return;
          final text = _voiceDraft.isEmpty
              ? result.recognizedWords
              : '$_voiceDraft ${result.recognizedWords}';
          _messageController.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        },
      );
    } catch (error) {
      if (mounted) {
        setState(() => _isListening = false);
        _showMessage(
          _text(
            language,
            english: 'Could not start voice input: $error',
            tamil:
                'à®•à¯à®°à®²à¯ à®‰à®³à¯à®³à¯€à®Ÿà¯à®Ÿà¯ˆà®¤à¯ à®¤à¯Šà®Ÿà®™à¯à®• à®®à¯à®Ÿà®¿à®¯à®µà®¿à®²à¯à®²à¯ˆ: $error',
            sinhala:
                'à·„à¶¬ à¶†à¶¯à·à¶±à¶º à¶†à¶»à¶¸à·Šà¶· à¶šà·… à¶±à·œà·„à·à¶š: $error',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isStartingVoice = false);
    }
  }

  Future<String?> _speechLocale(String language) async {
    final target = switch (normalizeAdminLanguage(language)) {
      'ta' => 'ta',
      'si' => 'si',
      _ => 'en',
    };
    final locales = await _speech.locales();
    for (final locale in locales) {
      final code = locale.localeId.toLowerCase().replaceAll('_', '-');
      if (code == target || code.startsWith('$target-')) return locale.localeId;
    }
    if (!kIsWeb) return null;
    return switch (target) {
      'ta' => 'ta-IN',
      'si' => 'si-LK',
      _ => 'en-US',
    };
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            const _AiroAiMark(size: 34),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Airo AI', style: TextStyle(fontSize: 17)),
                Text('AI Assistant', style: TextStyle(fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _historyLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _historyFailed
                  ? Center(
                      child: TextButton(
                        onPressed: () {
                          setState(() {
                            _historyLoading = true;
                            _historyFailed = false;
                          });
                          _loadHistory();
                        },
                        child: const Text('Could not load history. Retry'),
                      ),
                    )
                  : _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const _AiroAiMark(size: 72),
                            const SizedBox(height: 12),
                            Text(
                              _text(
                                language,
                                english: 'Hi! I\u2019m Airo AI. How can I help you today?',
                                tamil: 'à®µà®£à®•à¯à®•à®®à¯! à®¨à®¾à®©à¯ Airo AI. à®‡à®©à¯à®±à¯ à®¨à®¾à®©à¯ à®Žà®ªà¯à®ªà®Ÿà®¿ à®‰à®¤à®µà®²à®¾à®®à¯?',
                                sinhala: 'à¶†à¶ºà·”à¶¶à·à·€à¶±à·Š! à¶¸à¶¸ Airo AI. à¶…à¶¯ à¶”à¶¶à¶§ à¶‹à¶¯à·€à·Š à¶šà¶»à¶±à·Šà¶±à·š à¶šà·™à·ƒà·šà¶¯?',
                              ),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: _messages.length + (_isSending ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _messages.length) {
                          return _buildTypingIndicator(colors, language);
                        }
                        return _buildMessageBubble(_messages[index], colors);
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_attachment != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.insert_drive_file_outlined,
                              color: colors.onSurfaceVariant,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _attachment!.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              key: const ValueKey('airo-ai-remove-attachment'),
                              tooltip: _text(
                                language,
                                english: 'Remove attachment',
                                tamil:
                                    'à®‡à®£à¯ˆà®ªà¯à®ªà¯ˆ à®…à®•à®±à¯à®±à¯',
                                sinhala: 'à¶‡à¶¸à·”à¶«à·”à¶¸ à¶‰à·€à¶­à·Š à¶šà¶»à¶±à·Šà¶±',
                              ),
                              onPressed: () =>
                                  setState(() => _attachment = null),
                              icon: const Icon(Icons.close, size: 18),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        IconButton(
                          key: const ValueKey('airo-ai-attach-button'),
                          tooltip: _text(
                            language,
                            english: 'Attach text file',
                            tamil: 'à®‰à®°à¯ˆ à®•à¯‹à®ªà¯à®ªà¯ˆ à®‡à®£à¯ˆà®•à¯à®•à®µà¯à®®à¯',
                            sinhala: 'à¶´à·™à·… à¶œà·œà¶±à·”à·€à¶šà·Š à¶…à¶¸à·”à¶«à¶±à·Šà¶±',
                          ),
                          onPressed:
                              _isSending || _isPickingAttachment || _isListening
                              ? null
                              : () => _pickAttachment(language),
                          icon: _isPickingAttachment
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  Icons.add,
                                  color:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? colors.onSurface
                                      : null,
                                ),
                        ),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('airo-ai-message-input'),
                            controller: _messageController,
                            minLines: 1,
                            maxLines: 5,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                            decoration: InputDecoration(
                              hintText: _text(
                                language,
                                english: 'Ask anything',
                                tamil: 'à®Žà®¤à¯ˆà®¯à¯à®®à¯ à®•à¯‡à®³à¯à®™à¯à®•à®³à¯',
                                sinhala: 'à¶•à¶±à·‘à¶¸ à¶¯à·™à¶ºà¶šà·Š à¶…à·ƒà¶±à·Šà¶±',
                              ),
                              filled: true,
                              fillColor: colors.surfaceContainerHighest,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(26),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('airo-ai-voice-button'),
                          tooltip: _text(
                            language,
                            english: _isListening
                                ? 'Stop voice input'
                                : 'Voice input',
                            tamil: _isListening
                                ? 'à®•à¯à®°à®²à¯ à®‰à®³à¯à®³à¯€à®Ÿà¯à®Ÿà¯ˆ à®¨à®¿à®±à¯à®¤à¯à®¤à¯'
                                : 'à®•à¯à®°à®²à¯ à®‰à®³à¯à®³à¯€à®Ÿà¯',
                            sinhala: _isListening
                                ? 'à·„à¶¬ à¶†à¶¯à·à¶±à¶º à¶±à·€à¶­à·Šà·€à¶±à·Šà¶±'
                                : 'à·„à¶¬ à¶†à¶¯à·à¶±à¶º',
                          ),
                          onPressed: _isSending || _isPickingAttachment
                              ? null
                              : () => _toggleVoiceInput(language),
                          color: _isListening ? colors.error : colors.onSurface,
                          icon: Icon(_isListening ? Icons.mic : Icons.mic_none),
                        ),
                        IconButton(
                          key: const ValueKey('airo-ai-send-button'),
                          tooltip: _text(
                            language,
                            english: 'Send',
                            tamil: 'à®…à®©à¯à®ªà¯à®ªà¯',
                            sinhala: 'à¶ºà·€à¶±à·Šà¶±',
                          ),
                          onPressed:
                              _historyLoading ||
                                  _historyFailed ||
                                  _isSending ||
                                  _isListening ||
                                  _isStartingVoice
                              ? null
                              : _sendMessage,
                          icon: Icon(Icons.send, color: colors.primary),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(AdminAiMessage message, ColorScheme colors) {
    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          color: message.isError
              ? colors.errorContainer
              : message.isUser
              ? colors.primary
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(message.isUser ? 18 : 4),
            bottomRight: Radius.circular(message.isUser ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (message.attachmentName != null) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.insert_drive_file_outlined,
                    size: 16,
                    color: message.isUser ? colors.onPrimary : colors.onSurface,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      message.attachmentName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: message.isUser
                            ? colors.onPrimary
                            : colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              if (message.text.isNotEmpty) ...[
                const SizedBox(height: 6),
                SelectableText(
                  message.text,
                  style: TextStyle(
                    color: message.isUser ? colors.onPrimary : colors.onSurface,
                    height: 1.4,
                  ),
                ),
              ],
            ] else
              SelectableText(
                message.text,
                style: TextStyle(
                  color: message.isError
                      ? colors.onErrorContainer
                      : message.isUser
                      ? colors.onPrimary
                      : colors.onSurface,
                  height: 1.4,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(ColorScheme colors, String language) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _AiroAiMark(size: 20),
            const SizedBox(width: 8),
            Text(
              _text(
                language,
                english: 'Airo AI is typingâ€¦',
                tamil: 'Airo AI à®ªà®¤à®¿à®²à®³à®¿à®•à¯à®•à®¿à®±à®¤à¯â€¦',
                sinhala:
                    'Airo AI à¶´à·Šâ€à¶»à¶­à·’à¶ à·à¶» à¶¯à¶šà·Šà·€à¶ºà·’â€¦',
              ),
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextAttachment {
  const _TextAttachment(this.name, this.contents);

  final String name;
  final String contents;
}

class _AiroAiMark extends StatelessWidget {
  const _AiroAiMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(
          colors: [
            Color(0xFF00D2FF),
            Color(0xFF3A7BD5),
            Color(0xFF8A3FFC),
            Color(0xFFE949A8),
            Color(0xFFFFC857),
            Color(0xFF00D2FF),
          ],
        ),
      ),
      child: const DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white),
      ),
    );
  }
}
