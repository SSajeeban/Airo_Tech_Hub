import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:invetory_system/admin/core/constants/app_colors.dart';
import 'package:invetory_system/admin/core/constants/app_icons.dart';
import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/features/shell/main_shell.dart';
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
