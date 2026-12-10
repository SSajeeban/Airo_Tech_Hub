import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/features/groups/screens/group_form_screen.dart';
import 'package:invetory_system/admin/models/app_models.dart';
import 'package:invetory_system/services/demo_phone_auth_service.dart';

void main() {
  testWidgets('editing a group saves in demo mode without Firebase', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final group = GroupModel(
      id: 'group-edit-test',
      name: 'Original group',
      code: 'ORIG',
      description: 'Original description',
      memberCount: 3,
      schedule: 'Monday',
      createdAt: DateTime(2026),
      customFields: const {'Grade': 'Grade 10'},
    );
    var remoteSaveCalls = 0;
    final router = GoRouter(
      initialLocation: '/app/groups',
      routes: [
        GoRoute(
          path: '/app/groups',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('Groups list'))),
        ),
        GoRoute(
          path: '/app/groups/edit',
          builder: (context, state) =>
              Scaffold(body: GroupFormScreen(group: state.extra as GroupModel)),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          groupsProvider.overrideWith((ref) => [group]),
          saveGroupProvider.overrideWithValue((group) async {
            remoteSaveCalls++;
          }),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.go('/app/groups/edit', extra: group);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Edited group');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Groups list'), findsOneWidget);
    final savedGroups = ProviderScope.containerOf(
      tester.element(find.text('Groups list')),
      listen: false,
    ).read(groupsProvider);
    expect(savedGroups.single.name, 'Edited group');
    expect(remoteSaveCalls, DemoPhoneAuthService.enabled ? 0 : 1);
    expect(find.text('Could not save the group. Try again.'), findsNothing);
  });
}
