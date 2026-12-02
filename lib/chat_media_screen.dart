import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_settings.dart';
import 'mock_chat_store.dart';

class ChatMediaScreen extends StatefulWidget {
  final List<MemberChatMessage> messages;
  final ValueChanged<MemberChatMessage> onPreview;
  final Future<void> Function(MemberChatMessage) onDownload;
  final String Function(String value)? translate;

  const ChatMediaScreen({
    super.key,
    required this.messages,
    required this.onPreview,
    required this.onDownload,
    this.translate,
  });

  @override
  State<ChatMediaScreen> createState() => _ChatMediaScreenState();
}

class _ChatMediaScreenState extends State<ChatMediaScreen> {
  int _selectedTab = 0;

  static const teal = Color(0xFF1B9A85);

  String _tr(String value) =>
      widget.translate?.call(value) ?? AppSettings.instance.tr(value);

  List<MemberChatMessage> get _media => widget.messages
      .where(
        (message) =>
            message.type == ChatMessageType.image &&
            message.attachmentBytes?.isNotEmpty == true,
      )
      .toList()
      .reversed
      .toList();

  List<MemberChatMessage> get _docs => widget.messages
      .where(
        (message) =>
            message.type == ChatMessageType.document &&
            message.attachmentBytes?.isNotEmpty == true,
      )
      .toList()
      .reversed
      .toList();

  List<({String url, DateTime date})> get _links {
    final pattern = RegExp(
      r'''(?:https?://|www\.)[^\s<>"']+''',
      caseSensitive: false,
    );

    final results = <({String url, DateTime date})>[];

    for (final message in widget.messages.reversed) {
      if (message.type != ChatMessageType.text) continue;

      for (final match in pattern.allMatches(message.content)) {
        final raw = match.group(0) ?? '';
        final cleaned = raw.replaceFirst(RegExp(r'[.,!?;:)\]]+$'), '');

        if (cleaned.isEmpty) continue;

        final url = cleaned.toLowerCase().startsWith('www.')
            ? 'https://$cleaned'
            : cleaned;

        final uri = Uri.tryParse(url);

        if (uri == null ||
            !['http', 'https'].contains(uri.scheme.toLowerCase()) ||
            uri.host.isEmpty) {
          continue;
        }

        results.add((url: url, date: message.sentAt));
      }
    }

    return results;
  }

  String _dateLabel(DateTime value) {
    final date = value.toLocal();
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final day = DateTime(date.year, date.month, date.day);

    if (day == today) return _tr('Today');
    if (day == yesterday) return _tr('Yesterday');

    return DateFormat('dd MMMM yyyy').format(date);
  }

  String _size(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    return '$bytes B';
  }

  void _notify(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr(message))));
  }

  Future<void> _openLink(String url) async {
    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );

      if (!opened) {
        _notify('Could not open link');
      }
    } catch (_) {
      _notify('Could not open link');
    }
  }

  Future<void> _copyLink(String url) async {
    try {
      await Clipboard.setData(ClipboardData(text: url));
      _notify('Link copied');
    } catch (_) {
      _notify('Could not copy link');
    }
  }

  Widget _empty(IconData icon, String message) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: colors.onSurfaceVariant),
          const SizedBox(height: 16),
          Text(
            _tr(message),
            style: TextStyle(fontSize: 16, color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _dateHeader(String date) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 10),
      child: Text(
        date,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildMedia() {
    final media = _media;

    if (media.isEmpty) {
      return _empty(Icons.photo_library_outlined, 'No media shared yet');
    }

    final groups = <String, List<MemberChatMessage>>{};

    for (final message in media) {
      groups.putIfAbsent(_dateLabel(message.sentAt), () => []).add(message);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        for (final entry in groups.entries) ...[
          _dateHeader(entry.key),
          GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
            ),
            itemCount: entry.value.length,
            itemBuilder: (context, index) {
              final message = entry.value[index];

              return GestureDetector(
                onTap: () => widget.onPreview(message),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Image.memory(
                        message.attachmentBytes!,
                        fit: BoxFit.cover,
                        cacheWidth: 360,
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: IconButton(
                          tooltip: _tr('Download'),
                          iconSize: 18,
                          color: Colors.white,
                          icon: const Icon(Icons.download),
                          onPressed: () => widget.onDownload(message),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildLinks() {
    final links = _links;

    if (links.isEmpty) {
      return _empty(Icons.link, 'No links shared yet');
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: links.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final link = links[index];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (index == 0 ||
                _dateLabel(links[index - 1].date) != _dateLabel(link.date))
              _dateHeader(_dateLabel(link.date)),
            ListTile(
              leading: const Icon(Icons.link, color: teal, size: 30),
              title: Text(
                link.url,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: teal),
              ),
              subtitle: Text(DateFormat('h:mm a').format(link.date.toLocal())),
              onTap: () => _openLink(link.url),
              trailing: IconButton(
                tooltip: _tr('Copy link'),
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => _copyLink(link.url),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDocs() {
    final docs = _docs;

    if (docs.isEmpty) {
      return _empty(Icons.description_outlined, 'No documents shared yet');
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: docs.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final message = docs[index];

        final fileName = message.fileName ?? message.content;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (index == 0 ||
                _dateLabel(docs[index - 1].sentAt) !=
                    _dateLabel(message.sentAt))
              _dateHeader(_dateLabel(message.sentAt)),
            ListTile(
              leading: Container(
                width: 48,
                height: 52,
                decoration: BoxDecoration(
                  color: teal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.description_outlined,
                  color: teal,
                  size: 28,
                ),
              ),
              title: Text(
                fileName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${_size(message.attachmentBytes!.length)} - '
                '${DateFormat('h:mm a').format(message.sentAt.toLocal())}',
              ),
              trailing: IconButton(
                tooltip: _tr('Download'),
                icon: const Icon(Icons.download_outlined),
                color: teal,
                onPressed: () => widget.onDownload(message),
              ),
              onTap: () => widget.onDownload(message),
            ),
          ],
        );
      },
    );
  }

  Widget _tab(String title, int index, int count) {
    final selected = _selectedTab == index;
    final colors = Theme.of(context).colorScheme;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedTab = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? teal : colors.outlineVariant,
                width: selected ? 3 : 1,
              ),
            ),
          ),
          child: Text(
            '${_tr(title)} ($count)',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? teal : colors.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_tr('Media, links and docs'))),
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                _tab('Media', 0, _media.length),
                _tab('Links', 1, _links.length),
                _tab('Docs', 2, _docs.length),
              ],
            ),
            Expanded(
              child: switch (_selectedTab) {
                0 => _buildMedia(),
                1 => _buildLinks(),
                _ => _buildDocs(),
              },
            ),
          ],
        ),
      ),
    );
  }
}
