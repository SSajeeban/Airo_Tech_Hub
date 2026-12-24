import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:invetory_system/admin/core/constants/app_colors.dart';
import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/core/constants/app_icons.dart';
import 'package:invetory_system/admin/features/dashboard/screens/dashboard_screen.dart';
import 'package:invetory_system/admin/features/groups/screens/group_actions_screen.dart';
import 'package:invetory_system/admin/features/groups/screens/group_class_schedule_screen.dart';
import 'package:invetory_system/admin/features/groups/screens/group_detail_screen.dart';
import 'package:invetory_system/admin/features/groups/screens/group_form_screen.dart';
import 'package:invetory_system/admin/features/groups/screens/group_meetings_screen.dart';
import 'package:invetory_system/admin/features/groups/screens/group_quiz_screen.dart';
import 'package:invetory_system/admin/features/groups/screens/groups_screen.dart';
import 'package:invetory_system/admin/features/library/screens/library_screen.dart';
import 'package:invetory_system/admin/features/groups/widgets/group_action_panel.dart';
import 'package:invetory_system/admin/features/groups/widgets/group_activity_navigation.dart';
import 'package:invetory_system/admin/models/app_models.dart';

void main() {
  testWidgets('admin home shows the notice, calendar, and todays meeting', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(329, 755);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final storage = await StorageService.init();
    final now = DateTime.now();
    final meetingTime = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    );
    final todayMeeting = MeetingModel(
      id: 'demo-today-meeting',
      title: 'Demo Maths Class',
      groupName: 'All Students',
      scheduledTime: meetingTime,
      durationMinutes: 120,
      meetingUrl: 'https://meet.jit.si/airo-demo-today-class',
      isLive: false,
    );
    final decemberMeeting = MeetingModel(
      id: 'demo-december-12-meeting',
      title: 'Demo Maths Class',
      groupName: 'All Students',
      scheduledTime: DateTime(now.year, 12, 12, 10),
      durationMinutes: 120,
      meetingUrl: 'https://meet.jit.si/airo-demo-december-12-class',
      isLive: false,
    );
    final group = GroupModel(
      id: 'dashboard-group',
      name: 'Mathematics',
      code: 'MATH10',
      description: '',
      memberCount: 42,
      schedule: 'Monday',
      createdAt: now,
      customFields: const {'grade': 'Grade 10', 'SUBJECT': 'Algebra'},
    );
    final otherGroups = [
      GroupModel(
        id: 'dashboard-science',
        name: 'Science',
        code: 'SCI10',
        description: '',
        memberCount: 68,
        schedule: 'Tuesday',
        createdAt: now,
      ),
      GroupModel(
        id: 'dashboard-computing',
        name: 'Computing',
        code: 'COMP10',
        description: '',
        memberCount: 35,
        schedule: 'Wednesday',
        createdAt: now,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group, ...otherGroups]),
          meetingsProvider.overrideWith(
            (ref) => [todayMeeting, decemberMeeting],
          ),
          membersProvider.overrideWith(
            (ref) => const [
              MemberModel(
                id: 'math-one',
                name: 'Math One',
                initial: 'M',
                email: '',
                phone: '',
                groupName: 'Mathematics',
                status: 'Active',
                groupId: 'dashboard-group',
              ),
              MemberModel(
                id: 'math-two',
                name: 'Math Two',
                initial: 'M',
                email: '',
                phone: '',
                groupName: 'Mathematics',
                status: 'Active',
                groupIds: ['dashboard-group'],
              ),
              MemberModel(
                id: 'science-one',
                name: 'Science One',
                initial: 'S',
                email: '',
                phone: '',
                groupName: 'Science',
                status: 'Active',
              ),
              MemberModel(
                id: 'computing-one',
                name: 'Computing One',
                initial: 'C',
                email: '',
                phone: '',
                groupName: 'Computing',
                status: 'Active',
                groupId: 'dashboard-computing',
              ),
            ],
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: DashboardScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notice board'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('dashboard-calendar-card')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Container>(
            find.byKey(const ValueKey('dashboard-notice-card')),
          )
          .decoration,
      isA<BoxDecoration>().having(
        (decoration) => decoration.border?.top.color,
        'border color',
        AppColors.lineLight,
      ),
    );
    expect(find.text("Today's meeting"), findsOneWidget);
    expect(
      tester
          .widget<Container>(
            find.byKey(const ValueKey('dashboard-today-meeting-card')),
          )
          .decoration,
      isA<BoxDecoration>().having(
        (decoration) => decoration.border?.top.color,
        'border color',
        AppColors.lineLight,
      ),
    );
    expect(
      tester
          .widget<Container>(
            find.byKey(
              const ValueKey('dashboard-meeting-item-card-demo-today-meeting'),
            ),
          )
          .decoration,
      isA<BoxDecoration>().having(
        (decoration) => decoration.border?.top.color,
        'meeting border color',
        AppColors.lineLight,
      ),
    );
    expect(find.text('Demo Maths Class'), findsOneWidget);
    expect(
      find.text(
        '${DateFormat('h.mm a').format(meetingTime)} - ${DateFormat('h.mm a').format(meetingTime.add(const Duration(minutes: 120)))}',
      ),
      findsOneWidget,
    );
    expect(find.text('Join meet'), findsOneWidget);
    expect(find.text('Plan · Pro'), findsNothing);
    expect(find.textContaining('Member portal slug:'), findsNothing);
    expect(find.text('Grade 10'), findsOneWidget);
    expect(find.text('Algebra'), findsOneWidget);
    expect(find.text('2 members'), findsOneWidget);
    final groupActionIcon = tester.widget<Icon>(
      find.byKey(const ValueKey('dashboard-group-action-icon-dashboard-group')),
    );
    expect(groupActionIcon.icon, Icons.add_circle_outline_rounded);
    expect(groupActionIcon.color, AppColors.accent);
    expect(groupActionIcon.size, 24);
    final groupImageButton = tester.widget<IconButton>(
      find.byKey(
        const ValueKey('dashboard-group-image-button-dashboard-group'),
      ),
    );
    expect(groupImageButton.onPressed, isNotNull);
    expect(find.text('Science'), findsOneWidget);
    expect(find.text('1 members'), findsNWidgets(2));
    expect(find.text('Add group'), findsOneWidget);
    final firstGroup = tester.getRect(
      find.byKey(const ValueKey('dashboard-group-card-dashboard-group')),
    );
    final secondGroup = tester.getRect(
      find.byKey(const ValueKey('dashboard-group-card-dashboard-science')),
    );
    final thirdGroup = tester.getRect(
      find.byKey(const ValueKey('dashboard-group-card-dashboard-computing')),
    );
    final addGroup = tester.getRect(
      find.byKey(const ValueKey('dashboard-add-group-card')),
    );
    final firstGroupHeader = tester.getRect(
      find.byKey(const ValueKey('dashboard-group-card-header-dashboard-group')),
    );
    expect(firstGroup.top, secondGroup.top);
    expect(thirdGroup.top, greaterThan(firstGroup.top));
    expect(addGroup.top, thirdGroup.top);
    expect(addGroup.left, greaterThan(thirdGroup.left));
    expect(firstGroupHeader.height / firstGroup.height, closeTo(0.5, 0.08));
    expect(firstGroup.height, lessThan(firstGroup.width / 1.05));
    expect(
      tester
          .getTopLeft(
            find.byKey(const ValueKey('dashboard-group-card-dashboard-group')),
          )
          .dy,
      greaterThan(tester.getTopLeft(find.text("Today's meeting")).dy),
    );
    final calendar = find.byKey(const ValueKey('dashboard-calendar-card'));
    expect(
      (tester.getCenter(find.text('Today')).dy -
              tester.getCenter(find.text('Weekly')).dy)
          .abs(),
      lessThan(18),
    );
    expect(tester.getSize(calendar).height, lessThan(170));

    final decemberClassDate = DateTime(now.year, 12, 12);
    DateTime weekStart(DateTime date) =>
        DateTime(date.year, date.month, date.day - date.weekday % 7);
    final weekOffset =
        weekStart(decemberClassDate).difference(weekStart(now)).inDays ~/ 7;
    final weekArrow = weekOffset < 0 ? Icons.chevron_left : Icons.chevron_right;
    for (var week = 0; week < weekOffset.abs(); week++) {
      await tester.tap(find.byIcon(weekArrow).first);
      await tester.pumpAndSettle();
    }

    expect(
      find.byKey(
        ValueKey(
          'dashboard-calendar-event-indicator-${decemberClassDate.year}-${decemberClassDate.month}-${decemberClassDate.day}',
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();
    expect(find.text('Demo Maths Class'), findsOneWidget);
    expect(find.text("Today's meeting"), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('dashboard-meeting-item-card-demo-today-meeting'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('group subject text is white in dark mode', (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'airotech_theme': 'dark'});
    final storage = await StorageService.init();
    final group = GroupModel(
      id: 'dark-dashboard-group',
      name: 'Mathematics',
      code: 'MATH10',
      description: '',
      memberCount: 12,
      schedule: 'Monday',
      createdAt: DateTime.now(),
      customFields: const {'Subject': 'Algebra'},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group]),
          membersProvider.overrideWith((ref) => const []),
          meetingsProvider.overrideWith((ref) => const []),
          noticesProvider.overrideWith(
            (ref) => [
              NoticeModel(
                id: 'dark-mode-notice',
                title: 'Pinned notice',
                titleTa: '',
                content: '',
                contentTa: '',
                isPinned: true,
                publishedAt: DateTime.now(),
                author: 'Admin',
              ),
            ],
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final groupCardFinder = find.byKey(
      ValueKey('dashboard-group-card-${group.id}'),
    );
    expect(groupCardFinder, findsOneWidget);
    await tester.ensureVisible(groupCardFinder);
    await tester.pumpAndSettle();
    final subjectFinder = find.byWidgetPredicate(
      (widget) => widget is Text && widget.data == 'Algebra',
    );
    final subjectText = tester.widget<Text>(subjectFinder);
    expect(subjectText.style?.color, ThemeData.dark().colorScheme.onSurface);
    final pinIcon = tester.widget<Icon>(find.byIcon(Icons.push_pin));
    expect(pinIcon.color, Colors.white);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin home shows active meetings and hides finished ones', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final now = DateTime.now();
    final demoMeeting = MeetingModel(
      id: 'demo-today-meeting',
      title: 'Demo Maths Class',
      groupName: 'All Students',
      scheduledTime: now,
      durationMinutes: 120,
      meetingUrl: 'https://meet.jit.si/demo',
      isLive: false,
    );
    final scheduledMeeting = MeetingModel(
      id: 'group-scheduled-tamil',
      title: 'tamil',
      groupName: 'Tamil group',
      scheduledTime: now,
      durationMinutes: 60,
      meetingUrl: 'https://meet.jit.si/tamil',
      isLive: false,
    );
    final finishedMeeting = MeetingModel(
      id: 'finished-class',
      title: 'Finished class',
      groupName: 'Tamil group',
      scheduledTime: DateTime(now.year, now.month, now.day),
      durationMinutes: 0,
      meetingUrl: 'https://meet.jit.si/finished',
      isLive: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          meetingsProvider.overrideWith(
            (ref) => [demoMeeting, scheduledMeeting, finishedMeeting],
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: DashboardScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('tamil'), findsOneWidget);
    expect(find.text('Demo Maths Class'), findsOneWidget);
    expect(find.text('Finished class'), findsNothing);
    expect(
      find.byKey(
        const ValueKey('dashboard-meeting-item-card-demo-today-meeting'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('dashboard-meeting-item-card-group-scheduled-tamil'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin home keeps a past scheduled meeting for today', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final now = DateTime.now();
    final meeting = MeetingModel(
      id: 'past-today-meeting',
      title: 'Tamil',
      groupName: 'Advanced Mathematics Cohort 2026',
      scheduledTime: DateTime(now.year, now.month, now.day, 0, 15),
      durationMinutes: 60,
      meetingUrl: 'https://meet.jit.si/tamil',
      isLive: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          meetingsProvider.overrideWith((ref) => [meeting]),
        ],
        child: const MaterialApp(home: Scaffold(body: DashboardScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tamil'), findsOneWidget);
    expect(find.text("Today's meeting"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin home removes a meeting when its duration ends', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final now = DateTime.now();
    final meeting = MeetingModel(
      id: 'short-meeting',
      title: 'Short class',
      groupName: 'General',
      scheduledTime: now,
      durationMinutes: 1,
      meetingUrl: 'https://meet.jit.si/short',
      isLive: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          meetingsProvider.overrideWith((ref) => [meeting]),
        ],
        child: const MaterialApp(home: Scaffold(body: DashboardScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Short class'), findsOneWidget);

    await tester.pump(const Duration(minutes: 1, seconds: 1));

    expect(find.text('Short class'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('create group sheet uses dark surfaces in dark mode', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'airotech_theme': 'dark'});
    tester.view.physicalSize = const Size(329, 755);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final storage = await StorageService.init();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => []),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final addGroupCard = find.byKey(const ValueKey('dashboard-add-group-card'));
    await tester.ensureVisible(addGroupCard);
    await tester.tap(addGroupCard);
    await tester.pumpAndSettle();

    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
      AppColors.cardDark,
    );
    final nameField = find.byKey(const ValueKey('dashboard-create-group-name'));
    final nameInput = tester.widget<InputDecorator>(
      find.descendant(of: nameField, matching: find.byType(InputDecorator)),
    );
    expect(nameInput.decoration.fillColor, AppColors.surfaceDark);
    expect(
      tester.widget<Text>(find.text('Create group')).style?.color,
      AppColors.headingDark,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('group list uses actual member count instead of stored count', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final group = GroupModel(
      id: 'grp_01',
      name: 'Advanced Mathematics Cohort 2026',
      code: 'MATH10',
      description: '',
      memberCount: 42,
      schedule: 'Monday',
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group]),
        ],
        child: const MaterialApp(home: Scaffold(body: GroupsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 Members'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dashboard group menu edits custom fields and confirms deletion',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final storage = await StorageService.init();
      final group = GroupModel(
        id: 'menu-group',
        name: 'Algebra',
        code: 'ALG10',
        description: '',
        memberCount: 4,
        schedule: 'Monday',
        createdAt: DateTime.now(),
        customFields: const {'Grade': 'Grade 10', 'Subject': 'Maths'},
      );
      final router = GoRouter(
        initialLocation: '/app',
        routes: [
          GoRoute(
            path: '/app',
            builder: (context, state) =>
                const Scaffold(body: DashboardScreen()),
          ),
          GoRoute(
            path: '/app/groups/edit',
            builder: (context, state) => Scaffold(
              body: GroupFormScreen(group: state.extra as GroupModel),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageServiceProvider.overrideWithValue(storage),
            groupsProvider.overrideWith((ref) => [group]),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      final menu = find.byKey(
        const ValueKey('dashboard-group-menu-menu-group'),
      );
      await tester.ensureVisible(menu);
      final menuRect = tester.getRect(menu);
      final imageButton = tester.getRect(
        find.byKey(const ValueKey('dashboard-group-image-button-menu-group')),
      );
      expect(menuRect.top, lessThan(imageButton.top));
      expect(menuRect.right, lessThan(imageButton.left));

      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Groups / Edit'), findsOneWidget);
      expect(find.text('Custom fields'), findsOneWidget);
      final customFieldValues = tester
          .widgetList<TextField>(find.byType(TextField))
          .map((field) => field.controller?.text)
          .toList();
      expect(
        customFieldValues,
        containsAll(['Grade', 'Grade 10', 'Subject', 'Maths']),
      );

      router.pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete group?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('dashboard-group-card-menu-group')),
        findsNothing,
      );
    },
  );

  testWidgets('meeting card shows subject, grade, and time range', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final now = DateTime.now();
    final group = GroupModel(
      id: 'arts-group',
      name: 'Arts Group',
      code: 'ART11',
      description: '',
      memberCount: 12,
      schedule: 'Monday',
      createdAt: now,
      customFields: const {'Subject': 'Arts', 'Grade': 'Grade 11'},
    );
    final meeting = MeetingModel(
      id: 'arts-lesson',
      title: 'Lesson',
      groupName: group.name,
      scheduledTime: now,
      durationMinutes: 270,
      meetingUrl: 'https://meet.jit.si/arts-lesson',
      isLive: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group]),
          meetingsProvider.overrideWith((ref) => [meeting]),
        ],
        child: const MaterialApp(home: Scaffold(body: DashboardScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Arts - Grade 11'), findsOneWidget);
    expect(
      find.text(
        '${DateFormat('h.mm a').format(now)} - ${DateFormat('h.mm a').format(now.add(const Duration(minutes: 270)))}',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin group actions use dark surfaces in dark mode', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final group = GroupModel(
      id: 'dark-group-actions',
      name: 'Mathematics',
      code: 'MATH10',
      description: '',
      memberCount: 0,
      schedule: 'Monday',
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group]),
          membersProvider.overrideWith(
            (ref) => [
              MemberModel(
                id: 'dark-group-member',
                name: 'Dark Mode Member',
                initial: 'D',
                email: '',
                phone: '+94 77 000 0000',
                groupName: group.name,
                status: 'Active',
                groupId: group.id,
              ),
            ],
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.dark().copyWith(
            scaffoldBackgroundColor: AppColors.bgDark,
          ),
          home: const Scaffold(
            body: GroupActionsScreen(groupId: 'dark-group-actions'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final background = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('group-actions-background')),
    );
    final actionTile = tester.widget<Material>(
      find.byKey(const ValueKey('group-action-tile-uploadFile')),
    );
    final actionLabel = tester.widget<Text>(find.text('Upload file'));

    expect(background.color, AppColors.bgDark);
    expect(actionTile.color, AppColors.surfaceDark);
    expect(actionLabel.style?.color, ThemeData.dark().colorScheme.onSurface);
    final expectedIcons = {
      'uploadFile': Icons.folder_outlined,
      'addMembers': Icons.person_add_alt_1_outlined,
      'createQuiz': Icons.quiz_outlined,
      'scheduleMeeting': Icons.video_call_outlined,
      'classSchedule': Icons.schedule_outlined,
    };
    for (final entry in expectedIcons.entries) {
      final tile = find.byKey(ValueKey('group-action-tile-${entry.key}'));
      final leadingIcon = tester.widget<Icon>(
        find.descendant(of: tile, matching: find.byType(Icon)).first,
      );
      expect(leadingIcon.icon, entry.value);
    }
    await tester.tap(find.text('Add members'));
    await tester.pumpAndSettle();
    final memberCard = find.byKey(
      const ValueKey('group-member-card-dark-group-member'),
    );
    await tester.ensureVisible(memberCard);
    for (final tooltip in ['View details', 'Edit', 'Remove']) {
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byTooltip(tooltip),
          matching: find.byType(Icon),
        ),
      );
      expect(
        icon.color,
        tooltip == 'Remove' ? AppColors.danger : Colors.white,
      );
    }
    expect(find.byType(ExpansionTile), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('group action detail bars use dark colors in dark mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: GroupActionPanel(
            icon: Icons.person_add_alt_1_outlined,
            label: 'Add members',
            toggleTooltip: 'Show or hide details',
            child: const Text('Panel content'),
          ),
        ),
      ),
    );

    final panel = tester.widget<Material>(
      find.byKey(const ValueKey('group-action-panel-surface-Add members')),
    );
    final label = tester.widget<Text>(find.text('Add members'));
    final panelIcon = tester.widget<Icon>(
      find
          .descendant(
            of: find.byKey(
              const ValueKey('group-action-panel-surface-Add members'),
            ),
            matching: find.byType(Icon),
          )
          .first,
    );

    expect(panel.color, AppColors.surfaceDark);
    expect(label.style?.color, AppColors.inkDark);
    expect(panelIcon.icon, Icons.person_add_alt_1_outlined);
  });

  testWidgets('group activity navigation preserves the action order', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupActivityNavigation(
            groupId: 'group-1',
            currentAction: GroupActivityAction.classSchedule,
            currentContent: const SizedBox(
              key: ValueKey('active-group-action-content'),
              height: 40,
              child: Text('Class Schedule content'),
            ),
          ),
        ),
      ),
    );

    final expectedIcons = {
      'Upload file': Icons.folder_outlined,
      'Schedule Meeting': Icons.video_call_outlined,
      'Create Quiz': Icons.quiz_outlined,
      'Add members': Icons.person_add_alt_1_outlined,
    };
    for (final entry in expectedIcons.entries) {
      final tileFinder = find.byKey(ValueKey('group-action-tile-${entry.key}'));
      final tile = tester.widget<Material>(tileFinder);
      expect(tile.color, const Color(0xFFF1F5F9));
      expect(
        tile.shape,
        isA<RoundedRectangleBorder>().having(
          (shape) => shape.side.color,
          'border color',
          const Color(0xFFE2E8F0),
        ),
      );
      final icons = find.descendant(
        of: tileFinder,
        matching: find.byType(Icon),
      );
      expect(tester.widget<Icon>(icons.first).icon, entry.value);
      expect(tester.widget<Icon>(icons.last).icon, Icons.chevron_right_rounded);
    }

    final uploadTileTop = tester
        .getTopLeft(find.byKey(const ValueKey('group-action-tile-Upload file')))
        .dy;
    final activeContentTop = tester
        .getTopLeft(find.byKey(const ValueKey('active-group-action-content')))
        .dy;
    final quizTileTop = tester
        .getTopLeft(find.byKey(const ValueKey('group-action-tile-Create Quiz')))
        .dy;
    final meetingTileTop = tester
        .getTopLeft(
          find.byKey(const ValueKey('group-action-tile-Schedule Meeting')),
        )
        .dy;
    final addMemberTileTop = tester
        .getTopLeft(find.byKey(const ValueKey('group-action-tile-Add members')))
        .dy;
    expect(uploadTileTop, lessThan(activeContentTop));
    expect(activeContentTop, lessThan(meetingTileTop));
    expect(meetingTileTop, lessThan(quizTileTop));
    expect(quizTileTop, lessThan(addMemberTileTop));
  });

  testWidgets('embedded activity navigation omits hidden action spacing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupActivityNavigation(
            groupId: 'group-1',
            currentAction: GroupActivityAction.addMembers,
            showOtherActions: false,
            currentContent: const SizedBox(
              key: ValueKey('embedded-group-action-content'),
              height: 40,
            ),
          ),
        ),
      ),
    );

    expect(
      tester
          .getSize(find.byKey(const ValueKey('embedded-group-action-content')))
          .height,
      40,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('class schedule can be created from its screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final group = GroupModel(
      id: 'schedule-group',
      name: 'Mathematics',
      code: 'MATH10',
      description: '',
      memberCount: 0,
      schedule: 'Flexible',
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group]),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: GroupClassScheduleScreen(groupId: 'schedule-group'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final createButton = find.byKey(const ValueKey('class-schedule-empty-add'));
    expect(find.text('No classes scheduled yet'), findsOneWidget);
    expect(find.text('Schedule class'), findsOneWidget);
    await tester.ensureVisible(createButton);
    await tester.tap(createButton);
    await tester.pumpAndSettle();

    final titleField = find.byKey(const ValueKey('class-schedule-title'));
    final dateButton = find.byKey(const ValueKey('class-schedule-date'));
    final timeButton = find.byKey(const ValueKey('class-schedule-time'));
    expect(titleField, findsOneWidget);
    expect(dateButton, findsOneWidget);
    expect(timeButton, findsOneWidget);
    await tester.enterText(titleField, 'Algebra Revision');
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    expect(find.byType(CalendarDatePicker), findsOneWidget);
    Navigator.of(tester.element(find.byType(CalendarDatePicker))).pop();
    await tester.pumpAndSettle();
    await tester.tap(timeButton);
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    Navigator.of(tester.element(find.byType(TimePickerDialog))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(GroupClassScheduleScreen)),
    );
    final savedClasses = container.read(groupScheduledClassesProvider);
    expect(savedClasses, hasLength(1));
    expect(savedClasses.single.title, 'Algebra Revision');
    expect(savedClasses.single.groupId, 'schedule-group');
    expect(
      DateTime.tryParse(savedClasses.single.scheduledAt.toIso8601String()),
      isNotNull,
    );
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('class-schedule-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('class-schedule-title')),
      'Geometry Practice',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      container.read(groupScheduledClassesProvider).map((item) => item.title),
      containsAll(['Algebra Revision', 'Geometry Practice']),
    );
    expect(storage.getGroupClasses(), hasLength(2));

    final geometry = container
        .read(groupScheduledClassesProvider)
        .singleWhere((item) => item.title == 'Geometry Practice');
    final geometryMenu = find.byKey(
      ValueKey('class-schedule-menu-${geometry.id}'),
    );
    await tester.ensureVisible(geometryMenu);
    await tester.tap(geometryMenu);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final editTitle = find.byKey(const ValueKey('class-schedule-title'));
    expect(
      tester.widget<TextFormField>(editTitle).controller?.text,
      'Geometry Practice',
    );
    await tester.enterText(editTitle, 'Geometry Review');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      container.read(groupScheduledClassesProvider).map((item) => item.title),
      contains('Geometry Review'),
    );

    final updatedGeometry = container
        .read(groupScheduledClassesProvider)
        .singleWhere((item) => item.title == 'Geometry Review');
    expect(updatedGeometry.id, geometry.id);
    expect(
      storage.getGroupClasses().map((item) => item.title),
      contains('Geometry Review'),
    );
    await tester.tap(
      find.byKey(ValueKey('class-schedule-menu-${updatedGeometry.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete class schedule?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(
      container.read(groupScheduledClassesProvider).map((item) => item.title),
      ['Algebra Revision'],
    );
    expect(storage.getGroupClasses(), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy class schedule card supports edit and delete', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    const groupId = 'legacy-schedule-group';
    const initialSchedule = 'Tues & Thurs 5:30 PM';
    final group = GroupModel(
      id: groupId,
      name: 'Advanced Mathematics Cohort 2026',
      code: 'MATH26',
      description: '',
      memberCount: 0,
      schedule: initialSchedule,
      createdAt: DateTime.now(),
    );
    GroupModel? persistedGroup;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group]),
          saveGroupProvider.overrideWithValue((updated) async {
            persistedGroup = updated;
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(body: GroupClassScheduleScreen(groupId: groupId)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final menu = find.byKey(
      const ValueKey('class-schedule-menu-legacy-$groupId'),
    );
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final scheduleField = find.byKey(
      const ValueKey('legacy-class-schedule-value'),
    );
    expect(
      tester.widget<TextFormField>(scheduleField).controller?.text,
      initialSchedule,
    );
    await tester.enterText(scheduleField, 'Mon & Wed 6:00 PM');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(GroupClassScheduleScreen)),
    );
    expect(container.read(groupsProvider).single.schedule, 'Mon & Wed 6:00 PM');
    expect(persistedGroup?.schedule, 'Mon & Wed 6:00 PM');

    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete class schedule?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(container.read(groupsProvider).single.schedule, 'Flexible');
    expect(persistedGroup?.schedule, 'Flexible');
    expect(find.text('No classes scheduled yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('library upload toolbar uses dark surfaces in dark mode', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final storage = await StorageService.init();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(body: LibraryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toolbarFinder = find.byKey(const ValueKey('library-upload-toolbar'));
    final toolbar = tester.widget<Material>(toolbarFinder);
    final uploadLabel = tester.widget<Text>(
      find.descendant(of: toolbarFinder, matching: find.text('Upload file')),
    );
    final viewToggle = tester.widget<ToggleButtons>(
      find.byType(ToggleButtons).first,
    );
    final uploadButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('library-upload-file')),
    );

    expect(toolbar.color, AppColors.surfaceDark);
    expect(uploadLabel.style?.color, AppColors.inkDark);
    expect(viewToggle.fillColor, AppColors.cardDark);
    expect(uploadButton.style?.foregroundColor?.resolve({}), Colors.white);

    final firstFile = find.byKey(const ValueKey('library-item-lib_01'));
    await tester.ensureVisible(firstFile);
    await tester.tap(firstFile);
    await tester.pumpAndSettle();
    final allocateIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byTooltip('Allocate').first,
        matching: find.byType(Icon),
      ),
    );
    expect(allocateIcon.color, Colors.white);
    for (final tooltip in ['Download', 'Copy link', 'Preview', 'Delete']) {
      final actionIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byTooltip(tooltip),
          matching: find.byType(Icon),
        ),
      );
      expect(actionIcon.color, Colors.white);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin group activities open inline on the activities page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(329, 755);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final preferences = await SharedPreferences.getInstance();
    final storage = StorageService(preferences);
    final router = GoRouter(
      initialLocation: '/app',
      routes: [
        ShellRoute(
          builder: (context, state, child) => Scaffold(body: child),
          routes: [
            GoRoute(
              path: '/app',
              builder: (context, state) => const DashboardScreen(),
            ),
            GoRoute(
              path: '/app/members',
              builder: (context, state) => const Scaffold(
                body: Center(child: Text('Members directory')),
              ),
            ),
            GoRoute(
              path: '/app/groups/:groupId',
              builder: (context, state) =>
                  GroupActionsScreen(groupId: state.pathParameters['groupId']!),
              routes: [
                GoRoute(
                  path: 'manage',
                  builder: (context, state) => GroupDetailScreen(
                    groupId: state.pathParameters['groupId']!,
                  ),
                ),
                GoRoute(
                  path: 'quizzes',
                  builder: (context, state) => GroupQuizScreen(
                    groupId: state.pathParameters['groupId']!,
                  ),
                ),
                GoRoute(
                  path: 'meetings',
                  builder: (context, state) => GroupMeetingsScreen(
                    groupId: state.pathParameters['groupId']!,
                  ),
                ),
                GoRoute(
                  path: 'schedule',
                  builder: (context, state) => GroupClassScheduleScreen(
                    groupId: state.pathParameters['groupId']!,
                  ),
                ),
              ],
            ),
            GoRoute(
              path: '/app/library',
              builder: (context, state) => LibraryScreen(
                returnToGroupActionsOnClose:
                    state.extra == LibraryScreen.groupActionsSource,
                groupId: state.uri.queryParameters['groupId'],
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    void expectGroupActivitiesPage() {
      expect(find.byType(GroupActionsScreen), findsOneWidget);
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith(
            (ref) => [
              GroupModel(
                id: 'grp_01',
                name: 'Maths class',
                code: 'MATH10',
                description: '',
                memberCount: 0,
                schedule: 'Monday',
                createdAt: DateTime.now(),
                customFields: const {'SUBJECT': 'Algebra', 'grade': 'Grade 10'},
              ),
            ],
          ),
          membersProvider.overrideWith(
            (ref) => [
              const MemberModel(
                id: 'group-member-kavindu',
                name: 'Kavindu Perera',
                initial: 'K',
                email: 'kavindu@example.com',
                phone: '+94 77 123 4567',
                groupName: 'Maths class',
                groupId: 'grp_01',
                status: 'Active',
              ),
              const MemberModel(
                id: 'group-member-tharushi',
                name: 'Tharushi Silva',
                initial: 'T',
                email: 'tharushi@example.com',
                phone: '+94 71 987 6543',
                groupName: 'Maths class',
                groupId: 'grp_01',
                status: 'Active',
              ),
            ],
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(DashboardScreen), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dashboard-add-group-card')));
    await tester.pumpAndSettle();
    expect(find.text('Create group'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('dashboard-create-group-close')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('dashboard-create-group-name')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('dashboard-create-group-grade')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('dashboard-create-group-description')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('dashboard-create-group-name')),
      'Robotics Lab',
    );
    await tester.enterText(
      find.byKey(const ValueKey('dashboard-create-group-grade')),
      'Grade 8',
    );
    await tester.enterText(
      find.byKey(const ValueKey('dashboard-create-group-description')),
      'Weekly robotics practice',
    );
    await tester.tap(
      find.byKey(const ValueKey('dashboard-create-group-submit')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Robotics Lab'), findsOneWidget);
    expect(find.text('Grade 8'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('dashboard-add-group-card')),
      findsOneWidget,
    );
    final groups = ProviderScope.containerOf(
      tester.element(find.text('Robotics Lab')),
      listen: false,
    ).read(groupsProvider);
    final createdGroup = groups.singleWhere(
      (group) => group.name == 'Robotics Lab',
    );
    expect(createdGroup.description, 'Weekly robotics practice');
    expect(createdGroup.customFields['Grade'], 'Grade 8');

    router.go('/app');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(DashboardScreen), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dashboard-group-card-grp_01')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('group-activities-summary')),
      findsOneWidget,
    );
    expect(find.text('Algebra'), findsOneWidget);
    expect(find.text('Grade: Grade 10'), findsOneWidget);
    expect(find.text('Maths class'), findsNothing);
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    expect(find.text('Upload file'), findsOneWidget);
    expect(find.text('Add members'), findsOneWidget);
    expect(find.text('Create Quiz'), findsOneWidget);
    expect(find.text('Schedule Meeting'), findsOneWidget);
    expect(find.text('Class Schedule'), findsOneWidget);
    expect(find.text('Join link'), findsNothing);
    expect(find.byType(ExpansionTile), findsNothing);

    await tester.tap(find.text('Class Schedule'));
    await tester.pumpAndSettle();
    expectGroupActivitiesPage();
    expect(find.byType(GroupClassScheduleScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('group-class-schedule-card')),
      findsOneWidget,
    );
    expect(find.text('Monday'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Class Schedule')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GroupClassScheduleScreen), findsOneWidget);
    expect(find.text('Class schedule management'), findsNothing);
    expect(
      find.byKey(const ValueKey('group-class-schedule-card')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Class Schedule')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Class schedule management'), findsOneWidget);

    router.go('/app/groups/grp_01');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add members'));
    await tester.tap(find.text('Add members'));
    await tester.pumpAndSettle();
    expectGroupActivitiesPage();
    expect(find.byType(GroupDetailScreen), findsOneWidget);
    expect(find.text('Delete group'), findsNothing);
    expect(find.text('Join link'), findsOneWidget);
    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Add member'), findsOneWidget);
    expect(find.text('Manage members'), findsNothing);
    await tester.ensureVisible(
      find.byKey(const ValueKey('group-members-heading')),
    );
    expect(find.text('Kavindu Perera'), findsOneWidget);
    expect(find.text('+94 77 123 4567'), findsOneWidget);
    expect(find.text('Tharushi Silva'), findsOneWidget);
    expect(find.text('+94 71 987 6543'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('group-member-card-group-member-kavindu')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('group-member-card-group-member-tharushi')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.visibility_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.edit_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.delete_forever_outlined), findsNWidgets(2));

    await tester.ensureVisible(
      find.byKey(const ValueKey('group-action-panel-surface-Add members')),
    );
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Add members')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GroupDetailScreen), findsOneWidget);
    expect(find.text('Waiting for approval'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Add members')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Waiting for approval'), findsOneWidget);

    router.go('/app/groups/grp_01');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Quiz'));
    await tester.pumpAndSettle();
    expectGroupActivitiesPage();
    expect(find.byType(GroupQuizScreen), findsOneWidget);
    expect(find.text('Quiz management'), findsOneWidget);
    expect(find.text('Manage quizzes'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Create Quiz')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GroupQuizScreen), findsOneWidget);
    expect(find.text('Quiz management'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Create Quiz')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Quiz management'), findsOneWidget);

    router.go('/app/groups/grp_01');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Schedule Meeting'));
    await tester.pumpAndSettle();
    expectGroupActivitiesPage();
    expect(find.byType(GroupMeetingsScreen), findsOneWidget);
    expect(find.text('Meeting management'), findsOneWidget);
    expect(find.text('Manage meetings'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Schedule Meeting')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GroupMeetingsScreen), findsOneWidget);
    expect(find.text('Meeting management'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Schedule Meeting')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Meeting management'), findsOneWidget);

    router.go('/app');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(DashboardScreen), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dashboard-group-card-grp_01')));
    await tester.pumpAndSettle();
    final originalFilePicker = FilePickerPlatform.instance;
    final filePicker = _MockFilePickerPlatform();
    FilePickerPlatform.instance = filePicker;
    addTearDown(() => FilePickerPlatform.instance = originalFilePicker);
    await tester.tap(find.text('Upload file'));
    await tester.pumpAndSettle();
    expectGroupActivitiesPage();
    expect(find.byType(LibraryScreen), findsOneWidget);
    final uploadToolbarBottom = tester
        .getBottomLeft(find.byKey(const ValueKey('library-upload-toolbar')))
        .dy;
    final classScheduleTop = tester
        .getTopLeft(
          find.byKey(const ValueKey('group-action-tile-classSchedule')),
        )
        .dy;
    expect(classScheduleTop - uploadToolbarBottom, greaterThanOrEqualTo(12));
    expect(find.text('Open file manager'), findsNothing);
    expect(find.text('From'), findsOneWidget);
    expect(find.text('To'), findsOneWidget);
    final uploadToolbarFinder = find.byKey(
      const ValueKey('library-upload-toolbar'),
    );
    final uploadToolbar = tester.widget<Material>(uploadToolbarFinder);
    final uploadToolbarIcon = tester.widget<Icon>(
      find
          .descendant(of: uploadToolbarFinder, matching: find.byType(Icon))
          .first,
    );
    expect(uploadToolbar.color, const Color(0xFFF1F5F9));
    expect(uploadToolbarIcon.icon, Icons.folder_outlined);
    final descriptionFinder = find.byKey(const ValueKey('library-description'));
    final descriptionField = tester.widget<TextField>(descriptionFinder);
    final descriptionTheme = Theme.of(tester.element(descriptionFinder));
    expect(
      descriptionField.decoration?.fillColor,
      descriptionTheme.colorScheme.surface,
    );
    expect(
      descriptionField.decoration?.enabledBorder,
      isA<OutlineInputBorder>().having(
        (border) => border.borderRadius,
        'border radius',
        BorderRadius.circular(16),
      ),
    );
    expect(find.byKey(const ValueKey('library-upload-file')), findsOneWidget);
    expect(find.byTooltip('New folder'), findsOneWidget);
    expect(find.text('Upload file'), findsNWidgets(2));
    expect(find.text('AI Prompt Engineering Cheat Sheet.pdf'), findsOneWidget);
    expect(find.byKey(const ValueKey('library-item-lib_01')), findsOneWidget);
    expect(find.text('Add members'), findsOneWidget);
    expect(find.text('Create Quiz'), findsOneWidget);
    expect(find.text('Schedule Meeting'), findsOneWidget);
    expect(find.text('Class Schedule'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: uploadToolbarFinder,
        matching: find.text('Upload file'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('library-description')), findsNothing);
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(find.text('AI Prompt Engineering Cheat Sheet.pdf'), findsNothing);
    expect(find.byKey(const ValueKey('library-item-lib_01')), findsNothing);
    expect(find.text('Class Schedule'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: uploadToolbarFinder,
        matching: find.text('Upload file'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('library-description')), findsOneWidget);
    expect(find.text('AI Prompt Engineering Cheat Sheet.pdf'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('library-description')),
      'Revision notes',
    );
    await tester.tap(find.byKey(const ValueKey('library-upload-file')));
    await tester.pumpAndSettle();
    expect(filePicker.pickFileCalls, 1);
    await tester.enterText(
      find.byKey(const ValueKey('library-upload-filename')),
      'Revision.pdf',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    final uploadedItem = ProviderScope.containerOf(
      tester.element(find.byType(LibraryScreen)),
      listen: false,
    ).read(libraryItemsProvider).first;
    expect(uploadedItem.title, 'Revision.pdf');
    expect(uploadedItem.fileType, 'PDF');
    expect(uploadedItem.size, '2.0 KB');
    expect(uploadedItem.url, endsWith('Revision.pdf'));
    expect(uploadedItem.description, 'Revision notes');

    var viewMode = tester.widget<ToggleButtons>(find.byType(ToggleButtons));
    expect(viewMode.isSelected, [false, true]);
    await tester.tap(find.byIcon(AppIcons.grid));
    await tester.pumpAndSettle();
    viewMode = tester.widget<ToggleButtons>(find.byType(ToggleButtons));
    expect(viewMode.isSelected, [true, false]);

    await tester.ensureVisible(find.text('Class Schedule'));
    await tester.tap(find.text('Class Schedule'));
    await tester.pumpAndSettle();
    expectGroupActivitiesPage();
    expect(find.byType(GroupClassScheduleScreen), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Class Schedule')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GroupClassScheduleScreen), findsOneWidget);
    expectGroupActivitiesPage();
    expect(find.text('Class schedule management'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('group-action-panel-surface-Class Schedule')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Class schedule management'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}

class _MockFilePickerPlatform extends FilePickerPlatform {
  int pickFileCalls = 0;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus status)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    pickFileCalls++;
    return _MockPlatformFile();
  }
}

base class _MockPlatformFile extends PlatformFile {
  @override
  String get name => 'Revision.pdf';

  @override
  Uri get uri => Uri.parse('file:///C:/Users/test/Revision.pdf');

  @override
  int? lengthSync() => 2048;

  @override
  Future<int?> length() async => 2048;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
