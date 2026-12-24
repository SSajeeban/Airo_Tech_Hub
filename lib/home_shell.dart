import 'widgets/member_reminder_board.dart';
import 'member_payments_screen.dart';
import 'services/demo_phone_auth_service.dart';
import 'chat_group_store.dart';
import 'chat_contact_store.dart';
import 'chat_settings_store.dart';
import 'services/local_chat_notification_adapter.dart';
import 'mock_chat_store.dart';
import 'member_chat_contact.dart';
import 'chat_bell.dart';
import 'glass_nav_bar.dart';

import 'dart:async';
import 'dart:convert';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin/features/ai_teacher/screens/airo_ai_screen.dart';
import 'app_lock.dart';
import 'haptics.dart';

import 'admin/core/constants/app_icons.dart';
import 'admin/core/constants/app_colors.dart';
import 'admin/core/providers/app_providers.dart';
import 'admin/core/services/storage_service.dart';
import 'admin/features/ai_teacher/screens/ai_teacher_screen.dart';
import 'admin/features/chat/screens/meta_ai_chat_screen.dart';
import 'chat_tab.dart';
import 'meetings_tab.dart';
import 'notices_tab.dart';
import 'services/notice_service.dart';
import 'mock_data.dart';
import 'library_tab.dart';
import 'mock_meeting_store.dart';
import 'app_settings.dart';
import 'theme_wipe.dart';
import 'teacher_squares.dart';
import 'services/quiz_notification_service.dart';
import 'models/app_notification.dart';
import 'services/app_notification_store.dart';
import 'widgets/app_notification_panel.dart';
import 'timetable_board.dart' show AppDateHelper, TimetableBoard;
import 'attendance_screen.dart';

class HomeShell extends StatefulWidget {
  final Member member;
  final Group group;

  const HomeShell({super.key, required this.member, required this.group});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  bool _moreOpen = false;
  final _themeButtonKey = GlobalKey();
  String _tr(String value) => AppSettings.instance.tr(value);
  int _index = 0;
  int _previousMoreIndex = 0;
  String get _language => AppSettings.instance.language;
  bool get _isTamil => AppSettings.instance.isTamil;

  bool get _isDarkMode => AppSettings.instance.themeMode == ThemeMode.dark;
  late String _memberName;
  late String _memberPhone;
  String? _memberImage;
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  static const List<String> _extraFields = [
    'email',
    'dob',
    'gender',
    'address',
    'bio',
    'parentName',
    'parentPhone',
    'school',
  ];
  final Map<String, String> _extra = {};
  Timer? _timer;

  final _quizNotifications = QuizNotificationService();
  final _noticeStore = MemberNoticeStore();

  late final AppNotificationStore _notificationStore;

  String _notificationText(String en, String ta, String si) {
    if (AppSettings.instance.isTamil) return ta;
    if (AppSettings.instance.isSinhala) return si;
    return en;
  }

  void _onLocalNotificationsChanged() {
    if (mounted) setState(() {});
  }

  int _chatNotificationGeneration = 0;

  String? _pendingNotificationContactId;

  Future<List<MemberChatContact>> _loadNotificationContacts({
    required int memberId,
    required Group group,
  }) async {
    final contacts = <MemberChatContact>[
      ...MemberChatContact.forGroup(memberId: memberId, group: group),
    ];

    try {
      final savedContacts = await ChatContactStore.load(memberId);

      contacts.addAll(
        savedContacts.map(
          (contact) => MemberChatContact(
            id: 'saved:${contact.phone}',
            name: contact.name,
            photoBase64: contact.photoBase64,
            type: ChatContactType.student,
          ),
        ),
      );
    } catch (error) {
      debugPrint('Notification saved contacts: $error');
    }

    try {
      final savedGroups = await ChatGroupStore.load(
        memberId: memberId,
        classGroupId: group.id,
      );

      contacts.addAll(
        savedGroups.map(
          (savedGroup) => MemberChatContact(
            id: savedGroup.id,
            name: savedGroup.name,
            photoBase64: savedGroup.photoBase64,
            type: ChatContactType.group,
          ),
        ),
      );
    } catch (error) {
      debugPrint('Notification saved groups: $error');
    }

    final uniqueContacts = <String, MemberChatContact>{
      for (final contact in contacts) contact.id: contact,
    };

    return uniqueContacts.values.toList();
  }

  Future<void> _syncLocalChatNotifications() async {
    if (!mounted || !_notificationStore.isInitialized) return;

    final memberId = widget.member.id;
    final group = widget.group;

    final generation = ++_chatNotificationGeneration;

    final contacts = await _loadNotificationContacts(
      memberId: memberId,
      group: group,
    );

    if (!mounted ||
        generation != _chatNotificationGeneration ||
        widget.member.id != memberId ||
        widget.group.id != group.id) {
      return;
    }
    final items = <AppNotification>[];

    for (final contact in contacts) {
      var isLocked = true;

      try {
        isLocked = await ChatSettingsStore.getFlag(
          memberId: memberId,
          groupId: group.id,
          contactId: contact.id,
          setting: 'locked',
        );
      } catch (error) {
        debugPrint('Chat notification lock status: $error');
      }

      if (!mounted ||
          generation != _chatNotificationGeneration ||
          widget.member.id != memberId ||
          widget.group.id != group.id) {
        return;
      }

      final conversationId = MockChatStore.instance.conversationKey(
        memberId: memberId,
        contactId: contact.id,
      );

      items.addAll(
        LocalChatNotificationAdapter.collect(
          recipientId: _notificationStore.recipientId,
          memberId: memberId,
          groupId: group.id,
          contactId: contact.id,
          conversationId: conversationId,
          contactName: contact.name,
          isLocked: isLocked,
          translate: _tr,
        ),
      );
    }

    _notificationStore.addNotifications(items);
  }

  void _onChatSettingsChanged() {
    if (!mounted) return;

    _chatNotificationGeneration++;
    _notificationStore.maskChatPreviews();

    unawaited(_syncLocalChatNotifications());
  }

  void _onLocalChatChanged() {
    if (!mounted) return;
    unawaited(_syncLocalChatNotifications());
  }

  Future<void> _initializeLocalNotifications() async {
    await _notificationStore.initialize();
    if (!mounted) return;

    unawaited(_syncLocalChatNotifications());

    _syncLocalMeetingNotifications();
    _syncLocalQuizNotifications();

    final notices = MockDb.notices.where(
      (notice) => notice.groupId == widget.group.id,
    );

    _notificationStore.addNotifications(
      notices.map(
        (notice) => AppNotification(
          id: 'local_notice:${notice.id}',
          recipientId: _notificationStore.recipientId,
          sourceId: '${notice.id}',
          category: NotificationCategory.notice,
          event: NotificationEvent.noticePublished,
          title: notice.title,
          message: notice.body,
          targetId: '${notice.id}',
          createdAt: DateTime.now(),
        ),
      ),
    );
  }

  void _syncLocalMeetingNotifications() {
    if (!mounted || !_notificationStore.isInitialized) return;

    final now = DateTime.now();

    final meetings = MockMeetingStore.instance.notificationsForMemberGroup(
      widget.group.id,
    );

    final items = <AppNotification>[];

    for (final notification in meetings) {
      final meeting = notification.meeting;
      final start = meeting.scheduledTime.toLocal();

      final dateTime = DateFormat('dd MMM yyyy, hh:mm a').format(start);

      final version = notification.deliveredAt.toUtc().millisecondsSinceEpoch;

      items.add(
        AppNotification(
          id: 'local_meeting:${meeting.id}:$version',
          recipientId: _notificationStore.recipientId,
          sourceId: meeting.id,
          category: NotificationCategory.meeting,
          event: NotificationEvent.meetingScheduled,
          title: meeting.title,
          message: '${meeting.groupName} - $dateTime',
          targetId: meeting.id,
          createdAt: notification.deliveredAt,
        ),
      );

      final reminderAt = start.subtract(const Duration(minutes: 15));

      if (!now.isBefore(reminderAt) && now.isBefore(start)) {
        items.add(
          AppNotification(
            id: 'local_meeting_reminder:${meeting.id}:${start.millisecondsSinceEpoch}',
            recipientId: _notificationStore.recipientId,
            sourceId: meeting.id,
            category: NotificationCategory.meeting,
            event: NotificationEvent.meetingReminder,
            title: _notificationText(
              'Meeting reminder',
              'கூட்ட நினைவூட்டல்',
              'රැස්වීම් සිහිකැඳවීම',
            ),
            message: '${meeting.title} - $dateTime',
            targetId: meeting.id,
            createdAt: now,
            priority: NotificationPriority.important,
          ),
        );
      }
    }

    _notificationStore.addNotifications(items);
  }

  Future<void> _openLocalNotificationPanel() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AppNotificationPanel(
        store: _notificationStore,
        translate: _notificationText,
        onOpen: (item) async {
          if (!mounted) return;

          if (item.category == NotificationCategory.chat) {
            final contactId = item.targetId;

            final contacts = await _loadNotificationContacts(
              memberId: widget.member.id,
              group: widget.group,
            );

            if (!mounted || !dialogContext.mounted) return;

            if (contactId == null ||
                !contacts.any((contact) => contact.id == contactId)) {
              throw StateError('Chat is not available.');
            }

            Navigator.of(dialogContext).pop();

            setState(() {
              _pendingNotificationContactId = contactId;
              _index = 1;
            });
          } else if (item.category == NotificationCategory.notice) {
            _notificationStore.markAsRead(item.id);
            Navigator.of(dialogContext).pop();
            setState(() => _index = 2);
          } else if (item.category == NotificationCategory.meeting) {
            _notificationStore.markAsRead(item.id);
            Navigator.of(dialogContext).pop();
            setState(() => _index = 3);
          } else if (item.category == NotificationCategory.quiz) {
            _notificationStore.markAsRead(item.id);
            Navigator.of(dialogContext).pop();
            setState(() => _index = 0);
          }
        },
      ),
    );
  }

  void _syncLocalQuizNotifications() {
    if (!mounted || !_notificationStore.isInitialized) return;

    final items = <AppNotification>[];

    for (final notification in _quizNotifications.notifications) {
      final quiz = notification.quiz;

      final start = quiz.startTime.toLocal();

      final dateTime = DateFormat('dd MMM yyyy, hh:mm a').format(start);

      final reminderAt = DateTime(start.year, start.month, start.day - 1);

      final title = notification.reminder
          ? _notificationText(
              'Quiz reminder',
              'வினாடி வினா நினைவூட்டல்',
              'ප්‍රශ්නාවලි සිහිකැඳවීම',
            )
          : quiz.isSudden
          ? _notificationText(
              'Sudden quiz',
              'திடீர் வினாடி வினா',
              'හදිසි ප්‍රශ්නාවලිය',
            )
          : _notificationText(
              'New scheduled quiz',
              'புதிய திட்டமிடப்பட்ட வினாடி வினா',
              'නව නියමිත ප්‍රශ්නාවලිය',
            );

      items.add(
        AppNotification(
          id: 'quiz:${notification.id}',
          recipientId: _notificationStore.recipientId,
          sourceId: quiz.id,
          category: NotificationCategory.quiz,
          event: notification.reminder
              ? NotificationEvent.quizReminder
              : NotificationEvent.quizPublished,
          title: title,
          message:
              '${quiz.title}\n${quiz.teacherName} - ${quiz.subject}\n$dateTime',
          senderName: quiz.teacherName,
          targetId: quiz.id,
          createdAt: notification.reminder ? reminderAt : quiz.publishedAt,
          priority: quiz.isSudden || notification.reminder
              ? NotificationPriority.important
              : NotificationPriority.normal,
        ),
      );
    }

    _notificationStore.addNotifications(items);
  }

  void _onQuizNotificationsChanged() {
    if (!mounted) return;
    _syncLocalQuizNotifications();
    setState(() {});
  }

  final LocalAuthentication _auth = LocalAuthentication();
  bool _fingerprintEnabled = false;
  bool _securityEnabled = false;
  bool _locked = false;
  LockType _lockType = LockType.none;
  AppLockStore get _lockStore => AppLockStore('${widget.member.id}');

  @override
  void initState() {
    super.initState();
    _notificationStore = AppNotificationStore(
      recipientId: 'local_member_${widget.member.id}',
    );
    _notificationStore.addListener(_onLocalNotificationsChanged);
    MockChatStore.instance.addListener(_onLocalChatChanged);
    ChatSettingsStore.changes.addListener(_onChatSettingsChanged);
    unawaited(_initializeLocalNotifications());

    _memberName = widget.member.name;
    _memberPhone = widget.member.phone;
    _nameController = TextEditingController(text: _memberName);
    _phoneController = TextEditingController(text: _memberPhone);
    MockMeetingStore.instance.addListener(_onMeetingsChanged);

    _quizNotifications.addListener(_onQuizNotificationsChanged);
    unawaited(_quizNotifications.start());
    _noticeStore.addListener(_onMeetingsChanged);
    unawaited(_noticeStore.start());
    unawaited(_loadSavedProfile());
    unawaited(_startLockCheck());
    _updateClock();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateClock());
  }

  void _updateClock() {
    if (mounted) {
      _syncLocalMeetingNotifications();
      _syncLocalQuizNotifications();
      setState(() {});
    }
  }

  String get _profileNameKey => 'member_${widget.member.id}_name';
  String get _profilePhoneKey => 'member_${widget.member.id}_phone';
  String get _profileImageKey => 'member_${widget.member.id}_image';
  String _extraKey(String field) => 'member_${widget.member.id}_extra_$field';

  Future<void> _loadSavedProfile() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final name = preferences.getString(_profileNameKey);
      final phone = preferences.getString(_profilePhoneKey);
      final image = preferences.getString(_profileImageKey);
      final loaded = <String, String>{};
      for (final field in _extraFields) {
        final v = preferences.getString(_extraKey(field));
        if (v != null) loaded[field] = v;
      }
      if (!mounted) return;

      setState(() {
        _memberName = name ?? _memberName;
        _memberPhone = phone ?? _memberPhone;
        _memberImage = image ?? _memberImage;
        _extra.addAll(loaded);
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load saved profile: $error')),
        );
      }
    }
  }

  String get _fingerprintKey => 'member_${widget.member.id}_fingerprint';
  Future<void> _loadFingerprintSetting() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final enabled = preferences.getBool(_fingerprintKey) ?? false;
      if (!mounted) return;
      final type = await _lockStore.loadType();
      if (!mounted) return;
      setState(() {
        _fingerprintEnabled = enabled;
        _lockType = type;
        _securityEnabled = type != LockType.none;
      });
    } catch (_) {}
  }

  Future<bool> _authenticate(
    String reason, {
    bool biometricOnly = false,
  }) async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return false;
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: biometricOnly,
      );
      AppHaptics.tap();
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _toggleFingerprint(bool value) async {
    final ok = await _authenticate(
      value ? 'Turn on fingerprint lock' : 'Turn off fingerprint lock',
      biometricOnly: true,
    );
    if (!ok) return false;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_fingerprintKey, value);
    } catch (_) {
      return false;
    }
    if (mounted) setState(() => _fingerprintEnabled = value);
    return true;
  }

  Future<void> _startLockCheck() async {
    await _loadFingerprintSetting();
    if (!mounted) return;
    if (_lockType == LockType.none) return;
    setState(() => _locked = true);
    if (_fingerprintEnabled) await _unlockWithFingerprint();
  }

  Future<void> _unlockWithFingerprint() async {
    final ok = await _authenticate('Unlock Airo Tech Hub', biometricOnly: true);
    if (!mounted) return;
    if (ok) setState(() => _locked = false);
  }

  Future<void> _changeScreenLock() async {
    final changed = await configureScreenLock(context, _lockStore);
    if (!changed || !mounted) return;
    final type = await _lockStore.loadType();
    if (!mounted) return;
    if (type == LockType.none && _fingerprintEnabled) {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_fingerprintKey, false);
    }
    setState(() {
      _lockType = type;
      _securityEnabled = type != LockType.none;
      if (type == LockType.none) _fingerprintEnabled = false;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    MockMeetingStore.instance.removeListener(_onMeetingsChanged);

    _quizNotifications.removeListener(_onQuizNotificationsChanged);
    _quizNotifications.dispose();
    _noticeStore.dispose();
    _chatNotificationGeneration++;
    ChatSettingsStore.changes.removeListener(_onChatSettingsChanged);
    MockChatStore.instance.removeListener(_onLocalChatChanged);
    _notificationStore.removeListener(_onLocalNotificationsChanged);
    _notificationStore.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _onMeetingsChanged() {
    if (!mounted) return;
    _syncLocalMeetingNotifications();
    _syncLocalQuizNotifications();
    setState(() {});
  }

  ThemeData _buildMemberTheme() {
    const teal = Color(0xFF1B9A85);
    final isDark = _isDarkMode;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: teal,
          brightness: isDark ? Brightness.dark : Brightness.light,
        ).copyWith(
          surface: isDark ? const Color(0xFF1F2937) : const Color(0xFFFFFFFF),
          surfaceContainerHighest: isDark
              ? const Color(0xFF374151)
              : const Color(0xFFF1F5F9),
          outline: isDark ? const Color(0xFF4B5563) : const Color(0xFFE2E8F0),
        );

    return ThemeData(
      colorScheme: colorScheme,
      scaffoldBackgroundColor: isDark
          ? const Color(0xFF111827)
          : const Color(0xFFF8FAFB),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        indicatorColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            color: isSelected
                ? teal
                : (isDark ? const Color(0xFF9CA3AF) : const Color(0xFF64748B)),
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: isDark ? const Color(0xFF1F2937) : Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? colorScheme.surface : Colors.white,
        contentTextStyle: TextStyle(color: colorScheme.onSurface),
        actionTextColor: const Color(0xFF1A9688),
      ),
      useMaterial3: true,
    );
  }

  Widget _memberThemedDialog(Widget dialog) {
    return Theme(data: _buildMemberTheme(), child: dialog);
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final notices = _noticeStore.forGroup(widget.group.id);

    final isDark = _isDarkMode;
    final theme = ThemeData(
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: teal,
            brightness: isDark ? Brightness.dark : Brightness.light,
          ).copyWith(
            surface: isDark ? const Color(0xFF1F2937) : const Color(0xFFFFFFFF),
            surfaceContainerHighest: isDark
                ? const Color(0xFF374151)
                : const Color(0xFFF1F5F9),
            outline: isDark ? const Color(0xFF4B5563) : const Color(0xFFE2E8F0),
            outlineVariant: isDark
                ? const Color(0xFF374151)
                : const Color(0xFFE2E8F0),
            onSurface: isDark ? Colors.white : const Color(0xFF1F2937),
            onSurfaceVariant: isDark
                ? const Color(0xFF9CA3AF)
                : const Color(0xFF6B7280),
          ),
      scaffoldBackgroundColor: isDark
          ? const Color(0xFF111827)
          : const Color(0xFFF8FAFB),
      cardTheme: CardThemeData(
        color: isDark ? const Color(0xFF1F2937) : Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      useMaterial3: true,
    );

    if (_locked) {
      return LockUnlockScreen(
        type: _lockType,
        store: _lockStore,
        onUnlocked: () => setState(() => _locked = false),
        onExit: () => memberSignOut(context),
        onFingerprint: _fingerprintEnabled ? _unlockWithFingerprint : null,
      );
    }

    final pages = <Widget>[
      _HomeTab(
        member: _currentMember,
        group: widget.group,
        notices: notices,
        isTamil: _isTamil,
        isDark: isDark,
      ),
      ChatTab(
        memberName: _memberName,
        memberId: widget.member.id,
        group: widget.group,
        onOpenAiTeacher: _openAiTeacher,
        onOpenAiTeacherWithContacts: (provider) =>
            _openAiTeacher(forwardContactsProvider: provider),
        notificationContactId: _pendingNotificationContactId,
        onNotificationConsumed: () {
          if (!mounted) return;

          setState(() {
            _pendingNotificationContactId = null;
          });
        },
        onOpenMetaAiChat: _openMetaAiChat,
      ),
      NoticesTab(notices: notices),
      MeetingsTab(
        memberName: _memberName,
        groupId: widget.group.id,
        isTamil: _isTamil,
      ),
      const LibraryTab(),
    ];

    // Mobile / Narrow screen layout
    return Theme(
      data: theme,
      child: Scaffold(
        drawer: _buildMemberDrawer(),
        backgroundColor: _isDarkMode
            ? const Color(0xFF111827)
            : const Color(0xFFF8FAFB),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: _index == 4
              ? BackButton(
                  onPressed: () {
                    setState(() => _index = _previousMoreIndex);
                  },
                )
              : null,
          centerTitle: false,
          titleSpacing: 8,
          title: Align(
            alignment: Alignment.centerLeft,
            child: Image.asset(
              _isDarkMode
                  ? 'assets/images/logo_dark.png'
                  : 'assets/images/logo.png',
              height: 28,
              width: screenWidth < 360 ? 58 : 76,
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
              errorBuilder: (_, _, _) => Text(
                widget.group.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          actions: [
            if (screenWidth >= 600) _buildCompactClock(),
            _buildNotificationButton(notices),
            const SizedBox(width: 4),
            Center(child: _buildLanguageToggle(teal)),
            _buildThemeButton(),
            const SizedBox(width: 8),
            _buildProfileAvatar(teal),
            const SizedBox(width: 8),
          ],
        ),
        body: pages[_index],
        bottomNavigationBar: !AppSettings.instance.glassTheme
            ? _buildPlainNav()
            : GlassNavBar(
                selectedIndex: _moreOpen ? 4 : _index,
                onTap: (i) async {
                  if (i == 4) {
                    setState(() => _moreOpen = true);
                    await Future<void>.delayed(
                      const Duration(milliseconds: 380),
                    );
                    if (!mounted) return;
                    await _showMoreOptions();
                    if (mounted) setState(() => _moreOpen = false);
                  } else {
                    setState(() => _index = i);
                  }
                },
                items: [
                  GlassNavItem(
                    icon: AppIcons.home,
                    activeIcon: AppIcons.homeActive,
                    label: _tr('Home'),
                  ),
                  GlassNavItem(
                    icon: AppIcons.chat,
                    activeIcon: AppIcons.chatActive,
                    label: _tr('Chat'),
                  ),
                  GlassNavItem(
                    icon: Icons.campaign_outlined,
                    activeIcon: Icons.campaign,
                    label:
                        MediaQuery.sizeOf(context).width < 600 &&
                            AppSettings.instance.isTamil
                        ? 'அறிவிப்பு'
                        : _tr('Notices'),
                  ),
                  GlassNavItem(
                    icon: AppIcons.meetings,
                    activeIcon: AppIcons.meetingsActive,
                    label:
                        MediaQuery.sizeOf(context).width < 600 &&
                            AppSettings.instance.isTamil
                        ? 'கூட்டம்'
                        : _tr('Meetings'),
                  ),
                  GlassNavItem(
                    icon: Icons.more_horiz,
                    activeIcon: Icons.more_horiz,
                    label: _tr('More'),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildPlainNav() {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final tamil = AppSettings.instance.isTamil;
    return NavigationBar(
      selectedIndex: _moreOpen ? 4 : _index,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      onDestinationSelected: (i) async {
        if (i == 4) {
          setState(() => _moreOpen = true);
          await _showMoreOptions();
          if (mounted) setState(() => _moreOpen = false);
        } else {
          setState(() => _index = i);
        }
      },
      destinations: [
        NavigationDestination(
          icon: Icon(AppIcons.home),
          selectedIcon: Icon(AppIcons.homeActive),
          label: _tr('Home'),
        ),
        NavigationDestination(
          icon: Icon(AppIcons.chat),
          selectedIcon: Icon(AppIcons.chatActive),
          label: _tr('Chat'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.campaign_outlined),
          selectedIcon: const Icon(Icons.campaign),
          label: narrow && tamil ? 'அறிவிப்பு' : _tr('Notices'),
        ),
        NavigationDestination(
          icon: Icon(AppIcons.meetings),
          selectedIcon: Icon(AppIcons.meetingsActive),
          label: narrow && tamil ? 'கூட்டம்' : _tr('Meetings'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.more_horiz),
          selectedIcon: const Icon(Icons.more_horiz),
          label: _tr('More'),
        ),
      ],
    );
  }

  Future<void> _showMoreOptions() async {
    final theme = _buildMemberTheme();

    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: _tr('More'),
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (menuContext, _, _) {
        final screenWidth = MediaQuery.sizeOf(menuContext).width;
        final menuWidth = (screenWidth * 0.60).clamp(190.0, 260.0).toDouble();

        final menu = Theme(
          data: theme,
          child: SafeArea(
            child: Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 12, bottom: 88),
                child: Material(
                  color: theme.colorScheme.surface,
                  elevation: 8,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    width: menuWidth,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            dense: true,
                            leading: const Icon(AppIcons.library, size: 20),
                            title: Text(_tr('Library')),
                            onTap: () => Navigator.pop(menuContext, 'library'),
                          ),
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.calendar_today_outlined,
                              size: 20,
                            ),
                            title: Text(_tr('My Attendance')),
                            onTap: () =>
                                Navigator.pop(menuContext, 'attendance'),
                          ),
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.payments_outlined,
                              size: 20,
                            ),
                            title: Text(_tr('Payments')),
                            onTap: () => Navigator.pop(menuContext, 'payments'),
                          ),
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.settings_outlined,
                              size: 20,
                            ),
                            title: Text(_tr('Settings')),
                            onTap: () => Navigator.pop(menuContext, 'settings'),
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
                  final tabW = (screenWidth - 32) / 5;
                  final i = ((d.localPosition.dx - 16) / tabW)
                      .floor()
                      .clamp(0, 4)
                      .toInt();
                  Navigator.pop(menuContext);
                  if (i != 4) setState(() => _index = i);
                },
              ),
            ),
            menu,
          ],
        );
      },
    );

    if (!mounted) return;

    switch (action) {
      case 'library':
        setState(() {
          if (_index != 4) {
            _previousMoreIndex = _index;
          }
          _index = 4;
        });
        break;
      case 'attendance':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AttendanceScreen(groupName: widget.group.name),
          ),
        );
        break;
      case 'payments':
        _showPaymentReminder();
        break;
      case 'settings':
        _showSettings();
        break;
    }
  }

  Widget _buildCompactClock() {
    final now = DateTime.now();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    final date = '${now.day} ${AppDateHelper.months[now.month - 1]}';
    final time =
        '${twoDigits(now.hour)}:${twoDigits(now.minute)}:${twoDigits(now.second)}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(date, style: const TextStyle(fontSize: 10, height: 1.2)),
          Text(time, style: const TextStyle(fontSize: 10, height: 1.2)),
        ],
      ),
    );
  }

  Widget _buildNotificationButton(List<Notice> notices, {Color? foreground}) {
    final dark = _isDarkMode;
    final iconColor = foreground ?? (dark ? Colors.white : Colors.black87);

    final notificationCount = _notificationStore.unreadCount;

    if (DemoPhoneAuthService.enabled) {
      return IconButton(
        tooltip: _tr('Notifications'),
        constraints: const BoxConstraints(minWidth: 28, minHeight: 36),
        padding: const EdgeInsets.all(4),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: _openLocalNotificationPanel,
        icon: Badge(
          backgroundColor: Colors.red,
          textColor: Colors.white,
          isLabelVisible: notificationCount > 0,
          label: Text(notificationCount > 99 ? '99+' : '$notificationCount'),
          child: Icon(
            Icons.notifications_none_outlined,
            size: 18,
            color: iconColor,
          ),
        ),
      );
    }

    return ChatUnreadBuilder(
      teacher: false,
      builder: (context, unread, markRead) {
        final hub = ChatHub.instance;
        final shownNotices = notices
            .where((n) => !hub.isCleared('member_notice_${n.id}'))
            .toList();
        final meetingNotifications = MockMeetingStore.instance
            .notificationsForMemberGroup(widget.group.id)
            .where((n) => !hub.isCleared('meeting_${n.meeting.id}'))
            .toList();
        final notificationCount =
            shownNotices.length +
            meetingNotifications.length +
            _quizNotifications.notifications
                .where(
                  (q) =>
                      _quizNotifications.isUnread(q) &&
                      !hub.isCleared('quiz_${q.id}'),
                )
                .length;
        return IconButton(
          tooltip: _tr('Notifications'),
          constraints: const BoxConstraints(minWidth: 28, minHeight: 36),
          padding: const EdgeInsets.all(4),
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () async {
            if (unread.isEmpty) {
              _showNotifications(shownNotices, meetingNotifications);
              return;
            }

            final picked = await showUnreadChats(
              context,
              unread,
              _tr('Notifications'),
              _tr('Close'),
              otherLabel: notificationCount > 0 ? _tr('Notice board') : null,
              clearLabel: _tr('All clear'),
            );
            if (!mounted || picked == null) return;
            if (picked == '!') {
              await _clearNotifications(shownNotices, meetingNotifications);
              return;
            }
            if (picked == '*') {
              _showNotifications(shownNotices, meetingNotifications);
              return;
            }
            setState(() => _index = 1);
            ChatHub.instance.requestOpen(picked);
          },
          icon: Badge(
            backgroundColor: Colors.red,
            textColor: Colors.white,
            isLabelVisible: notificationCount + unread.length > 0,
            label: Text('${notificationCount + unread.length}'),
            child: Icon(
              Icons.notifications_none_outlined,
              size: 18,
              color: iconColor,
            ),
          ),
        );
      },
    );
  }

  Future<void> _clearNotifications(
    List<Notice> notices,
    List<MockMeetingNotification> meetingNotifications,
  ) async {
    final quizzes = _quizNotifications.notifications;
    await ChatHub.instance.clearAll([
      for (final n in notices) 'member_notice_${n.id}',
      for (final n in meetingNotifications) 'meeting_${n.meeting.id}',
      for (final q in quizzes) 'quiz_${q.id}',
    ]);
    if (mounted) await _quizNotifications.markSeen(quizzes);
  }

  Widget _buildThemeButton({Color? foreground}) {
    final dark = _isDarkMode;
    final iconColor = foreground ?? (dark ? Colors.white : Colors.black87);
    return IconButton(
      key: _themeButtonKey,
      tooltip: dark
          ? (_tr('Switch to light mode'))
          : (_tr('Switch to dark mode')),
      constraints: const BoxConstraints(minWidth: 28, minHeight: 36),
      padding: const EdgeInsets.all(4),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(
        dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        size: 18,
        color: iconColor,
      ),
      onPressed: () {
        themeWipe(
          context,
          from: _themeButtonKey,
          () => setState(() => AppSettings.instance.toggleTheme()),
        );
      },
    );
  }

  Widget _buildMemberDrawer() {
    final dark = _isDarkMode;
    final surface = dark ? const Color(0xFF1F2937) : Colors.white;
    final selectedTileColor = dark
        ? const Color(0xFF374151)
        : AppColors.surfaceLight;

    ListTile destination({
      required String label,
      required int index,
      required IconData icon,
      IconData? selectedIcon,
      Color? iconColor,
    }) {
      final selected = _index == index;
      return ListTile(
        leading: Icon(
          selected ? (selectedIcon ?? icon) : icon,
          color: iconColor ?? (selected ? const Color(0xFF1B9A85) : null),
        ),
        title: Text(_tr(label)),
        selected: selected,
        selectedTileColor: selectedTileColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: () {
          Navigator.pop(context);
          setState(() => _index = index);
        },
      );
    }

    return Drawer(
      backgroundColor: surface,
      child: SafeArea(
        child: Column(
          children: [
            UserAccountsDrawerHeader(
              margin: EdgeInsets.zero,
              accountName: Text(_memberName),
              accountEmail: Text(widget.group.name),
              currentAccountPicture: CircleAvatar(
                backgroundColor: Colors.white,
                child: Text(
                  _memberName.isEmpty ? 'A' : _memberName[0].toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.headingLight,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.headingLight, AppColors.accentHover],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                children: [
                  destination(
                    label: 'Home',
                    index: 0,
                    icon: AppIcons.home,
                    selectedIcon: AppIcons.homeActive,
                  ),
                  destination(
                    label: 'Chat',
                    index: 1,
                    icon: AppIcons.chat,
                    selectedIcon: AppIcons.chatActive,
                    iconColor: AppColors.brandBlue,
                  ),
                  destination(
                    label: 'Notices',
                    index: 2,
                    icon: Icons.campaign_outlined,
                    selectedIcon: Icons.campaign,
                  ),
                  destination(
                    label: 'Meetings',
                    index: 3,
                    icon: AppIcons.meetings,
                    selectedIcon: AppIcons.meetingsActive,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _quizNotificationText(String english, String tamil, String sinhala) {
    if (_language == 'ta') return tamil;
    if (_language == 'si') return sinhala;
    return english;
  }

  Widget _buildQuizNotificationTile(QuizNotification notification) {
    final quiz = notification.quiz;

    final title = quiz.isSudden
        ? _quizNotificationText(
            'Sudden Quiz',
            'திடீர் வினாடி வினா',
            'හදිසි ප්‍රශ්නාවලිය',
          )
        : notification.reminder
        ? _quizNotificationText(
            'Quiz Reminder',
            'வினாடி வினா நினைவூட்டல்',
            'ප්‍රශ්නාවලි සිහිකැඳවීම',
          )
        : _quizNotificationText(
            'New Scheduled Quiz',
            'புதிய திட்டமிட்ட வினாடி வினா',
            'නව නියමිත ප්‍රශ්නාවලිය',
          );

    final date = DateFormat('dd MMM yyyy').format(quiz.startTime.toLocal());

    final start = DateFormat('h:mm a').format(quiz.startTime.toLocal());

    final end = DateFormat('h:mm a').format(quiz.endTime.toLocal());

    final endDate =
        DateUtils.isSameDay(quiz.startTime.toLocal(), quiz.endTime.toLocal())
        ? ''
        : '${DateFormat('dd MMM yyyy').format(quiz.endTime.toLocal())}, ';

    final status = quiz.isActive
        ? _quizNotificationText(
            'Live now',
            'இப்போது நடைபெறுகிறது',
            'දැන් ක්‍රියාත්මකයි',
          )
        : _quizNotificationText('Upcoming', 'வரவிருக்கிறது', 'ඉදිරියේදී');

    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            quiz.isSudden ? Icons.bolt_outlined : Icons.event_note_outlined,
            color: const Color(0xFF1B9A85),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(
                quiz.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(quiz.teacherName),
              Text(quiz.subject),
              const SizedBox(height: 4),
              Text(date),
              Text('$start - $endDate$end'),
              const SizedBox(height: 4),
              Text(
                status,
                style: const TextStyle(
                  color: Color(0xFF1B9A85),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          trailing: _quizNotifications.isUnread(notification)
              ? const Icon(Icons.circle, size: 9, color: Color(0xFF1B9A85))
              : null,
        ),
        const Divider(),
      ],
    );
  }

  Future<void> _showNotifications(
    List<Notice> notices,
    List<MockMeetingNotification> meetingNotifications,
  ) async {
    final quizNotifications = _quizNotifications.notifications
        .where((q) => !ChatHub.instance.isCleared('quiz_${q.id}'))
        .toList();
    final size = MediaQuery.sizeOf(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _memberThemedDialog(
        AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.notifications_none_outlined),
              const SizedBox(width: 8),
              Text(_tr('Notifications')),
            ],
          ),
          content:
              notices.isEmpty &&
                  meetingNotifications.isEmpty &&
                  quizNotifications.isEmpty
              ? Text(
                  _tr('You are all caught up. There are no notifications yet.'),
                )
              : SizedBox(
                  width: (size.width - 64).clamp(0.0, 360.0).toDouble(),
                  height: (size.height * 0.55).clamp(160.0, 420.0).toDouble(),
                  child: ListView(
                    children: [
                      for (final quizNotification in quizNotifications)
                        _buildQuizNotificationTile(quizNotification),
                      for (final notice in notices)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.campaign_outlined),
                          title: Text(_tr(notice.title)),
                          subtitle: Text(_tr(notice.body)),
                        ),
                      for (final notification in meetingNotifications)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.videocam_outlined),
                          title: Text(notification.meeting.title),
                          subtitle: Text(
                            '${notification.meeting.groupName} · '
                            '${DateFormat('dd MMM yyyy, h:mm a').format(notification.meeting.scheduledTime)}\n'
                            '${notification.meeting.meetingUrl}',
                          ),
                          isThreeLine: true,
                        ),
                    ],
                  ),
                ),
          actions: [
            if (notices.isNotEmpty ||
                meetingNotifications.isNotEmpty ||
                quizNotifications.isNotEmpty)
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _clearNotifications(notices, meetingNotifications);
                },
                child: Text(_tr('All clear')),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_tr('Close')),
            ),
          ],
        ),
      ),
    );

    if (mounted) {
      await _quizNotifications.markSeen(quizNotifications);
    }
  }

  void _showPaymentReminder() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MemberPaymentsScreen(memberId: widget.member.id),
      ),
    );
  }

  Widget _buildLanguageToggle(Color teal) {
    final backgroundColor = _isDarkMode
        ? const Color(0xFF374151)
        : Colors.white;

    final borderColor = _isDarkMode
        ? const Color(0xFF4B5563)
        : const Color(0xFFE2E8F0);

    Widget languageOption(String value, String label) {
      final selected = _language == value;

      return Tooltip(
        message: value,
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            onTap: () {
              setState(() {
                AppSettings.instance.setLanguage(value);
              });
            },
            borderRadius: BorderRadius.circular(6),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 24,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? teal : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : teal,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('member-language-switch'),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          languageOption('English', 'EN'),
          const SizedBox(width: 2),
          languageOption('Tamil', '\u0BA4'),
          const SizedBox(width: 2),
          languageOption('Sinhala', '\u0DC3\u0DD2'),
        ],
      ),
    );
  }

  Widget _buildProfileAvatar(Color teal) {
    final initial = _memberName.isNotEmpty ? _memberName[0].toUpperCase() : 'A';

    return PopupMenuButton<String>(
      tooltip: _tr('Profile'),
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      elevation: 5,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 280),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (action) async {
        if (!mounted) return;

        if (action == 'profile') {
          await _showProfileDetails();
        } else if (action == 'exit') {
          await memberSignOut(context);
        }
      },
      itemBuilder: (menuContext) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: teal,
                backgroundImage: _memberImage != null
                    ? MemoryImage(base64Decode(_memberImage!))
                    : null,
                child: _memberImage == null
                    ? Text(
                        initial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _memberName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      widget.group.name,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'profile',
          height: 40,
          child: Row(
            children: [
              Icon(Icons.person_outline, size: 18, color: teal),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _tr('View Profile'),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const Icon(Icons.chevron_right, size: 16),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'exit',
          height: 40,
          child: Row(
            children: [
              const Icon(
                Icons.switch_account_outlined,
                size: 18,
                color: Colors.redAccent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  signOutLabel(),
                  style: const TextStyle(fontSize: 13, color: Colors.redAccent),
                ),
              ),
            ],
          ),
        ),
      ],
      child: CircleAvatar(
        radius: 12,
        backgroundColor: teal,
        backgroundImage: _memberImage != null
            ? MemoryImage(base64Decode(_memberImage!))
            : null,
        child: _memberImage == null
            ? Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              )
            : null,
      ),
    );
  }

  Member get _currentMember => Member(
    id: widget.member.id,
    name: _memberName,
    phone: _memberPhone,
    groupId: widget.member.groupId,
  );

  // ignore: unused_element
  Future<void> _openModernAiTeacher() async {
    try {
      final storage = await StorageService.init();
      await storage.setLanguage(
        _language == 'Tamil'
            ? 'ta'
            : _language == 'Sinhala'
            ? 'si'
            : 'en',
      );
      if (!mounted) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Theme(
            data: _buildMemberTheme(),
            child: ProviderScope(
              overrides: [storageServiceProvider.overrideWithValue(storage)],
              child: const Scaffold(body: AiTeacherScreen()),
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open AI Teacher: $error')),
        );
      }
    }
  }

  Future<void> _openAiTeacher({
    List<MemberChatContact> Function()? forwardContactsProvider,
  }) async {
    try {
      final storage = await StorageService.init();
      await storage.setLanguage(
        _language == 'Tamil'
            ? 'ta'
            : _language == 'Sinhala'
            ? 'si'
            : 'en',
      );
      if (!mounted) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Theme(
            data: _buildMemberTheme(),
            child: ProviderScope(
              overrides: [storageServiceProvider.overrideWithValue(storage)],
              child: Scaffold(
                body: AiroAiScreen(
                  memberName: _memberName,
                  forwardContactsProvider: forwardContactsProvider,
                  memberId: widget.member.id,
                  groupId: widget.group.id,
                ),
              ),
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open Airo AI: $error')),
        );
      }
    }
  }

  Future<void> _openMetaAiChat() async {
    try {
      final storage = await StorageService.init();
      await storage.setLanguage(
        _language == 'Tamil'
            ? 'ta'
            : _language == 'Sinhala'
            ? 'si'
            : 'en',
      );
      if (!mounted) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Theme(
            data: _buildMemberTheme(),
            child: ProviderScope(
              overrides: [storageServiceProvider.overrideWithValue(storage)],
              child: const MetaAiChatScreen(),
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open Meta AI: $error')),
        );
      }
    }
  }

  LinearGradient _memberProfileGradient(bool isDark) {
    return LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: isDark
          ? const [Color(0xFF123B54), Color(0xFF12574F), Color(0xFF206444)]
          : const [Color(0xFF116B9E), Color(0xFF1A9688), Color(0xFF36AC6C)],
    );
  }

  Future<void> _showProfileDetails() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (pageContext) => StatefulBuilder(
          builder: (context, refreshProfile) {
            final isDark = Theme.of(context).brightness == Brightness.dark;

            final panelColor = isDark ? const Color(0xFF1B2730) : Colors.white;

            final textColor = isDark
                ? const Color(0xFFEDF4F7)
                : const Color(0xFF212C58);

            final mutedColor = isDark
                ? const Color(0xFFA6B7C3)
                : const Color(0xFF64748B);

            final accent = isDark
                ? const Color(0xFF65DCC4)
                : const Color(0xFF1A9688);

            final initial = _memberName.isNotEmpty
                ? _memberName[0].toUpperCase()
                : 'A';

            Future<void> openEditor([String section = 'all']) async {
              await _editProfile(section: section);
              if (context.mounted) {
                refreshProfile(() {});
              }
            }

            Widget menuItem({
              required IconData icon,
              required Color iconColor,
              required String title,
              required String subtitle,
              String section = 'all',
            }) {
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 6,
                ),
                leading: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: isDark ? 0.22 : 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: isDark
                        ? Color.lerp(iconColor, Colors.white, 0.35)
                        : iconColor,
                    size: 21,
                  ),
                ),
                title: Text(
                  title,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  subtitle,
                  style: TextStyle(color: mutedColor, fontSize: 12),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: textColor,
                  size: 22,
                ),
                onTap: () => openEditor(section),
              );
            }

            String localized(String english, String tamil, String sinhala) {
              if (AppSettings.instance.isTamil) return tamil;
              if (AppSettings.instance.isSinhala) return sinhala;
              return english;
            }

            return Scaffold(
              backgroundColor: Colors.transparent,
              body: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: _memberProfileGradient(isDark),
                ),
                child: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      IconButton(
                                        onPressed: () =>
                                            Navigator.pop(pageContext),
                                        icon: const Icon(
                                          Icons.arrow_back_rounded,
                                          color: Colors.white,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          _tr('Profile'),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 48),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 24),
                                Center(
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      InkWell(
                                        onTap: openEditor,
                                        customBorder: const CircleBorder(),
                                        child: Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: const BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                          ),
                                          child: CircleAvatar(
                                            radius: 52,
                                            backgroundColor: const Color(
                                              0xFFE0F2F1,
                                            ),
                                            backgroundImage:
                                                _memberImage != null
                                                ? MemoryImage(
                                                    base64Decode(_memberImage!),
                                                  )
                                                : null,
                                            child: _memberImage == null
                                                ? Text(
                                                    initial,
                                                    style: const TextStyle(
                                                      color: Color(0xFF1A9688),
                                                      fontSize: 44,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  )
                                                : null,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        top: -2,
                                        right: -4,
                                        child: Material(
                                          color: Colors.white,
                                          shape: const CircleBorder(),
                                          child: IconButton(
                                            onPressed: openEditor,
                                            icon: const Icon(
                                              Icons.edit_rounded,
                                              color: Color(0xFF1A9688),
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        _memberName,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 25,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        _memberPhone,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xFFE0F2F1),
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 30),
                                Expanded(
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 680,
                                      ),
                                      child: Container(
                                        width: double.infinity,
                                        margin: const EdgeInsets.fromLTRB(
                                          6,
                                          0,
                                          6,
                                          12,
                                        ),
                                        padding: const EdgeInsets.fromLTRB(
                                          14,
                                          10,
                                          14,
                                          18,
                                        ),
                                        decoration: BoxDecoration(
                                          color: panelColor,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: accent,
                                            width: 1,
                                          ),
                                        ),
                                        child: Material(
                                          color: Colors.transparent,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              menuItem(
                                                icon: Icons
                                                    .person_outline_rounded,
                                                section: 'personal',
                                                iconColor: const Color(
                                                  0xFF1A9688,
                                                ),
                                                title: localized(
                                                  'Personal Details',
                                                  'தனிப்பட்ட விவரங்கள்',
                                                  'පෞද්ගලික විස්තර',
                                                ),
                                                subtitle: localized(
                                                  'View and edit your information',
                                                  'உங்கள் தகவல்களைத் திருத்துக',
                                                  'ඔබගේ තොරතුරු සංස්කරණය කරන්න',
                                                ),
                                              ),
                                              Divider(
                                                height: 1,
                                                color: mutedColor.withValues(
                                                  alpha: 0.25,
                                                ),
                                              ),
                                              menuItem(
                                                icon: Icons
                                                    .contact_phone_outlined,
                                                section: 'contact',
                                                iconColor: const Color(
                                                  0xFF116B9E,
                                                ),
                                                title: localized(
                                                  'Contact Information',
                                                  'தொடர்பு விவரங்கள்',
                                                  'සම්බන්ධතා තොරතුරු',
                                                ),
                                                subtitle: localized(
                                                  'Phone, email and address',
                                                  'தொலைபேசி, மின்னஞ்சல், முகவரி',
                                                  'දුරකථන, ඊමේල් සහ ලිපිනය',
                                                ),
                                              ),
                                              Divider(
                                                height: 1,
                                                color: mutedColor.withValues(
                                                  alpha: 0.25,
                                                ),
                                              ),
                                              menuItem(
                                                icon: Icons.info_outline,
                                                section: 'about',
                                                iconColor: const Color(
                                                  0xFF36AC6C,
                                                ),
                                                title: localized(
                                                  'About Me',
                                                  'என்னைப் பற்றி',
                                                  'මා ගැන',
                                                ),
                                                subtitle: localized(
                                                  'Your personal introduction',
                                                  'உங்கள் சுய அறிமுகம்',
                                                  'ඔබගේ හැඳින්වීම',
                                                ),
                                              ),
                                              Divider(
                                                height: 1,
                                                color: mutedColor.withValues(
                                                  alpha: 0.25,
                                                ),
                                              ),
                                              ListTile(
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 6,
                                                    ),
                                                leading: CircleAvatar(
                                                  backgroundColor: accent
                                                      .withValues(alpha: 0.12),
                                                  child: Icon(
                                                    Icons.groups_outlined,
                                                    color: accent,
                                                  ),
                                                ),
                                                title: Text(
                                                  _tr('Group'),
                                                  style: TextStyle(
                                                    color: textColor,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                subtitle: Text(
                                                  widget.group.name,
                                                  style: TextStyle(
                                                    color: mutedColor,
                                                  ),
                                                ),
                                              ),
                                              const Spacer(),
                                              const SizedBox(height: 30),
                                              Text(
                                                'AIRO TECH HUB',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: accent,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: 0.6,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _showSettings() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            BackButton(onPressed: () => Navigator.pop(dialogContext)),
            Expanded(child: Text(_tr('Settings'))),
          ],
        ),
        content: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setLocal) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.edit_outlined),
                  title: Text(_tr('Edit profile')),
                  onTap: () async {
                    Navigator.pop(dialogContext);
                    await _editProfile();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.blur_on),
                  title: Text(_tr('Glass theme')),
                  value: AppSettings.instance.glassTheme,
                  onChanged: (v) {
                    AppSettings.instance.setGlass(v);
                    setLocal(() {});
                  },
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: const Icon(Icons.lock_outline),
                  title: Text(_tr('Security')),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_tr('Screen lock type')),
                      subtitle: Text(lockTypeLabel(_lockType)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await _changeScreenLock();
                        setLocal(() {});
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_tr('Fingerprint')),
                      value: _fingerprintEnabled,
                      onChanged: !_securityEnabled
                          ? null
                          : (v) async {
                              await _toggleFingerprint(v);
                              setLocal(() {});
                            },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_tr('Close')),
          ),
        ],
      ),
    );
  }

  Future<void> _editProfile({String section = 'all'}) async {
    _nameController.text = _memberName;
    _phoneController.text = _memberPhone;

    final extraCtrls = <String, TextEditingController>{
      for (final k in _extraFields)
        k: TextEditingController(text: _extra[k] ?? ''),
    };

    final formKey = GlobalKey<FormState>();
    String? tempImage = _memberImage;

    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;

            final panelColor = isDark ? const Color(0xFF1B2730) : Colors.white;

            final outlineColor = isDark
                ? const Color(0xFF368E80)
                : const Color(0xFF1A9688);

            final fieldColor = isDark
                ? const Color(0xFF23343E)
                : const Color(0xFFF7FAFA);

            final initial = _nameController.text.isNotEmpty
                ? _nameController.text[0].toUpperCase()
                : 'A';

            final inputBorder = OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: outlineColor.withValues(alpha: 0.35),
              ),
            );

            return Scaffold(
              backgroundColor: Colors.transparent,
              body: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: _memberProfileGradient(isDark),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            IconButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                section == 'personal'
                                    ? (AppSettings.instance.isSinhala
                                          ? 'පෞද්ගලික විස්තර'
                                          : (_isTamil
                                                ? 'தனிப்பட்ட விவரங்கள்'
                                                : 'Personal Details'))
                                    : section == 'contact'
                                    ? (AppSettings.instance.isSinhala
                                          ? 'සම්බන්ධතා තොරතුරු'
                                          : (_isTamil
                                                ? 'தொடர்பு விவரங்கள்'
                                                : 'Contact Information'))
                                    : section == 'about'
                                    ? (AppSettings.instance.isSinhala
                                          ? 'මා ගැන'
                                          : (_isTamil
                                                ? 'என்னைப் பற்றி'
                                                : 'About Me'))
                                    : _tr('Edit profile'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 48),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(6, 16, 6, 12),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: Column(
                                children: [
                                  Center(
                                    child: Stack(
                                      children: [
                                        CircleAvatar(
                                          radius: 44,
                                          backgroundColor: const Color(
                                            0xFFE0F2F1,
                                          ),
                                          backgroundImage: tempImage != null
                                              ? MemoryImage(
                                                  base64Decode(tempImage!),
                                                )
                                              : null,
                                          child: tempImage == null
                                              ? Text(
                                                  initial,
                                                  style: const TextStyle(
                                                    fontSize: 34,
                                                    fontWeight: FontWeight.bold,
                                                    color: Color(0xFF1A9688),
                                                  ),
                                                )
                                              : null,
                                        ),
                                        Positioned(
                                          bottom: 0,
                                          right: 0,
                                          child: InkWell(
                                            onTap: () async {
                                              await _showImagePickerSheet(
                                                dialogContext,
                                                hasImage: tempImage != null,
                                                onImageSelected: (newImage) {
                                                  setDialogState(() {
                                                    tempImage = newImage;
                                                  });
                                                },
                                                onImageRemoved: () {
                                                  setDialogState(() {
                                                    tempImage = null;
                                                  });
                                                },
                                              );
                                            },
                                            customBorder: const CircleBorder(),
                                            child: CircleAvatar(
                                              radius: 15,
                                              backgroundColor: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                              child: const Icon(
                                                Icons.camera_alt,
                                                size: 16,
                                                color: Color(0xFF1A9688),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () async {
                                      await _showImagePickerSheet(
                                        dialogContext,
                                        hasImage: tempImage != null,
                                        onImageSelected: (newImage) {
                                          setDialogState(() {
                                            tempImage = newImage;
                                          });
                                        },
                                        onImageRemoved: () {
                                          setDialogState(() {
                                            tempImage = null;
                                          });
                                        },
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.photo_camera_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      AppSettings.instance.isSinhala
                                          ? 'ඡායාරූපය වෙනස් කරන්න'
                                          : (_isTamil
                                                ? 'படத்தை மாற்றுக'
                                                : 'Change photo'),
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(18),
                                    decoration: BoxDecoration(
                                      color: panelColor,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: outlineColor),
                                    ),
                                    child: Material(
                                      color: Colors.transparent,
                                      child: Theme(
                                        data: Theme.of(context).copyWith(
                                          inputDecorationTheme:
                                              InputDecorationTheme(
                                                filled: true,
                                                fillColor: fieldColor,
                                                border: inputBorder,
                                                enabledBorder: inputBorder,
                                                focusedBorder:
                                                    OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                      borderSide: BorderSide(
                                                        color: outlineColor,
                                                        width: 1.5,
                                                      ),
                                                    ),
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 16,
                                                    ),
                                              ),
                                        ),
                                        child: Form(
                                          key: formKey,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (section == 'all' ||
                                                  section == 'personal')
                                                TextFormField(
                                                  controller: _nameController,
                                                  onChanged: (_) =>
                                                      setDialogState(() {}),
                                                  decoration: InputDecoration(
                                                    labelText: _isTamil
                                                        ? 'பெயர்'
                                                        : 'Name',
                                                  ),
                                                  validator: (value) =>
                                                      value == null ||
                                                          value.trim().isEmpty
                                                      ? (_isTamil
                                                            ? 'பெயரை உள்ளிடவும்'
                                                            : 'Enter a name')
                                                      : null,
                                                ),
                                              if (section == 'all' ||
                                                  section == 'personal')
                                                const SizedBox(height: 8),
                                              if (section == 'all' ||
                                                  section == 'personal')
                                                TextFormField(
                                                  controller: _phoneController,
                                                  keyboardType:
                                                      TextInputType.phone,
                                                  decoration: InputDecoration(
                                                    labelText: _isTamil
                                                        ? 'தொலைபேசி'
                                                        : 'Phone',
                                                  ),
                                                  validator: (value) =>
                                                      value == null ||
                                                          value.trim().isEmpty
                                                      ? (_isTamil
                                                            ? 'தொலைபேசி எண்ணை உள்ளிடவும்'
                                                            : 'Enter a phone number')
                                                      : null,
                                                ),
                                              ..._buildExtraFields(
                                                extraCtrls,
                                                setDialogState,
                                                section: section,
                                              ),
                                              const SizedBox(height: 24),
                                              FilledButton(
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: const Color(
                                                    0xFF117D72,
                                                  ),
                                                  foregroundColor: Colors.white,
                                                  minimumSize:
                                                      const Size.fromHeight(50),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                  ),
                                                ),
                                                onPressed: () {
                                                  if (formKey.currentState!
                                                      .validate()) {
                                                    Navigator.pop(
                                                      dialogContext,
                                                      true,
                                                    );
                                                  }
                                                },
                                                child: Text(_tr('Save')),
                                              ),
                                              const SizedBox(height: 8),
                                              TextButton(
                                                onPressed: () => Navigator.pop(
                                                  dialogContext,
                                                  false,
                                                ),
                                                child: Text(_tr('Cancel')),
                                              ),
                                              const SizedBox(height: 18),
                                              Text(
                                                'AIRO TECH HUB',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: isDark
                                                      ? const Color(0xFF65DCC4)
                                                      : const Color(0xFF1A9688),
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: 0.6,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );

    if (updated == true && mounted) {
      final name = _nameController.text.trim();
      final phone = _phoneController.text.trim();
      try {
        final preferences = await SharedPreferences.getInstance();
        final nameSaved = await preferences.setString(_profileNameKey, name);
        final phoneSaved = await preferences.setString(_profilePhoneKey, phone);
        if (tempImage != null) {
          await preferences.setString(_profileImageKey, tempImage!);
        } else {
          await preferences.remove(_profileImageKey);
        }
        for (final k in _extraFields) {
          await preferences.setString(_extraKey(k), extraCtrls[k]!.text.trim());
        }
        if (!nameSaved || !phoneSaved) {
          throw StateError('The profile changes were not saved.');
        }

        if (mounted) {
          setState(() {
            _memberName = name;
            _memberPhone = phone;
            _memberImage = tempImage;
            _extra
              ..clear()
              ..addAll({
                for (final k in _extraFields) k: extraCtrls[k]!.text.trim(),
              });
          });
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save profile: $error')),
          );
        }
      }
    }
  }

  List<Widget> _buildExtraFields(
    Map<String, TextEditingController> c,
    StateSetter setS, {
    String section = 'all',
  }) {
    bool show(String s) => section == 'all' || section == s;
    return [
      if (show('contact')) const SizedBox(height: 8),
      if (show('contact'))
        TextFormField(
          controller: c['email'],
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(labelText: _tr('Email (optional)')),
          validator: (v) => (v == null || v.trim().isEmpty || v.contains('@'))
              ? null
              : 'Enter a valid email',
        ),
      if (show('personal')) const SizedBox(height: 8),
      if (show('personal'))
        TextFormField(
          controller: c['dob'],
          readOnly: true,
          decoration: InputDecoration(
            labelText: _tr('Date of birth'),
            suffixIcon: const Icon(Icons.calendar_today, size: 18),
          ),
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: DateTime(2010),
              firstDate: DateTime(1950),
              lastDate: DateTime.now(),
            );
            if (d != null) {
              c['dob']!.text =
                  '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
              setS(() {});
            }
          },
        ),
      if (show('personal')) const SizedBox(height: 8),
      if (show('personal'))
        DropdownButtonFormField<String>(
          initialValue: ['Male', 'Female', 'Other'].contains(c['gender']!.text)
              ? c['gender']!.text
              : null,
          decoration: InputDecoration(labelText: _tr('Gender (optional)')),
          items: [
            'Male',
            'Female',
            'Other',
          ].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
          onChanged: (v) {
            c['gender']!.text = v ?? '';
            setS(() {});
          },
        ),
      if (show('contact')) const SizedBox(height: 8),
      if (show('contact'))
        TextFormField(
          controller: c['address'],
          decoration: InputDecoration(labelText: _tr('Address / City')),
        ),
      if (show('about')) const SizedBox(height: 8),
      if (show('about'))
        TextFormField(
          controller: c['bio'],
          maxLines: 2,
          maxLength: 120,
          decoration: InputDecoration(labelText: _tr('About me')),
        ),
      if (show('contact')) const SizedBox(height: 8),
      if (show('contact'))
        TextFormField(
          controller: c['parentName'],
          decoration: InputDecoration(labelText: _tr('Parent / Guardian name')),
        ),
      if (show('contact')) const SizedBox(height: 8),
      if (show('contact'))
        TextFormField(
          controller: c['parentPhone'],
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: _tr('Parent / Guardian phone'),
          ),
          validator: (v) =>
              (v == null ||
                  v.trim().isEmpty ||
                  RegExp(r'^0\d{9}$').hasMatch(v.trim()))
              ? null
              : 'Enter 10 digits starting with 0',
        ),
      if (show('personal')) const SizedBox(height: 8),
      if (show('personal'))
        TextFormField(
          controller: c['school'],
          decoration: InputDecoration(labelText: _tr('School name')),
        ),
    ];
  }

  Future<void> _showImagePickerSheet(
    BuildContext context, {
    required bool hasImage,
    required ValueChanged<String> onImageSelected,
    required VoidCallback onImageRemoved,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(
                  _isTamil
                      ? 'கேலரியில் இருந்து படம் தேர்வு செய்'
                      : 'Choose photo from device',
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  try {
                    final file = await FilePicker.pickFile(
                      type: FileType.image,
                    );
                    if (file != null) {
                      final bytes = await file.readAsBytes();
                      if (!mounted) return;
                      final cropped = await Navigator.push<Uint8List>(
                        this.context,
                        MaterialPageRoute(
                          builder: (_) => _CropScreen(imageBytes: bytes),
                        ),
                      );
                      if (cropped != null) {
                        onImageSelected(base64Encode(cropped));
                      }
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(
                          content: Text(
                            _isTamil
                                ? 'படம் ஏற்றுவதில் பிழை: $e'
                                : 'Error picking image: $e',
                          ),
                        ),
                      );
                    }
                  }
                },
              ),
              if (hasImage)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: Text(
                    _isTamil ? 'படத்தை நீக்கு' : 'Remove photo',
                    style: const TextStyle(color: Colors.red),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onImageRemoved();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  final Member member;
  final Group group;
  final bool isTamil;
  final bool isDark;
  final List<Notice> notices;

  const _HomeTab({
    required this.member,
    required this.group,
    required this.notices,
    required this.isTamil,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = MediaQuery.sizeOf(context).width < 500
        ? 18.0
        : 24.0;

    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: 20,
      ),
      children: [
        const MemberReminderBoard(),
        MemberNoticeBoard(notices: notices),
        const SizedBox(height: 20),
        TimetableBoard(group: group, member: member),
        const SizedBox(height: 20),
        TeacherSquares(member: member),
      ],
    );
  }
}

class _CropScreen extends StatefulWidget {
  final Uint8List imageBytes;
  const _CropScreen({required this.imageBytes});

  @override
  State<_CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<_CropScreen> {
  final CropController _controller = CropController();
  bool _cropping = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Crop photo'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          TextButton(
            onPressed: _cropping
                ? null
                : () {
                    setState(() => _cropping = true);
                    _controller.cropCircle();
                  },
            child: const Text('Done'),
          ),
        ],
      ),
      body: Crop(
        image: widget.imageBytes,
        controller: _controller,
        aspectRatio: 1,
        withCircleUi: true,
        interactive: true,
        onCropped: (result) {
          switch (result) {
            case CropSuccess(:final croppedImage):
              Navigator.pop(context, croppedImage);
            case CropFailure(:final cause):
              setState(() => _cropping = false);
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text('Crop failed: $cause')));
          }
        },
      ),
    );
  }
}
