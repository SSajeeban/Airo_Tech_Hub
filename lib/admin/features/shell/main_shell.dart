import '../../../services/admin_chat_notification_adapter.dart';
import '../../../mock_chat_store.dart';
import '../../../widgets/app_notification_panel.dart';
import '../../../services/demo_phone_auth_service.dart';
import '../../../services/app_notification_store.dart';
import '../../../models/app_notification.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../chat_bell.dart';
import '../../../glass_nav_bar.dart';
import '../../../theme_wipe.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_icons.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/admin_lock_provider.dart';
import '../../../app_lock.dart';

String _adminText(
  String language,
  String english,
  String tamil,
  String sinhala,
) {
  switch (language) {
    case 'ta':
      return tamil;
    case 'si':
      return sinhala;
    default:
      return english;
  }
}

class MainShell extends ConsumerStatefulWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  bool _moreOpen = false;
  final _themeButtonKey = GlobalKey();
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  AppNotificationStore? _adminNotifications;

  int? _notificationGroupId(String id) {
    final digits = RegExp(r'\d+').firstMatch(id)?.group(0);
    return digits == null ? null : int.tryParse(digits);
  }

  void _syncAdminChatNotifications() {
    final store = _adminNotifications;

    if (!mounted || store == null || !store.isInitialized) {
      return;
    }

    final session = ref.read(sessionProvider);

    if (session == null ||
        session.token != 'demo_phone_session' ||
        store.recipientId != 'local_admin_${session.user.id}') {
      return;
    }

    final groups = ref.read(groupsProvider);
    final members = ref.read(membersProvider);
    final language = ref.read(languageProvider);

    String translate(String value) {
      switch (value) {
        case 'Chat':
          return _adminText(language, 'Chat', 'உரையாடல்', 'සංවාදය');
        case 'New message':
          return _adminText(
            language,
            'New message',
            'புதிய செய்தி',
            'නව පණිවිඩය',
          );
        default:
          return value;
      }
    }

    final items = <AppNotification>[];

    void collect({
      required int groupId,
      required String contactId,
      required String conversationId,
      required String contactName,
    }) {
      items.addAll(
        AdminChatNotificationAdapter.collect(
          recipientId: store.recipientId,
          adminId: 9001,
          groupId: groupId,
          contactId: contactId,
          conversationId: conversationId,
          contactName: contactName,
          translate: translate,
        ),
      );
    }

    for (final group in groups) {
      final groupId = _notificationGroupId(group.id);

      if (groupId == null) continue;

      collect(
        groupId: groupId,
        contactId: 'group:$groupId',
        conversationId: 'group:$groupId',
        contactName: group.name,
      );
    }

    for (final member in members) {
      final groupIds = <String>{
        if (member.groupId != null) member.groupId!,
        ...member.groupIds,
      };

      int? groupId = 0;

      for (final group in groups) {
        if (groupIds.contains(group.id) || group.name == member.groupName) {
          groupId = _notificationGroupId(group.id);
          break;
        }
      }

      if (groupId == null) continue;

      collect(
        groupId: groupId,
        contactId: 'student:${member.id}',
        conversationId: 'admin:$groupId:${member.id}',
        contactName: member.name,
      );
    }

    store.addNotifications(items);
  }

  void _onAdminNotificationsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _initializeAdminNotifications() async {
    final session = ref.read(sessionProvider);

    if (session == null || session.token != 'demo_phone_session') {
      return;
    }

    final store = AppNotificationStore(
      recipientId: 'local_admin_${session.user.id}',
    );

    _adminNotifications = store;
    store.addListener(_onAdminNotificationsChanged);

    await store.initialize();

    if (!mounted || _adminNotifications != store) return;

    _syncAdminNotifications();
  }

  void _syncAdminNotifications() {
    final store = _adminNotifications;

    if (!mounted || store == null || !store.isInitialized) {
      return;
    }

    final session = ref.read(sessionProvider);

    if (session == null ||
        session.token != 'demo_phone_session' ||
        store.recipientId != 'local_admin_${session.user.id}') {
      return;
    }

    final notices = ref.read(noticesProvider);
    final meetings = ref.read(meetingsProvider);
    final language = ref.read(languageProvider);
    final now = DateTime.now();

    final items = <AppNotification>[];

    for (final notice in notices) {
      final expiresAt = notice.expiresAt;

      if (expiresAt != null && expiresAt.isBefore(now)) {
        continue;
      }

      final title = language == 'ta' && notice.titleTa.isNotEmpty
          ? notice.titleTa
          : language == 'si' && notice.titleSi.isNotEmpty
          ? notice.titleSi
          : notice.title;

      final message = language == 'ta' && notice.contentTa.isNotEmpty
          ? notice.contentTa
          : language == 'si' && notice.contentSi.isNotEmpty
          ? notice.contentSi
          : notice.content;

      items.add(
        AppNotification(
          id: 'admin_notice:${notice.id}',
          recipientId: store.recipientId,
          sourceId: notice.id,
          category: NotificationCategory.notice,
          event: NotificationEvent.noticePublished,
          priority: notice.isPinned
              ? NotificationPriority.important
              : NotificationPriority.normal,
          title: title,
          message: message,
          senderName: notice.author,
          targetId: notice.id,
          createdAt: notice.publishedAt,
        ),
      );
    }

    for (final meeting in meetings) {
      final start = meeting.scheduledTime.toLocal();

      final end = start.add(Duration(minutes: meeting.durationMinutes));

      if (!end.isAfter(now)) continue;

      final dateTime = DateFormat('dd MMM yyyy, hh:mm a').format(start);

      final version = start.toUtc().millisecondsSinceEpoch;

      items.add(
        AppNotification(
          id: 'admin_meeting:${meeting.id}:$version',
          recipientId: store.recipientId,
          sourceId: meeting.id,
          category: NotificationCategory.meeting,
          event: NotificationEvent.meetingScheduled,
          title: meeting.title,
          message: '${meeting.groupName} - $dateTime',
          targetId: meeting.id,
          createdAt: now,
        ),
      );

      final reminderAt = start.subtract(const Duration(minutes: 15));

      if (!now.isBefore(reminderAt) && now.isBefore(start)) {
        items.add(
          AppNotification(
            id: 'admin_meeting_reminder:${meeting.id}:$version',
            recipientId: store.recipientId,
            sourceId: meeting.id,
            category: NotificationCategory.meeting,
            event: NotificationEvent.meetingReminder,
            priority: NotificationPriority.important,
            title: _adminText(
              language,
              'Meeting reminder',
              'கூட்ட நினைவூட்டல்',
              'රැස්වීම් සිහිකැඳවීම',
            ),
            message: '${meeting.title} - $dateTime',
            targetId: meeting.id,
            createdAt: reminderAt,
          ),
        );
      }
    }

    store.addNotifications(items);
    _syncAdminChatNotifications();
  }

  Future<void> _openAdminNotificationPanel() async {
    final store = _adminNotifications;

    if (!mounted || store == null) return;

    final language = ref.read(languageProvider);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AppNotificationPanel(
        store: store,
        translate: (english, tamil, sinhala) =>
            _adminText(language, english, tamil, sinhala),
        onOpen: (item) async {
          if (!mounted || !dialogContext.mounted) return;

          String? route;

          switch (item.category) {
            case NotificationCategory.notice:
              route = '/app/notices';
              break;

            case NotificationCategory.meeting:
              route = '/app/meetings';
              break;

            case NotificationCategory.quiz:
              route = '/app/quiz';
              break;

            case NotificationCategory.chat:
              final contactId = item.targetId;

              if (contactId == null || contactId.isEmpty) {
                throw StateError('Chat is unavailable.');
              }

              ref.read(adminNotificationContactProvider.notifier).state =
                  contactId;

              route = '/app/chat';
              break;
          }

          if (item.category != NotificationCategory.chat) {
            store.markAsRead(item.id);
          }

          Navigator.of(dialogContext).pop();

          if (mounted) context.go(route);
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();

    if (DemoPhoneAuthService.enabled) {
      MockChatStore.instance.addListener(_syncAdminChatNotifications);

      unawaited(_initializeAdminNotifications());
    }

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;

      setState(() => _now = DateTime.now());

      if (_now.second == 0) {
        _syncAdminNotifications();
      }
    });
  }

  static const _taShortMonths = [
    'ஜன',
    'பிப்',
    'மார்',
    'ஏப்',
    'மே',
    'ஜூன்',
    'ஜூலை',
    'ஆக',
    'செப்',
    'அக்',
    'நவ',
    'டிச',
  ];
  static const _siShortMonths = [
    'ජන',
    'පෙබ',
    'මාර්',
    'අප්‍රේ',
    'මැයි',
    'ජූනි',
    'ජූලි',
    'අගෝ',
    'සැප්',
    'ඔක්',
    'නොවැ',
    'දෙසැ',
  ];

  @override
  void dispose() {
    _clockTimer?.cancel();

    MockChatStore.instance.removeListener(_syncAdminChatNotifications);

    _adminNotifications?.removeListener(_onAdminNotificationsChanged);

    _adminNotifications?.dispose();
    _adminNotifications = null;
    super.dispose();
  }

  int _calculateSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    if (location.startsWith('/app/chat')) return 1;
    if (location.startsWith('/app/meetings')) return 2;
    if (location.startsWith('/app/members')) return 3;
    if (location.startsWith('/app/groups') ||
        location.startsWith('/app/quiz') ||
        location.startsWith('/app/library') ||
        location.startsWith('/app/notices') ||
        location.startsWith('/app/payments') ||
        location.startsWith('/app/recording')) {
      return 4;
    }
    return 0; // Dashboard
  }

  void _onItemTapped(int index, BuildContext context) {
    switch (index) {
      case 0:
        context.go('/app');
        break;
      case 1:
        context.go('/app/chat');
        break;
      case 2:
        context.go('/app/meetings');
        break;
      case 3:
        context.go('/app/members');
        break;
    }
  }

  Future<void> _showMoreMenu(BuildContext context, String language) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: _adminText(language, 'More', 'மேலும்', 'තවත්'),
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (menuContext, _, _) {
        final screenSize = MediaQuery.sizeOf(menuContext);
        final menuWidth = (screenSize.width - 24)
            .clamp(200.0, 290.0)
            .toDouble();
        final maxMenuHeight = (screenSize.height - 110)
            .clamp(160.0, 400.0)
            .toDouble();

        final menu = SafeArea(
          child: Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 12, bottom: 84),
              child: Material(
                color: Theme.of(menuContext).colorScheme.surface,
                elevation: 8,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: menuWidth,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxMenuHeight),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _moreMenuItem(
                            icon: Icons.person_add_alt_1_outlined,
                            color: AppColors.brandBlue,
                            title: _adminText(
                              language,
                              'Requests',
                              '\u0B95\u0BCB\u0BB0\u0BBF\u0B95\u0BCD\u0B95\u0BC8\u0B95\u0BB3\u0BCD',
                              '\u0D89\u0DBD\u0DCA\u0DBD\u0DD3\u0DB8\u0DCA',
                            ),
                            onTap: () {
                              Navigator.pop(menuContext);
                              context.push('/app/requests');
                            },
                          ),
                          _moreMenuItem(
                            icon: AppIcons.groups,
                            color: AppColors.brandBlue,
                            title: _adminText(
                              language,
                              'Groups',
                              'குழுக்கள்',
                              'කණ්ඩායම්',
                            ),
                            onTap: () {
                              Navigator.pop(menuContext);
                              context.go('/app/groups');
                            },
                          ),
                          _moreMenuItem(
                            icon: Icons.campaign_outlined,
                            color: AppColors.warning,
                            title: _adminText(
                              language,
                              'Notices',
                              'அறிவிப்புகள்',
                              'දැනුම්දීම්',
                            ),
                            onTap: () {
                              Navigator.pop(menuContext);
                              context.go('/app/notices');
                            },
                          ),
                          _moreMenuItem(
                            icon: Icons.credit_card_outlined,
                            color: AppColors.info,
                            title: _adminText(
                              language,
                              'Payments',
                              'கட்டணங்கள்',
                              'ගෙවීම්',
                            ),
                            onTap: () {
                              Navigator.pop(menuContext);
                              context.go('/app/payments');
                            },
                          ),
                          _moreMenuItem(
                            icon: Icons.quiz_outlined,
                            color: AppColors.brandBlue,
                            title: _adminText(
                              language,
                              'Quiz',
                              'வினாடி வினா',
                              'ප්‍රශ්නාවලි',
                            ),
                            onTap: () {
                              Navigator.pop(menuContext);
                              context.go('/app/quiz');
                            },
                          ),
                          _moreMenuItem(
                            icon: Icons.radio_button_checked_outlined,
                            color: AppColors.danger,
                            title: _adminText(
                              language,
                              'Recording',
                              'பதிவுகள்',
                              'පටිගත කිරීම්',
                            ),
                            onTap: () {
                              Navigator.pop(menuContext);
                              context.go('/app/recording');
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        return Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 94 + MediaQuery.viewPaddingOf(menuContext).bottom,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final tabW = (screenSize.width - 32) / 5;
                  final i = ((d.localPosition.dx - 16) / tabW)
                      .floor()
                      .clamp(0, 4)
                      .toInt();
                  Navigator.pop(menuContext);
                  if (i != 4) _onItemTapped(i, context);
                },
              ),
            ),
            menu,
          ],
        );
      },
    );
  }

  Widget _moreMenuItem({
    required IconData icon,
    required Color color,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      dense: true,
      minTileHeight: 40,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: Icon(icon, size: 20, color: color),
      title: Text(title, style: const TextStyle(fontSize: 14)),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = _moreOpen ? 4 : _calculateSelectedIndex(context);
    final location = GoRouterState.of(context).uri.path;
    final isGroupActivitiesPage =
        RegExp(r'^/app/groups/[^/]+$').hasMatch(location) &&
        location != '/app/groups/new' &&
        location != '/app/groups/edit';
    final session = ref.watch(sessionProvider);
    final currentLang = ref.watch(languageProvider);
    final isTamil = currentLang == 'ta';
    final isSinhala = currentLang == 'si';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final notices = ref.watch(noticesProvider);

    ref.listen(adminNotificationContactProvider, (_, _) {});

    ref.listen(noticesProvider, (_, _) {
      _syncAdminNotifications();
    });

    ref.listen(meetingsProvider, (_, _) {
      _syncAdminNotifications();
    });

    ref.listen(groupsProvider, (_, _) {
      _syncAdminChatNotifications();
    });

    ref.listen(membersProvider, (_, _) {
      _syncAdminChatNotifications();
    });

    final adminUnreadCount = _adminNotifications?.unreadCount ?? 0;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final showDateTime = screenWidth >= 760;
    final showProfileName = screenWidth >= 600;
    final displayName = session?.user.displayName.trim().isNotEmpty == true
        ? session!.user.displayName.trim()
        : 'Educator';
    final initials = displayName
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();

    final adminLock = ref.watch(adminLockProvider);
    if (!adminLock.loaded) {
      return const Scaffold(body: SizedBox.shrink());
    }
    if (adminLock.locked) {
      final lockNotifier = ref.read(adminLockProvider.notifier);
      return LockUnlockScreen(
        type: adminLock.type,
        store: lockNotifier.store,
        onUnlocked: lockNotifier.unlock,
        onExit: () {
          ref.read(sessionProvider.notifier).logout();
        },
        onFingerprint: adminLock.fingerprint
            ? lockNotifier.unlockWithFingerprint
            : null,
      );
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: isGroupActivitiesPage
            ? (isDark ? AppColors.inkLight : Colors.white)
            : null,
        toolbarHeight: screenWidth >= 1000 ? 72 : null,
        centerTitle: false,
        titleSpacing: screenWidth < 380 ? 4 : 16,
        leading: isGroupActivitiesPage
            ? IconButton(
                key: const ValueKey('group-actions-back'),
                tooltip: _adminText(
                  currentLang,
                  'Back to groups',
                  'குழுக்களுக்குத் திரும்பு',
                  'කණ්ඩායම් වෙත ආපසු',
                ),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/app/groups');
                  }
                },
                icon: Icon(
                  Icons.arrow_back,
                  color: isDark ? Colors.white : AppColors.inkLight,
                ),
              )
            : null,
        title: isGroupActivitiesPage
            ? Text(
                _adminText(
                  currentLang,
                  'Daily Activities',
                  'தினசரி செயல்பாடுகள்',
                  'දෛනික ක්‍රියාකාරකම්',
                ),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: isDark ? Colors.white : AppColors.inkLight,
                ),
              )
            : Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? Colors.transparent : Colors.white,
                ),
                child: Image.asset(
                  isDark
                      ? 'assets/images/logo_dark.png'
                      : 'assets/images/logo.png',
                  height: 32,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.school_outlined,
                    color: AppColors.accent,
                    size: 28,
                  ),
                ),
              ),
        actions: isGroupActivitiesPage
            ? const []
            : [
                if (showDateTime) ...[
                  Center(
                    child: Text(
                      isTamil
                          ? '${_now.day.toString().padLeft(2, '0')} ${_taShortMonths[_now.month - 1]} ${_now.year}  |  ${DateFormat('HH:mm:ss').format(_now)}'
                          : isSinhala
                          ? '${_now.day.toString().padLeft(2, '0')} ${_siShortMonths[_now.month - 1]} ${_now.year}  |  ${DateFormat('HH:mm:ss').format(_now)}'
                          : DateFormat('dd MMM yyyy  |  HH:mm:ss').format(_now),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (_adminNotifications != null &&
                    session?.token == 'demo_phone_session')
                  IconButton(
                    constraints: BoxConstraints.tightFor(
                      width: screenWidth < 380 ? 32 : 40,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                    tooltip: _adminText(
                      currentLang,
                      'Notifications',
                      'அறிவிப்புகள்',
                      'දැනුම්දීම්',
                    ),
                    onPressed: _openAdminNotificationPanel,
                    icon: Badge(
                      backgroundColor: Colors.red,
                      textColor: Colors.white,
                      isLabelVisible: adminUnreadCount > 0,
                      label: Text(
                        adminUnreadCount > 99 ? '99+' : '$adminUnreadCount',
                      ),
                      child: const Icon(AppIcons.notification),
                    ),
                  )
                else
                  ChatUnreadBuilder(
                    teacher: true,
                    builder: (context, unread, _) => IconButton(
                      constraints: BoxConstraints.tightFor(
                        width: screenWidth < 380 ? 32 : 40,
                        height: 40,
                      ),
                      padding: EdgeInsets.zero,
                      tooltip: _adminText(
                        currentLang,
                        'Notifications',
                        'அறிவிப்புகள்',
                        'දැනුම්දීම්',
                      ),
                      icon: Badge.count(
                        count: notices.length + unread.length,
                        isLabelVisible: notices.length + unread.length > 0,
                        child: const Icon(AppIcons.notification),
                      ),
                      onPressed: () async {
                        final groupedUnread = <String, List<UnreadChat>>{};
                        for (final item in unread) {
                          groupedUnread
                              .putIfAbsent(item.email, () => [])
                              .add(item);
                        }

                        await showDialog<void>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: Text(
                              _adminText(
                                currentLang,
                                'Notifications',
                                'அறிவிப்புகள்',
                                'දැනුම්දීම්',
                              ),
                            ),
                            content: SizedBox(
                              width: 380,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 420,
                                ),
                                child: ListView(
                                  shrinkWrap: true,
                                  children: [
                                    for (final group in groupedUnread.values)
                                      ListTile(
                                        leading: const Icon(
                                          Icons.chat_bubble_outline,
                                        ),
                                        title: Text(group.first.name),
                                        subtitle: Text(
                                          group.last.text,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing: Badge.count(
                                          count: group.length,
                                        ),
                                        onTap: () {
                                          Navigator.pop(dialogContext);
                                          ChatHub.instance.requestOpen(
                                            group.first.email,
                                          );
                                          if (context.mounted) {
                                            context.go('/app/chat');
                                          }
                                        },
                                      ),
                                    for (final notice in notices)
                                      ListTile(
                                        leading: const Icon(
                                          Icons.campaign_outlined,
                                        ),
                                        title: Text(
                                          currentLang == 'ta' &&
                                                  notice.titleTa.isNotEmpty
                                              ? notice.titleTa
                                              : currentLang == 'si' &&
                                                    notice.titleSi.isNotEmpty
                                              ? notice.titleSi
                                              : notice.title,
                                        ),
                                        subtitle: Text(
                                          '${notice.publishedAt.day.toString().padLeft(2, '0')}/${notice.publishedAt.month.toString().padLeft(2, '0')}/${notice.publishedAt.year}',
                                        ),
                                      ),
                                    if (groupedUnread.isEmpty &&
                                        notices.isEmpty)
                                      Padding(
                                        padding: const EdgeInsets.all(20),
                                        child: Center(
                                          child: Text(
                                            _adminText(
                                              currentLang,
                                              'No notifications yet',
                                              'அறிவிப்புகள் எதுவும் இல்லை',
                                              'තවම දැනුම්දීම් නැත',
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialogContext),
                                child: Text(
                                  _adminText(
                                    currentLang,
                                    'Close',
                                    'மூடு',
                                    'වසන්න',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: screenWidth < 380 ? 2 : 4,
                  ),
                  child: Center(
                    child: _languageSwitch(
                      currentLanguage: currentLang,
                      onEnglish: () =>
                          ref.read(languageProvider.notifier).setLanguage('en'),
                      onTamil: () =>
                          ref.read(languageProvider.notifier).setLanguage('ta'),
                      onSinhala: () =>
                          ref.read(languageProvider.notifier).setLanguage('si'),
                      compact: screenWidth < 380,
                    ),
                  ),
                ),
                IconButton(
                  key: _themeButtonKey,
                  constraints: BoxConstraints.tightFor(
                    width: screenWidth < 380 ? 32 : 40,
                    height: 40,
                  ),
                  padding: EdgeInsets.zero,
                  tooltip: isDark
                      ? _adminText(
                          currentLang,
                          'Light theme',
                          'ஒளி பயன்முறை',
                          'ආලෝක මාදිලිය',
                        )
                      : _adminText(
                          currentLang,
                          'Dark theme',
                          'இருள் பயன்முறை',
                          'අඳුරු මාදිලිය',
                        ),
                  icon: Icon(
                    isDark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    size: 20,
                  ),
                  onPressed: () => themeWipe(
                    context,
                    from: _themeButtonKey,
                    () => ref.read(themeModeProvider.notifier).toggleTheme(),
                  ),
                ),
                if (screenWidth >= 380)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12, horizontal: 2),
                    child: VerticalDivider(width: 1),
                  ),
                Padding(
                  padding: EdgeInsets.only(
                    left: 4,
                    right: screenWidth < 600 ? 4 : 12,
                  ),
                  child: PopupMenuButton<String>(
                    tooltip: _adminText(
                      currentLang,
                      'Profile menu',
                      'சுயவிவர மெனு',
                      'පැතිකඩ මෙනුව',
                    ),
                    onSelected: (value) async {
                      if (value == 'profile') {
                        context.go('/app/profile');
                      } else if (value == 'logout') {
                        await ref.read(sessionProvider.notifier).logout();
                        if (context.mounted) context.go('/');
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem<String>(
                        value: 'profile',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.person_outline,
                              size: 18,
                              color: AppColors.profileGreen,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _adminText(
                                  currentLang,
                                  'Profile',
                                  'சுயவிவரம்',
                                  'පැතිකඩ',
                                ),
                              ),
                            ),
                            const Icon(Icons.chevron_right, size: 16),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(height: 1),
                      PopupMenuItem<String>(
                        value: 'logout',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.logout_rounded,
                              size: 18,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _adminText(
                                  currentLang,
                                  'Log Out',
                                  'வெளியேறு',
                                  'ඉවත් වන්න',
                                ),
                                style: const TextStyle(color: Colors.redAccent),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showProfileName) ...[
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: isDark
                                      ? AppColors.headingDark
                                      : AppColors.headingLight,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: AppColors.profileGreen,
                          child: Text(
                            initials.isEmpty ? 'A' : initials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
      ),
      body: screenWidth >= 1000
          ? Row(
              children: [
                _buildDesktopSidebar(
                  context,
                  isTamil: isTamil,
                  isSinhala: isSinhala,
                  selectedIndex: selectedIndex,
                ),
                Expanded(child: widget.child),
              ],
            )
          : widget.child,
      bottomNavigationBar: screenWidth < 1000
          ? (!ref.watch(adminGlassProvider)
                ? NavigationBar(
                    selectedIndex: selectedIndex,
                    labelBehavior:
                        NavigationDestinationLabelBehavior.alwaysShow,
                    onDestinationSelected: (index) async {
                      if (index == 4) {
                        setState(() => _moreOpen = true);
                        await Future<void>.delayed(
                          const Duration(milliseconds: 380),
                        );
                        if (!mounted) return;
                        await _showMoreMenu(this.context, currentLang);
                        if (mounted) setState(() => _moreOpen = false);
                      } else {
                        _onItemTapped(index, context);
                      }
                    },
                    destinations: [
                      NavigationDestination(
                        icon: Icon(AppIcons.home),
                        selectedIcon: Icon(AppIcons.homeActive),
                        label: _adminText(
                          currentLang,
                          'Home',
                          'முகப்பு',
                          'මුල් පිටුව',
                        ),
                      ),
                      NavigationDestination(
                        icon: Icon(AppIcons.chat),
                        selectedIcon: Icon(AppIcons.chatActive),
                        label: _adminText(
                          currentLang,
                          'Chat',
                          'அரட்டை',
                          'කතාබස්',
                        ),
                      ),
                      NavigationDestination(
                        icon: Icon(AppIcons.meetings),
                        selectedIcon: Icon(AppIcons.meetingsActive),
                        label: _adminText(
                          currentLang,
                          'Meetings',
                          'கூட்டம்',
                          'රැස්වීම්',
                        ),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.people_outline),
                        selectedIcon: const Icon(Icons.people),
                        label: _adminText(
                          currentLang,
                          'Members',
                          'உறுப்பினர்கள்',
                          'සාමාජිකයින්',
                        ),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.more_vert),
                        selectedIcon: const Icon(Icons.more_vert),
                        label: _adminText(
                          currentLang,
                          'More',
                          'மேலும்',
                          'තවත්',
                        ),
                      ),
                    ],
                  )
                : GlassNavBar(
                    selectedIndex: selectedIndex,
                    onTap: (index) async {
                      if (index == 4) {
                        setState(() => _moreOpen = true);
                        await Future<void>.delayed(
                          const Duration(milliseconds: 380),
                        );
                        if (!mounted) return;
                        await _showMoreMenu(this.context, currentLang);
                        if (mounted) setState(() => _moreOpen = false);
                      } else {
                        _onItemTapped(index, context);
                      }
                    },
                    items: [
                      GlassNavItem(
                        icon: AppIcons.home,
                        activeIcon: AppIcons.homeActive,
                        label: _adminText(
                          currentLang,
                          'Home',
                          'முகப்பு',
                          'මුල් පිටුව',
                        ),
                      ),
                      GlassNavItem(
                        icon: AppIcons.chat,
                        activeIcon: AppIcons.chatActive,
                        label: _adminText(
                          currentLang,
                          'Chat',
                          'அரட்டை',
                          'කතාබස්',
                        ),
                      ),
                      GlassNavItem(
                        icon: AppIcons.meetings,
                        activeIcon: AppIcons.meetingsActive,
                        label: _adminText(
                          currentLang,
                          'Meetings',
                          'கூட்டம்',
                          'රැස්වීම්',
                        ),
                      ),
                      GlassNavItem(
                        icon: Icons.people_outline,
                        activeIcon: Icons.people,
                        label: _adminText(
                          currentLang,
                          'Members',
                          'உறுப்பினர்கள்',
                          'සාමාජිකයින්',
                        ),
                      ),
                      GlassNavItem(
                        icon: Icons.more_vert,
                        activeIcon: Icons.more_vert,
                        label: _adminText(
                          currentLang,
                          'More',
                          'மேலும்',
                          'තවත්',
                        ),
                      ),
                    ],
                  ))
          : null,
    );
  }

  Widget _buildDesktopSidebar(
    BuildContext context, {
    required bool isTamil,
    required bool isSinhala,
    required int selectedIndex,
  }) {
    final location = GoRouterState.of(context).uri.toString();
    final language = isSinhala
        ? 'si'
        : isTamil
        ? 'ta'
        : 'en';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = isDark ? AppColors.lineDark : AppColors.lineLight;
    return Container(
      width: 343,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: dividerColor)),
      ),
      child: Material(
        color: isDark ? AppColors.cardDark : const Color(0xFFF8F9FB),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            _desktopSectionLabel(
              _adminText(language, 'PEOPLE', 'மக்கள்', 'පුද්ගලයින්'),
            ),
            _desktopNavItem(
              context,
              Icons.person_add_alt_1_outlined,
              _adminText(
                language,
                'Requests',
                '\u0B95\u0BCB\u0BB0\u0BBF\u0B95\u0BCD\u0B95\u0BC8\u0B95\u0BB3\u0BCD',
                '\u0D89\u0DBD\u0DCA\u0DBD\u0DD3\u0DB8\u0DCA',
              ),
              location.startsWith('/app/requests'),
              () => context.push('/app/requests'),
            ),
            _desktopNavItem(
              context,
              AppIcons.groups,
              _adminText(language, 'Groups', 'குழுக்கள்', 'කණ්ඩායම්'),
              location.startsWith('/app/groups'),
              () => context.go('/app/groups'),
            ),
            _desktopNavItem(
              context,
              Icons.person_outline_rounded,
              _adminText(language, 'Members', 'உறுப்பினர்கள்', 'සාමාජිකයින්'),
              location.startsWith('/app/members'),
              () => context.go('/app/members'),
            ),
            _desktopSectionLabel(
              _adminText(language, 'MESSAGES', 'செய்திகள்', 'පණිවිඩ'),
            ),
            _desktopNavItem(
              context,
              AppIcons.chat,
              _adminText(language, 'Chat', 'அரட்டை', 'කතාබස්'),
              selectedIndex == 1,
              () => context.go('/app/chat'),
            ),
            _desktopNavItem(
              context,
              Icons.article_outlined,
              _adminText(language, 'Notices', 'அறிவிப்புகள்', 'දැනුම්දීම්'),
              location.startsWith('/app/notices'),
              () => context.go('/app/notices'),
            ),
            _desktopNavItem(
              context,
              Icons.credit_card_outlined,
              _adminText(language, 'Payments', 'கட்டணங்கள்', 'ගෙවීම්'),
              location.startsWith('/app/payments'),
              () => context.go('/app/payments'),
            ),
            _desktopSectionLabel(
              _adminText(language, 'LEARN', 'கற்றல்', 'ඉගෙනීම'),
            ),
            _desktopNavItem(
              context,
              AppIcons.meetings,
              _adminText(language, 'Meetings', 'கூட்டங்கள்', 'රැස්වීම්'),
              selectedIndex == 2,
              () => context.go('/app/meetings'),
            ),
            _desktopNavItem(
              context,
              Icons.quiz_outlined,
              _adminText(language, 'Quiz', 'வினாடி வினா', 'ප්‍රශ්නාවලි'),
              location.startsWith('/app/quiz'),
              () => context.go('/app/quiz'),
            ),
            _desktopNavItem(
              context,
              Icons.radio_button_checked_outlined,
              _adminText(language, 'Recording', 'பதிவுகள்', 'පටිගත කිරීම්'),
              location.startsWith('/app/recording'),
              () => context.go('/app/recording'),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: dividerColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
              child: Text(
                '© 2026 Airo Techhub',
                style: TextStyle(
                  color: isDark ? AppColors.mutedDark : AppColors.mutedLight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _languageSwitch({
    required String currentLanguage,
    required VoidCallback onEnglish,
    required VoidCallback onTamil,
    required VoidCallback onSinhala,
    bool compact = false,
  }) {
    return Container(
      height: compact ? 26 : 32,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _languageSegment(
            label: 'EN',
            selected: currentLanguage == 'en',
            onTap: onEnglish,
            compact: compact,
          ),
          const SizedBox(width: 2),
          _languageSegment(
            label: 'த',
            selected: currentLanguage == 'ta',
            onTap: onTamil,
            compact: compact,
          ),
          const SizedBox(width: 2),
          _languageSegment(
            label: 'සි',
            selected: currentLanguage == 'si',
            onTap: onSinhala,
            compact: compact,
          ),
        ],
      ),
    );
  }

  Widget _languageSegment({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: compact ? 20 : 28,
        height: compact ? 18 : 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.accent,
            fontSize: compact ? 9 : 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _desktopSectionLabel(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 16, 10, 7),
    child: Text(
      label,
      style: const TextStyle(
        color: AppColors.mutedLight,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
      ),
    ),
  );

  Widget _desktopNavItem(
    BuildContext context,
    IconData icon,
    String label,
    bool selected,
    VoidCallback onTap,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: ListTile(
        dense: true,
        minTileHeight: 50,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        tileColor: selected ? AppColors.accent : null,
        leading: Icon(
          icon,
          size: 24,
          color: selected
              ? Colors.white
              : (isDark ? AppColors.mutedDark : AppColors.mutedLight),
        ),
        title: Text(
          label,
          style: TextStyle(
            color: selected
                ? Colors.white
                : (isDark ? AppColors.inkDark : AppColors.mutedLight),
            fontSize: 16,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}
