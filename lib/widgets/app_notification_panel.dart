import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/app_notification.dart';
import '../services/app_notification_store.dart';

typedef NotificationTranslate = String Function(
  String english,
  String tamil,
  String sinhala,
);

class AppNotificationPanel extends StatefulWidget {
  const AppNotificationPanel({
    super.key,
    required this.store,
    required this.translate,
    required this.onOpen,
  });

  final AppNotificationStore store;
  final NotificationTranslate translate;
  final Future<void> Function(AppNotification item) onOpen;

  @override
  State<AppNotificationPanel> createState() => _AppNotificationPanelState();
}

class _AppNotificationPanelState extends State<AppNotificationPanel> {
  static const _accent = Color(0xFF1B9A85);

  NotificationCategory? _category;
  int _visibleCount = 20;

  String _t(String en, String ta, String si) => widget.translate(en, ta, si);

  String _categoryLabel(NotificationCategory? category) {
    return switch (category) {
      null => _t('All', 'அனைத்தும்', 'සියල්ල'),
      NotificationCategory.chat => _t('Chats', 'உரையாடல்கள்', 'කතාබස්'),
      NotificationCategory.notice => _t('Notices', 'அறிவிப்புகள்', 'නිවේදන'),
      NotificationCategory.meeting => _t('Meetings', 'கூட்டங்கள்', 'රැස්වීම්'),
      NotificationCategory.quiz => _t('Quizzes', 'வினாடி வினா', 'ප්‍රශ්නාවලි'),
    };
  }

  IconData _categoryIcon(NotificationCategory category) {
    return switch (category) {
      NotificationCategory.chat => Icons.chat_bubble_outline,
      NotificationCategory.notice => Icons.campaign_outlined,
      NotificationCategory.meeting => Icons.videocam_outlined,
      NotificationCategory.quiz => Icons.assignment_outlined,
    };
  }

  Color _categoryColor(NotificationCategory category) {
    return switch (category) {
      NotificationCategory.chat => _accent,
      NotificationCategory.notice => const Color(0xFFD97706),
      NotificationCategory.meeting => const Color(0xFF2563EB),
      NotificationCategory.quiz => const Color(0xFF8055BD),
    };
  }

  String _relativeTime(DateTime time) {
    final difference = DateTime.now().difference(time);

    if (difference.inMinutes < 1) {
      return _t('Just now', 'இப்போது', 'දැන්');
    }

    if (difference.inHours < 1) {
      final n = difference.inMinutes;
      return _t('$n min ago', '$n நிமிடங்களுக்கு முன்', 'මිනිත්තු $n කට පෙර');
    }

    if (difference.inDays < 1) {
      final n = difference.inHours;
      return _t('$n hr ago', '$n மணிநேரத்திற்கு முன்', 'පැය $n කට පෙර');
    }

    return DateFormat('dd MMM yyyy, h:mm a').format(time.toLocal());
  }

  Future<void> _openNotification(AppNotification item) async {
    try {
      await widget.onOpen(item);

      if (mounted && item.category != NotificationCategory.chat) {
        widget.store.markAsRead(item.id);
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            _t(
              'Unable to open notification.',
              'அறிவிப்பைத் திறக்க முடியவில்லை.',
              'දැනුම්දීම විවෘත කළ නොහැක.',
            ),
          ),
        ),
      );
    }
  }

  Widget _notificationTile(AppNotification item) {
    final colors = Theme.of(context).colorScheme;
    final accent = _categoryColor(item.category);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: item.isUnread ? colors.surfaceContainerHighest : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openNotification(item),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: accent.withValues(alpha: 0.12),
                child: Icon(
                  _categoryIcon(item.category),
                  color: accent,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: item.isUnread
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    if (item.isImportant) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.priority == NotificationPriority.urgent
                            ? _t('Urgent', 'அவசரம்', 'හදිසි')
                            : _t('Important', 'முக்கியம்', 'වැදගත්'),
                        style: const TextStyle(
                          color: Color(0xFFD97706),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      item.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _relativeTime(item.createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.isUnread)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 7),
                  decoration: const BoxDecoration(
                    color: _accent,
                    shape: BoxShape.circle,
                  ),
                ),
              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                iconSize: 19,
                onSelected: (value) {
                  if (value == 'read') {
                    widget.store.markAsRead(item.id);
                  } else if (value == 'delete') {
                    widget.store.deleteNotification(item.id);
                  }
                },
                itemBuilder: (context) => [
                  if (item.isUnread)
                    PopupMenuItem(
                      value: 'read',
                      child: Text(
                        _t(
                          'Mark as read',
                          'படித்ததாகக் குறி',
                          'කියවූ ලෙස සලකුණු කරන්න',
                        ),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(_t('Delete', 'நீக்கு', 'මකන්න')),
                  ),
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

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final items = widget.store
            .filtered(_category)
            .where((item) => item.isUnread)
            .toList();
        final visible = items.take(_visibleCount).toList();

        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.72,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: _accent,
                          child: Icon(
                            Icons.notifications_outlined,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _t(
                                  'Notifications',
                                  'அறிவிப்புகள்',
                                  'දැනුම්දීම්',
                                ),
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${widget.store.unreadCount} ${_t('unread', 'படிக்காதவை', 'නොකියවූ')}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: widget.store.unreadCount == 0
                            ? null
                            : widget.store.markAllAsRead,
                        icon: const Icon(Icons.done_all, size: 18),
                        label: Text(
                          _t(
                            'Mark all as read',
                            'அனைத்தையும் படித்ததாகக் குறி',
                            'සියල්ල කියවූ ලෙස සලකුණු කරන්න',
                          ),
                        ),
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final category in <NotificationCategory?>[
                            null,
                            ...NotificationCategory.values,
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(_categoryLabel(category)),
                                selected: _category == category,
                                onSelected: (_) {
                                  setState(() {
                                    _category = category;
                                    _visibleCount = 20;
                                  });
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (widget.store.error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _t(
                            'Unable to load or save notifications.',
                            'அறிவிப்புகளை ஏற்றவோ சேமிக்கவோ முடியவில்லை.',
                            'දැනුම්දීම් පූරණය හෝ සුරැකීම අසාර්ථකයි.',
                          ),
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    Expanded(
                      child: widget.store.isLoading && items.isEmpty
                          ? const Center(child: CircularProgressIndicator())
                          : items.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.notifications_off_outlined,
                                    size: 42,
                                    color: colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    widget.store.error != null
                                        ? _t(
                                            'Notifications unavailable',
                                            'அறிவிப்புகள் கிடைக்கவில்லை',
                                            'දැනුම්දීම් නොමැත',
                                          )
                                        : _t(
                                            "You're all caught up!",
                                            'அனைத்தும் புதுப்பிக்கப்பட்டுள்ளன!',
                                            'ඔබ සියල්ල කියවා ඇත!',
                                          ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              itemCount:
                                  visible.length +
                                  (items.length > visible.length ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == visible.length) {
                                  return TextButton(
                                    onPressed: () {
                                      setState(() {
                                        _visibleCount += 20;
                                      });
                                    },
                                    child: Text(
                                      _t(
                                        'Load more',
                                        'மேலும் காண்க',
                                        'තවත් පෙන්වන්න',
                                      ),
                                    ),
                                  );
                                }

                                return _notificationTile(visible[index]);
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
