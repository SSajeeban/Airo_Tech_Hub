import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:invetory_system/admin/core/constants/app_colors.dart';
import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/features/dashboard/screens/dashboard_screen.dart';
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
    final meetingTime = DateTime(now.year, now.month, now.day, 10);
    final group = GroupModel(
      id: 'dashboard-group',
      name: 'Mathematics',
      code: 'MATH10',
      description: '',
      memberCount: 12,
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
        memberCount: 8,
        schedule: 'Tuesday',
        createdAt: now,
      ),
      GroupModel(
        id: 'dashboard-computing',
        name: 'Computing',
        code: 'COMP10',
        description: '',
        memberCount: 5,
        schedule: 'Wednesday',
        createdAt: now,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group, ...otherGroups]),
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
            find.byKey(const ValueKey('dashboard-meeting-item-card')),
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
      find.text('${DateFormat('h.mm a').format(meetingTime)} - 12.00 PM'),
      findsOneWidget,
    );
    expect(find.text('Join meet'), findsOneWidget);
    expect(find.text('Plan · Pro'), findsNothing);
    expect(find.textContaining('Member portal slug:'), findsNothing);
    expect(find.text('Grade 10'), findsOneWidget);
    expect(find.text('Algebra'), findsOneWidget);
    expect(find.text('12 members'), findsOneWidget);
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
    expect(find.text('8 members'), findsOneWidget);
    expect(find.text('5 members'), findsOneWidget);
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
    expect(find.text('10.00 AM - 12.00 PM'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('group subject text is white in dark mode', (tester) async {
    SharedPreferences.setMockInitialValues({});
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
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final subjectText = tester.widget<Text>(find.text('Algebra'));
    expect(subjectText.style?.color, ThemeData.dark().colorScheme.onSurface);
    expect(tester.takeException(), isNull);
  });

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
      scheduledTime: DateTime(now.year, now.month, now.day, 8),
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
    expect(find.text('8.00 AM - 12.30 PM'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin group actions and subject navigation', (tester) async {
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
              path: '/app/groups/new',
              builder: (context, state) =>
                  const Scaffold(body: Center(child: Text('New group form'))),
            ),
            GoRoute(
              path: '/app/groups/:groupId',
              builder: (context, state) => Scaffold(
                body: Center(
                  child: Text(
                    'Group details ${state.pathParameters['groupId']}',
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(DashboardScreen), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dashboard-add-group-card')));
    await tester.pumpAndSettle();
    expect(find.text('New group form'), findsOneWidget);

    router.go('/app');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(DashboardScreen), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dashboard-group-card-grp_01')));
    await tester.pumpAndSettle();
    expect(find.text('Group details grp_01'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('dashboard-group-subject-grp_01')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Group details grp_01'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
