import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';

class MetaAiChatScreen extends ConsumerStatefulWidget {
  const MetaAiChatScreen({super.key});

  @override
  ConsumerState<MetaAiChatScreen> createState() => _MetaAiChatScreenState();
}

class _MetaAiChatScreenState extends ConsumerState<MetaAiChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final List<_MetaAiMessage> _messages = [];
  bool _isSending = false;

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
  void initState() {
    super.initState();
    _messages.add(
      _MetaAiMessage(
        text: _text(
          ref.read(languageProvider),
          english: 'Hi! I’m Meta AI. How can I help you today?',
          tamil: 'வணக்கம்! நான் Meta AI. இன்று உங்களுக்கு எப்படி உதவலாம்?',
          sinhala: 'ආයුබෝවන්! මම Meta AI. අද ඔබට උදව් කරන්නේ කෙසේද?',
        ),
        isUser: false,
      ),
    );
  }

  @override
  void dispose() {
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
    if (message.isEmpty || _isSending) return;

    setState(() {
      _messages.add(_MetaAiMessage(text: message, isUser: true));
      _messageController.clear();
      _isSending = true;
    });
    _scrollToLatest();

    final language = ref.read(languageProvider);
    final conversation = _messages.skip(
      _messages.length > 12 ? _messages.length - 12 : 0,
    );
    final prompt = [
      'Continue this conversation as Meta AI. Reply to the latest user message.',
      for (final item in conversation)
        '${item.isUser ? 'User' : 'Assistant'}: ${item.text}',
    ].join('\n\n');

    try {
      final response = await ref
          .read(apiClientProvider)
          .askAiTeacher(
            prompt: prompt,
            taskType: 'question',
            language: normalizeAdminLanguage(language),
          );
      if (!mounted) return;
      setState(
        () => _messages.add(_MetaAiMessage(text: response, isUser: false)),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          _MetaAiMessage(
            text: _text(
              language,
              english: 'I couldn’t get a response: $error',
              tamil: 'பதில் பெற முடியவில்லை: $error',
              sinhala: 'ප්‍රතිචාරයක් ලබාගත නොහැකි විය: $error',
            ),
            isUser: false,
            isError: true,
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
        _scrollToLatest();
      }
    }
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
            const _MetaAiMark(size: 34),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Meta AI', style: TextStyle(fontSize: 17)),
                Text(
                  _text(
                    language,
                    english: 'Ask me anything',
                    tamil: 'எதையும் கேளுங்கள்',
                    sinhala: 'ඕනෑම දෙයක් අසන්න',
                  ),
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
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
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: _text(
                          language,
                          english: 'Message Meta AI',
                          tamil: 'Meta AI-க்கு செய்தி அனுப்புங்கள்',
                          sinhala: 'Meta AI වෙත පණිවිඩයක් යවන්න',
                        ),
                        filled: true,
                        fillColor: colors.surfaceContainerHighest,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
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
                  IconButton.filled(
                    tooltip: _text(
                      language,
                      english: 'Send',
                      tamil: 'அனுப்பு',
                      sinhala: 'යවන්න',
                    ),
                    onPressed: _isSending ? null : _sendMessage,
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(_MetaAiMessage message, ColorScheme colors) {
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
        child: SelectableText(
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
            const _MetaAiMark(size: 20),
            const SizedBox(width: 8),
            Text(
              _text(
                language,
                english: 'Meta AI is typing…',
                tamil: 'Meta AI பதிலளிக்கிறது…',
                sinhala: 'Meta AI ප්‍රතිචාර දක්වයි…',
              ),
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaAiMessage {
  const _MetaAiMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
  });

  final String text;
  final bool isUser;
  final bool isError;
}

class _MetaAiMark extends StatelessWidget {
  const _MetaAiMark({required this.size});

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
