import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/features/chat/screens/meta_ai_chat_screen.dart';

void main() {
  testWidgets('Airo AI composer offers attachment, voice, and send actions', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: const MaterialApp(home: MetaAiChatScreen()),
      ),
    );

    expect(find.text('Airo AI'), findsOneWidget);
    expect(find.text('AI Assistant'), findsOneWidget);
    expect(find.byKey(const ValueKey('airo-ai-attach-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('airo-ai-voice-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('airo-ai-send-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
