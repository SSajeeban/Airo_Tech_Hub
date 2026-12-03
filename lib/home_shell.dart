import 'chat_bell.dart';

import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';

import 'app_lock.dart';
import 'haptics.dart';

import 'admin/core/constants/app_icons.dart';
import 'admin/core/providers/app_providers.dart';
import 'admin/core/services/storage_service.dart';
import 'admin/features/ai_teacher/screens/airo_ai_screen.dart';
import 'admin/features/ai_teacher/screens/ai_teacher_screen.dart';
import 'admin/features/chat/screens/meta_ai_chat_screen.dart';
import 'chat_tab.dart';
import 'meetings_tab.dart';
import 'notices_tab.dart';
import 'mock_data.dart';
import 'library_tab.dart';
import 'mock_meeting_store.dart';
import 'timetable_board.dart';
import 'app_settings.dart';
import 'theme_wipe.dart';
import 'teacher_squares.dart';
import 'attendance_screen.dart';
import 'member_meetings_list.dart';

class HomeShell extends StatefulWidget {
  final Member member;
  final Group group;

  const HomeShell({super.key, required this.member, required this.group});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _themeButtonKey = GlobalKey();
  String _tr(String value) => AppSettings.instance.tr(value);
  int _index = 0;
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
  final LocalAuthentication _auth = LocalAuthentication();
  String get _vibrationKey => 'member_${widget.member.id}_vibration';
  int _vibrationLevel = 2;
  bool _fingerprintEnabled = false;
  bool _securityEnabled = false;
  bool _locked = false;
  LockType _lockType = LockType.none;
  AppLockStore get _lockStore => AppLockStore('${widget.member.id}');

  @override
  void initState() {
    super.initState();
    _memberName = widget.member.name;
    _memberPhone = widget.member.phone;
    _nameController = TextEditingController(text: _memberName);
    _phoneController = TextEditingController(text: _memberPhone);
    MockMeetingStore.instance.addListener(_onMeetingsChanged);
    unawaited(_loadSavedProfile());
    unawaited(_startLockCheck());
    _updateClock();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateClock());
  }

  void _updateClock() {
    if (mounted) {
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
      final vibration = preferences.getInt('${_vibrationKey}_level') ?? 2;
      if (!mounted) return;
      final type = await _lockStore.loadType();
      if (!mounted) return;
      setState(() {
        _fingerprintEnabled = enabled;
        _vibrationLevel = vibration;
        AppHaptics.level = vibration;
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

  void _haptic() {
    if (_vibrationLevel == 1) Vibration.vibrate(duration: 20, amplitude: 60);
    if (_vibrationLevel == 2) Vibration.vibrate(duration: 50, amplitude: 150);
    if (_vibrationLevel == 3) Vibration.vibrate(duration: 100, amplitude: 255);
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
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _onMeetingsChanged() {
    if (mounted) setState(() {});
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
      cardTheme: CardThemeData(
        color: isDark ? const Color(0xFF1F2937) : Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? colorScheme.surface : null,
        contentTextStyle: isDark
            ? TextStyle(color: colorScheme.onSurface)
            : null,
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
    final notices = MockDb.notices
        .where((notice) => notice.groupId == widget.group.id)
        .toList();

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
        isTamil: _isTamil,
        isDark: isDark,
      ),
      ChatTab(
        memberName: _memberName,
        memberId: widget.member.id,
        group: widget.group,
        onOpenAiTeacher: _openAiTeacher,
        onOpenMetaAiChat: _openMetaAiChat,
      ),
      NoticesTab(
        notices: MockDb.notices
            .where((n) => n.groupId == widget.group.id)
            .toList(),
      ),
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
        backgroundColor: _isDarkMode
            ? const Color(0xFF111827)
            : const Color(0xFFF8FAFB),
        appBar: AppBar(
          automaticallyImplyLeading: false,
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
        floatingActionButton: _index == 0 ? _buildAiTeacherButton(teal) : null,
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          labelBehavior: MediaQuery.sizeOf(context).width < 400
              ? NavigationDestinationLabelBehavior.alwaysHide
              : NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) {
            if (i == 4) {
              _showMoreOptions();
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
              icon: Icon(Icons.campaign_outlined),
              selectedIcon: Icon(Icons.campaign),
              label: _tr('Notices'),
            ),
            NavigationDestination(
              icon: Icon(AppIcons.meetings),
              selectedIcon: Icon(AppIcons.meetingsActive),
              label: _tr('Meetings'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.more_horiz),
              label: _tr('More'),
            ),
          ],
        ),
      ),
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

        return Theme(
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
      },
    );

    if (!mounted) return;

    switch (action) {
      case 'library':
        setState(() => _index = 4);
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
    final meetingNotifications = MockMeetingStore.instance
        .notificationsForMemberGroup(widget.group.id);
    final notificationCount = notices.length + meetingNotifications.length;
    return ChatUnreadBuilder(
      teacher: false,
      builder: (context, unread, markRead) => IconButton(
        tooltip: _tr('Notifications'),
        constraints: const BoxConstraints(minWidth: 28, minHeight: 36),
        padding: const EdgeInsets.all(4),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: () async {
          if (unread.isEmpty) {
            _showNotifications(notices, meetingNotifications);
            return;
          }
          final picked = await showUnreadChats(
            context,
            unread,
            _tr('Notifications'),
            _tr('Close'),
            otherLabel: notificationCount > 0 ? _tr('Notice board') : null,
          );
          if (!mounted || picked == null) return;
          if (picked == '*') {
            _showNotifications(notices, meetingNotifications);
            return;
          }
          setState(() => _index = 1);
          ChatHub.instance.requestOpen(picked);
        },
        icon: Badge(
          isLabelVisible: notificationCount + unread.length > 0,
          label: Text('${notificationCount + unread.length}'),
          child: Icon(
            Icons.notifications_none_outlined,
            size: 18,
            color: iconColor,
          ),
        ),
      ),
    );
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

  void _showNotifications(
    List<Notice> notices,
    List<MockMeetingNotification> meetingNotifications,
  ) {
    showDialog<void>(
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
          content: notices.isEmpty && meetingNotifications.isEmpty
              ? Text(
                  _tr('You are all caught up. There are no notifications yet.'),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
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
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_tr('Close')),
            ),
          ],
        ),
      ),
    );
  }

  void _showPaymentReminder() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _memberThemedDialog(
        AlertDialog(
          title: Text(_tr('Monthly fee reminder')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_tr('Monthly fee due: Date not set.')),
              const SizedBox(height: 8),
              Text(_tr('Ask your teacher for your due date and payment link.')),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_tr('Close')),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _tr(
                        'Online payment is not set up yet. Please contact your teacher.',
                      ),
                    ),
                  ),
                );
              },
              child: Text(_tr('Pay now')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageToggle(Color teal) {
    final backgroundColor = _isDarkMode
        ? const Color(0xFF1F2937)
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
          languageOption('Tamil', 'த'),
          const SizedBox(width: 2),
          languageOption('Sinhala', 'සි'),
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

  Widget _buildAiTeacherButton(Color teal) {
    return FloatingActionButton(
      heroTag: 'member-ai-teacher',
      tooltip: _tr('AI Teacher'),
      backgroundColor: teal,
      foregroundColor: Colors.white,
      shape: const CircleBorder(),
      onPressed: _openModernAiTeacher,
      child: const Icon(Icons.auto_awesome),
    );
  }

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

  Future<void> _openAiTeacher() async {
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

  Future<void> _showProfileDetails() async {
    final initial = _memberName.isNotEmpty ? _memberName[0].toUpperCase() : 'A';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('Profile')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: const Color(0xFF1B9A85),
                backgroundImage: _memberImage != null
                    ? MemoryImage(base64Decode(_memberImage!))
                    : null,
                child: _memberImage == null
                    ? Text(
                        initial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 28,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _profileDetail(_tr('Name'), _memberName),
                    const SizedBox(height: 12),
                    _profileDetail(_tr('Phone'), _memberPhone),
                    const SizedBox(height: 12),
                    _profileDetail(_tr('Group'), widget.group.name),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_tr('Close')),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await _editProfile();
            },
            icon: const Icon(Icons.edit_outlined),
            label: Text(_tr('Edit profile')),
          ),
        ],
      ),
    );
  }

  void _showSettings() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('Settings')),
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
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.vibration),
                  title: Text(_tr('Vibration')),
                  subtitle: Slider(
                    min: 0,
                    max: 3,
                    divisions: 3,
                    value: _vibrationLevel.toDouble(),
                    label: [
                      'Off',
                      'Light',
                      'Medium',
                      'Strong',
                    ][_vibrationLevel],
                    onChanged: (v) async {
                      setLocal(() {});
                      setState(() => _vibrationLevel = v.round());
                      AppHaptics.level = v.round();
                      final preferences = await SharedPreferences.getInstance();
                      await preferences.setInt(
                        '${_vibrationKey}_level',
                        v.round(),
                      );
                      _haptic();
                    },
                  ),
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

  Widget _profileDetail(String label, String value) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: colors.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(color: colors.onSurface)),
      ],
    );
  }

  Future<void> _editProfile() async {
    _nameController.text = _memberName;
    _phoneController.text = _memberPhone;
    final extraCtrls = <String, TextEditingController>{
      for (final k in _extraFields)
        k: TextEditingController(text: _extra[k] ?? ''),
    };
    final formKey = GlobalKey<FormState>();
    String? tempImage = _memberImage;

    final updated = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final initial = _nameController.text.isNotEmpty
              ? _nameController.text[0].toUpperCase()
              : 'A';
          return AlertDialog(
            title: Text(_isTamil ? 'சுயவிவரத்தைத் திருத்து' : 'Edit profile'),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 44,
                            backgroundColor: const Color(0xFF1B9A85),
                            backgroundImage: tempImage != null
                                ? MemoryImage(base64Decode(tempImage!))
                                : null,
                            child: tempImage == null
                                ? Text(
                                    initial,
                                    style: const TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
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
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(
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
                      icon: const Icon(Icons.photo_camera_outlined, size: 16),
                      label: Text(
                        _isTamil ? 'படத்தை மாற்றுக' : 'Change photo',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _nameController,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: InputDecoration(
                        labelText: _isTamil ? 'பெயர்' : 'Name',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? (_isTamil ? 'பெயரை உள்ளிடவும்' : 'Enter a name')
                          : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: _isTamil ? 'தொலைபேசி' : 'Phone',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? (_isTamil
                                ? 'தொலைபேசி எண்ணை உள்ளிடவும்'
                                : 'Enter a phone number')
                          : null,
                    ),
                    ..._buildExtraFields(extraCtrls, setDialogState),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(_isTamil ? 'ரத்து' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (formKey.currentState!.validate()) {
                    Navigator.pop(dialogContext, true);
                  }
                },
                child: Text(_isTamil ? 'சேமி' : 'Save'),
              ),
            ],
          );
        },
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
    StateSetter setS,
  ) {
    return [
      const SizedBox(height: 8),
      TextFormField(
        controller: c['email'],
        keyboardType: TextInputType.emailAddress,
        decoration: InputDecoration(labelText: _tr('Email (optional)')),
        validator: (v) => (v == null || v.trim().isEmpty || v.contains('@'))
            ? null
            : 'Enter a valid email',
      ),
      const SizedBox(height: 8),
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
      const SizedBox(height: 8),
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
      const SizedBox(height: 8),
      TextFormField(
        controller: c['address'],
        decoration: InputDecoration(labelText: _tr('Address / City')),
      ),
      const SizedBox(height: 8),
      TextFormField(
        controller: c['bio'],
        maxLines: 2,
        maxLength: 120,
        decoration: InputDecoration(labelText: _tr('About me')),
      ),
      const SizedBox(height: 8),
      TextFormField(
        controller: c['parentName'],
        decoration: InputDecoration(labelText: _tr('Parent / Guardian name')),
      ),
      const SizedBox(height: 8),
      TextFormField(
        controller: c['parentPhone'],
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(labelText: _tr('Parent / Guardian phone')),
        validator: (v) =>
            (v == null ||
                v.trim().isEmpty ||
                RegExp(r'^0\d{9}$').hasMatch(v.trim()))
            ? null
            : 'Enter 10 digits starting with 0',
      ),
      const SizedBox(height: 8),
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

  const _HomeTab({
    required this.member,
    required this.group,
    required this.isTamil,
    required this.isDark,
  });

  String _tr(String value) => AppSettings.instance.tr(value);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final notices = MockDb.notices.where((n) => n.groupId == group.id).toList();

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      children: [
        Text(
          _tr('Notice board'),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ).copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: 4),
        if (notices.isEmpty)
          Text(
            _tr('No notices for you yet.'),
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
          )
        else
          Column(
            children: [
              for (final n in notices)
                Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(top: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF374151)
                          : Colors.grey.shade200,
                    ),
                  ),
                  child: ListTile(
                    dense: true,
                    title: Text(
                      _tr(n.title),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colors.onSurface,
                      ),
                    ),
                    subtitle: Text(
                      _tr(n.body),
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 20),
        Material(
          color: Colors.transparent,
          child: TimetableBoard(group: group, member: member, isDark: isDark),
        ),
        const SizedBox(height: 20),
        const MemberMeetingsList(),
        const SizedBox(height: 20),
        TeacherSquares(member: member),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${member.name} · Pro',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ).copyWith(color: colors.onSurface),
              ),
              const SizedBox(height: 4),
              Text(
                '${_tr('Your groups')}: ${group.name}',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
              ),
              const SizedBox(height: 16),
              _UsageRow(label: _tr('Groups'), used: 1, total: 20),
              _UsageRow(label: _tr('Members'), used: 22, total: 25),
              _UsageRow(
                label: _tr('Storage'),
                used: 0,
                total: 2,
                text: '0 B / 2.0 GB',
              ),
              _UsageRow(label: _tr('Meetings this month'), used: 0, total: 10),
            ],
          ),
        ),
      ],
    );
  }
}

class _UsageRow extends StatelessWidget {
  final String label;
  final int used;
  final int total;
  final String? text;

  const _UsageRow({
    required this.label,
    required this.used,
    required this.total,
    this.text,
  });

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                text ?? '$used / $total',
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: total == 0 ? 0 : used / total,
            color: teal,
            backgroundColor: colors.surfaceContainerHighest,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ),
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
