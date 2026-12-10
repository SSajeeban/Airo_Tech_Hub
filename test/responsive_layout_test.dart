import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:invetory_system/admin/core/constants/app_colors.dart';
import 'package:invetory_system/admin/core/constants/app_icons.dart';
import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/features/groups/screens/group_actions_screen.dart';
import 'package:invetory_system/admin/features/shell/main_shell.dart';
import 'package:invetory_system/admin/models/app_models.dart';
import 'package:invetory_system/attendance_screen.dart';
import 'package:invetory_system/home_shell.dart';
import 'package:invetory_system/mock_data.dart';
import 'package:invetory_system/phone_sign_in_screen.dart';
import 'package:invetory_system/portal_screen.dart';
import 'package:invetory_system/timetable_board.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _viewports = [
  Size(320, 568),
  Size(360, 800),
  Size(393, 851),
  Size(430, 932),
  Size(768, 1024),
  Size(568, 320),
];

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
}

void main() {
  testWidgets('portal layout fits common phone, tablet, and landscape sizes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in _viewports) {
      _setViewport(tester, size);
      await tester.pumpWidget(
        const MaterialApp(home: PortalScreen(memberPage: Placeholder())),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'Viewport: $size');
    }
  });

  testWidgets(
    'phone sign-in layout fits common phone, tablet, and landscape sizes',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final size in _viewports) {
        _setViewport(tester, size);
        await tester.pumpWidget(const MaterialApp(home: PhoneSignInScreen()));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'Viewport: $size');
      }
    },
  );

  testWidgets(
    'attendance layout fits common phone, tablet, and landscape sizes',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final size in _viewports) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          const MaterialApp(
            home: AttendanceScreen(groupName: 'Responsive test group'),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'Viewport: $size');
      }
    },
  );

  testWidgets(
    'timetable layout fits common phone, tablet, and landscape sizes',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final size in _viewports) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TimetableBoard(
                  group: MockDb.groups.first,
                  member: MockDb.members.first,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'Viewport: $size');
      }
    },
  );

  testWidgets('admin navigation and toolbar fit common viewport sizes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final storage = StorageService(preferences);
    final router = GoRouter(
      initialLocation: '/app',
      routes: [
        ShellRoute(
          builder: (context, state, child) => MainShell(child: child),
          routes: [
            GoRoute(
              path: '/app',
              builder: (context, state) =>
                  const Scaffold(body: Center(child: Text('Admin content'))),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in _viewports) {
      _setViewport(tester, size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageServiceProvider.overrideWithValue(storage)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'Viewport: $size');
      if (size.width == 393) {
        final navigationBar = tester.widget<BottomNavigationBar>(
          find.byType(BottomNavigationBar),
        );
        expect(navigationBar.items.map((item) => item.label).toList(), [
          'Home',
          'Chat',
          'Meetings',
          'Members',
          'More',
        ]);
        expect(
          tester.getCenter(find.byTooltip('Notifications')).dx,
          lessThan(tester.getCenter(find.text('EN')).dx),
        );
        expect(
          tester.getCenter(find.text('EN')).dx,
          lessThan(tester.getCenter(find.byTooltip('Dark theme')).dx),
        );
        expect(
          tester.getCenter(find.byTooltip('Dark theme')).dx,
          lessThan(tester.getCenter(find.byTooltip('Profile menu')).dx),
        );
      }
    }

    _setViewport(tester, const Size(320, 568));
    await tester.pumpAndSettle();
    final narrowNavigationBar = tester.widget<BottomNavigationBar>(
      find.byType(BottomNavigationBar),
    );
    expect(narrowNavigationBar.showSelectedLabels, isTrue);
    expect(narrowNavigationBar.showUnselectedLabels, isTrue);
    for (final label in ['Home', 'Chat', 'Meetings', 'Members', 'More']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('EN'), findsOneWidget);
    expect(find.text('த'), findsOneWidget);
    expect(find.text('සි'), findsOneWidget);
    expect(find.byTooltip('Dark theme'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert).last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Groups'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Notices'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Payments'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Recording'), findsOneWidget);
    expect(find.text('Library'), findsNothing);
    expect(find.text('Members Directory'), findsNothing);
    expect(find.text('Log Out'), findsNothing);
    final groupsTile = find.widgetWithText(ListTile, 'Groups');
    final groupsIcon = tester.widget<Icon>(
      find.descendant(of: groupsTile, matching: find.byIcon(AppIcons.groups)),
    );
    expect(groupsIcon.color, AppColors.brandBlue);
    expect(find.byIcon(Icons.campaign_outlined), findsOneWidget);
    expect(find.byIcon(Icons.credit_card_outlined), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'group activities replace the admin toolbar and provide back navigation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final storage = StorageService(preferences);
      final group = GroupModel(
        id: 'toolbar-group',
        name: 'Toolbar group',
        code: 'TOOLBAR',
        description: '',
        memberCount: 0,
        schedule: '',
        createdAt: DateTime.now(),
      );
      final router = GoRouter(
        initialLocation: '/app',
        routes: [
          ShellRoute(
            builder: (context, state, child) => MainShell(child: child),
            routes: [
              GoRoute(
                path: '/app',
                builder: (context, state) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () =>
                          context.push('/app/groups/toolbar-group'),
                      child: const Text('Open group'),
                    ),
                  ),
                ),
              ),
              GoRoute(
                path: '/app/groups/:groupId',
                builder: (context, state) => GroupActionsScreen(
                  groupId: state.pathParameters['groupId']!,
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _setViewport(tester, const Size(393, 851));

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
      await tester.tap(find.text('Open group'));
      await tester.pumpAndSettle();

      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.backgroundColor, Colors.white);
      expect(find.text('Daily Activities'), findsOneWidget);
      expect(find.byKey(const ValueKey('group-actions-back')), findsOneWidget);
      final title = tester.widget<Text>(find.text('Daily Activities'));
      expect(title.style?.color, AppColors.inkLight);
      final backIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('group-actions-back')),
          matching: find.byType(Icon),
        ),
      );
      expect(backIcon.color, AppColors.inkLight);
      expect(find.byTooltip('Notifications'), findsNothing);
      expect(find.byTooltip('Profile menu'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageServiceProvider.overrideWithValue(storage),
            groupsProvider.overrideWith((ref) => [group]),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: ThemeData.dark(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final darkAppBar = tester.widget<AppBar>(find.byType(AppBar));
      final darkTitle = tester.widget<Text>(find.text('Daily Activities'));
      final darkBackIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('group-actions-back')),
          matching: find.byType(Icon),
        ),
      );
      expect(darkAppBar.backgroundColor, AppColors.inkLight);
      expect(darkTitle.style?.color, Colors.white);
      expect(darkBackIcon.color, Colors.white);

      await tester.tap(find.byKey(const ValueKey('group-actions-back')));
      await tester.pumpAndSettle();
      expect(find.text('Open group'), findsOneWidget);
      expect(find.byTooltip('Notifications'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('member navigation and toolbar fit common viewport sizes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in _viewports) {
      _setViewport(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeShell(
            member: MockDb.members.first,
            group: MockDb.groups.first,
          ),
        ),
      );
      await tester.pump();

      final exception = tester.takeException();
      expect(exception, isNull, reason: 'Viewport: $size');
      if (size.width == 393) {
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Chat'), findsOneWidget);
        expect(find.text('Notices'), findsOneWidget);
        expect(find.text('Meetings'), findsOneWidget);
        expect(find.text('More'), findsOneWidget);
      }
    }

    _setViewport(tester, const Size(320, 568));
    await tester.pumpWidget(
      MaterialApp(
        home: HomeShell(
          member: MockDb.members.first,
          group: MockDb.groups.first,
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('member-language-switch')),
      findsOneWidget,
    );

    final more = find.widgetWithIcon(NavigationDestination, Icons.more_horiz);

    expect(more, findsOneWidget);
    await tester.tap(more);
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.widgetWithText(ListTile, 'Library'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'My Attendance'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Payments'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
