// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material;
import 'package:flutter/services.dart' as flutter_services;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/models/app_models.dart';
import 'package:invetory_system/admin/features/chat/screens/admin_chat_conversation_screen.dart';
import 'package:invetory_system/admin/features/chat/screens/chat_screen.dart';
import 'package:invetory_system/chat_reaction_media.dart';
import 'package:invetory_system/member_chat_contact.dart';
import 'package:invetory_system/member_chat_screen.dart';
import 'package:invetory_system/mock_data.dart';
import 'package:invetory_system/mock_chat_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('mock chat status and read receipts are stored per message', () {
    final conversationId =
        'admin-chat-test-${DateTime.now().microsecondsSinceEpoch}';
    const groupId = -91011;
    final store = MockChatStore.instance;
    store.sendText(
      groupId: groupId,
      senderId: 101,
      senderName: 'Demo student',
      conversationId: conversationId,
      text: 'Incoming',
    );
    store.sendText(
      groupId: groupId,
      senderId: 202,
      senderName: 'Demo admin',
      conversationId: conversationId,
      text: 'Outgoing',
      deliveryStatus: ChatDeliveryStatus.delivered,
    );

    final outgoing = store
        .messagesFor(groupId: groupId, conversationId: conversationId)
        .singleWhere((message) => message.senderId == 202);
    store.updateDeliveryStatus(outgoing.id, ChatDeliveryStatus.read);
    store.markConversationRead(
      groupId: groupId,
      conversationId: conversationId,
      readerId: 202,
    );

    final messages = store.messagesFor(
      groupId: groupId,
      conversationId: conversationId,
    );
    expect(
      store.deliveryStatusFor(messageId: messages.last.id),
      ChatDeliveryStatus.read,
    );
    expect(
      store.isMessageRead(
        groupId: groupId,
        conversationId: conversationId,
        readerId: 202,
        messageId: messages.first.id,
      ),
      isTrue,
    );
    expect(
      store.isMessageRead(
        groupId: groupId,
        conversationId: conversationId,
        readerId: 202,
        messageId: messages.last.id,
      ),
      isFalse,
    );
  });

  test('clearChat hides only the exact member conversation', () {
    final store = MockChatStore.instance;
    store.sendText(
      groupId: -91021,
      senderId: 1,
      senderName: 'Demo',
      conversationId: 'target-thread',
      text: 'Remove this',
    );
    store.sendText(
      groupId: -91021,
      senderId: 1,
      senderName: 'Demo',
      conversationId: 'other-thread',
      text: 'Keep this',
    );
    store.sendText(
      groupId: -91022,
      senderId: 1,
      senderName: 'Demo',
      conversationId: 'target-thread',
      text: 'Keep this too',
    );

    store.clearChat(
      memberId: 1,
      groupId: -91021,
      conversationId: 'target-thread',
    );

    expect(
      store.messagesFor(
        groupId: -91021,
        conversationId: 'target-thread',
        viewerId: 1,
      ),
      isEmpty,
    );
    expect(
      store
          .messagesFor(
            groupId: -91021,
            conversationId: 'other-thread',
            viewerId: 1,
          )
          .single
          .content,
      'Keep this',
    );
    expect(
      store
          .messagesFor(
            groupId: -91022,
            conversationId: 'target-thread',
            viewerId: 1,
          )
          .single
          .content,
      'Keep this too',
    );
  });

  test('deleteMessage requires an exact group and conversation match', () {
    final store = MockChatStore.instance;
    store.sendText(
      groupId: -91023,
      senderId: 1,
      senderName: 'Demo',
      conversationId: 'delete-target',
      text: 'Remove this',
    );
    store.sendText(
      groupId: -91023,
      senderId: 1,
      senderName: 'Demo',
      conversationId: 'keep-this',
      text: 'Keep this',
    );
    final target = store
        .messagesFor(groupId: -91023, conversationId: 'delete-target')
        .single;

    expect(
      store.deleteMessage(
        groupId: -91024,
        conversationId: 'delete-target',
        messageId: target.id,
      ),
      isFalse,
    );
    expect(
      store.deleteMessage(
        groupId: -91023,
        conversationId: 'delete-target',
        messageId: target.id,
      ),
      isTrue,
    );
    expect(
      store.messagesFor(groupId: -91023, conversationId: 'delete-target'),
      isEmpty,
    );
    expect(
      store
          .messagesFor(groupId: -91023, conversationId: 'keep-this')
          .single
          .content,
      'Keep this',
    );
  });

  testWidgets('offline reaction GIF pack produces animated media', (
    tester,
  ) async {
    final bytes = await tester.runAsync(
      () => ChatReactionMedia.createAnimatedGif('🥳'),
    );
    expect(bytes, isNotNull);
    expect(img.decodeGif(bytes!)!.numFrames, greaterThan(1));
  });

  testWidgets('Admin group chats search and send messages', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final storage = StorageService(preferences);
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_chatApp(storage));
    await tester.pumpAndSettle();

    for (final (index, label) in [
      'All',
      'Unread',
      'Teachers',
      'Groups',
      'Channels',
      'Archived',
    ].indexed) {
      expect(find.byKey(ValueKey('admin-chat-filter-$index')), findsOneWidget);
      expect(find.text(label), findsOneWidget);
    }

    final groupsFilter = find.byKey(const ValueKey('admin-chat-filter-3'));
    await tester.ensureVisible(groupsFilter);
    await tester.tap(groupsFilter);
    await tester.pumpAndSettle();
    final groupTile = find.widgetWithText(
      ListTile,
      'Advanced Mathematics Cohort 2026',
    );
    expect(groupTile, findsOneWidget);
    await tester.tap(groupTile.first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Video call'), findsOneWidget);
    expect(find.byTooltip('Audio call'), findsOneWidget);
    expect(find.byTooltip('Voice message'), findsOneWidget);
    expect(find.byTooltip('Send'), findsNothing);

    final message = 'Admin chat test ${DateTime.now().microsecondsSinceEpoch}';
    final messageField = find.byType(TextField).last;
    await tester.enterText(messageField, message);
    await tester.pump();
    expect(tester.widget<TextField>(messageField).controller!.text, message);
    expect(find.byTooltip('Voice message'), findsNothing);
    final sendButton = find.byTooltip('Send');
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);

    final allFilter = find.byKey(const ValueKey('admin-chat-filter-0'));
    await tester.ensureVisible(allFilter);
    await tester.tap(allFilter);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Kavindu');
    await tester.pumpAndSettle();
    expect(find.text('Kavindu Perera'), findsOneWidget);
    expect(find.text('Tharushi Silva'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();

    expect(find.byTooltip('New chat'), findsOneWidget);
    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    expect(find.text('New chat'), findsOneWidget);
    expect(find.byKey(const ValueKey('admin-new-chat-search')), findsOneWidget);
    expect(find.text('All Contacts'), findsOneWidget);
    expect(find.text('New group'), findsOneWidget);
    expect(find.text('New channel'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('admin-new-chat-search')),
      'Kavindu',
    );
    await tester.pumpAndSettle();
    expect(find.text('Kavindu Perera'), findsOneWidget);
    expect(find.text('Tharushi Silva'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('admin-new-chat-search')),
      '',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New contact'));
    await tester.pumpAndSettle();
    expect(find.text('New contact'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.enterText(find.byType(TextFormField).at(0), 'Test Contact');
    await tester.tap(
      find.byKey(const ValueKey('admin-new-contact-country-code')),
    );
    await tester.pumpAndSettle();
    final countrySearchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Search country',
    );
    await tester.enterText(countrySearchField, 'Canada');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Canada'));
    await tester.pumpAndSettle();
    expect(find.text('+1'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(1), '123');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter exactly 10 digits'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(1), '0771230000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Test Contact'), findsOneWidget);
    await tester.tap(find.text('Test Contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View contact'));
    await tester.pumpAndSettle();
    expect(find.text('1771230000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Admin can create groups and channels', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final storage = StorageService(preferences);
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_chatApp(storage));
    await tester.pumpAndSettle();
    expect(find.text('rasiksafran'), findsNothing);
    expect(find.text('Teachers'), findsOneWidget);
    expect(find.text('Your status'), findsNothing);

    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New group'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('admin-new-group-name')),
      'Local Test Group',
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Create'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Local Test Group'), findsOneWidget);

    expect(find.byTooltip('Video call'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New channel'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('admin-new-channel-name')),
      'Local Test Channel',
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Local Test Channel'), findsOneWidget);

    final channelMessage = 'Local channel message';
    await tester.enterText(find.byType(TextField).last, channelMessage);
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text(channelMessage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long press moves Admin chat actions to the top toolbar', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_chatApp(storage));
    await tester.pumpAndSettle();

    final groupsFilter = find.byKey(const ValueKey('admin-chat-filter-3'));
    await tester.ensureVisible(groupsFilter);
    await tester.tap(groupsFilter);
    await tester.pumpAndSettle();

    final groupTile = find.widgetWithText(
      ListTile,
      'Advanced Mathematics Cohort 2026',
    );
    expect(groupTile, findsOneWidget);
    expect(find.byTooltip('More options'), findsNothing);

    await tester.longPress(groupTile);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'selection toolbar');
    expect(find.byTooltip('Cancel selection'), findsOneWidget);
    expect(find.byTooltip('More options'), findsOneWidget);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'top actions menu');
    for (final option in [
      'Pin chat',
      'Mute notifications',
      'Lock chat',
      'Archive chat',
      'Mark as unread',
      'Delete chat',
    ]) {
      expect(find.text(option), findsOneWidget);
    }

    await tester.tap(find.text('Pin chat'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cancel selection'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Meta AI shortcut opens a chat-style assistant', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());

    await tester.pumpWidget(_chatApp(storage));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Meta AI'), findsOneWidget);

    await tester.tap(find.byTooltip('Meta AI'));
    await tester.pumpAndSettle();

    expect(find.text('Meta AI'), findsOneWidget);
    expect(
      find.text('Hi! I’m Meta AI. How can I help you today?'),
      findsOneWidget,
    );
    expect(find.byTooltip('Send'), findsOneWidget);
    expect(find.text('AI Teacher'), findsNothing);
  });

  testWidgets('Admin chat inbox fits phone, tablet, and landscape sizes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final storage = StorageService(preferences);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in [
      const Size(320, 568),
      const Size(393, 851),
      const Size(768, 1024),
      const Size(568, 320),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_chatApp(storage));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'Viewport: $size');
    }
  });

  testWidgets('conversation search and message actions match Member Chat', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    const groupId = -91031;
    const conversationId = 'admin-menu-test';
    const searchedText = 'Find this local message';
    MockChatStore.instance.sendText(
      groupId: groupId,
      senderId: 701,
      senderName: 'Demo Admin',
      conversationId: conversationId,
      text: searchedText,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: const MaterialApp(
          home: AdminChatConversationScreen(
            adminId: 701,
            chatGroupId: groupId,
            adminName: 'Demo Admin',
            contact: MemberChatContact(
              id: 'demo:admin-menu-test',
              name: 'Demo Contact',
              type: ChatContactType.student,
            ),
            conversationIdOverride: conversationId,
            forwardTargets: [
              AdminChatForwardTarget(
                name: 'Forward Target',
                contact: MemberChatContact(
                  id: 'student:999',
                  name: 'Forward Target',
                  type: ChatContactType.student,
                ),
                groupId: -91033,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('View contact'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Media, links and docs'), findsOneWidget);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    final searchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Search messages',
    );
    await tester.enterText(searchField, 'local message');
    await tester.pumpAndSettle();
    expect(find.text(searchedText), findsWidgets);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    final messageId = MockChatStore.instance
        .messagesFor(groupId: groupId, conversationId: conversationId)
        .single
        .id;
    final messageBubble = find.byKey(ValueKey(messageId));

    await tester.longPress(messageBubble);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Forward'), findsOneWidget);
    expect(find.byTooltip('Delete'), findsOneWidget);
    expect(find.byTooltip('More options'), findsOneWidget);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Pin'), findsOneWidget);
    expect(find.text('Message info'), findsOneWidget);

    await tester.sendKeyEvent(flutter_services.LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Star'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star), findsOneWidget);

    await tester.longPress(messageBubble);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Forward'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forward Target'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(
      MockChatStore.instance
          .messagesFor(groupId: -91033, conversationId: 'private:701:999')
          .single
          .content,
      searchedText,
    );

    await tester.longPress(messageBubble);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Message info'));
    await tester.pumpAndSettle();
    expect(find.text('Message info'), findsOneWidget);
    expect(find.text('Not available yet'), findsWidgets);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Starred messages'), findsOneWidget);
    expect(find.text('Chat theme'), findsOneWidget);
    expect(find.text('Clear chat'), findsOneWidget);
    expect(find.text('Export chat'), findsOneWidget);
    await tester.tapAt(const Offset(400, 30));
    await tester.pumpAndSettle();

    await tester.longPress(messageBubble);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete for everyone'));
    await tester.pumpAndSettle();
    expect(find.text(searchedText), findsNothing);

    const copyText = 'Copy this local message';
    MockChatStore.instance.sendText(
      groupId: groupId,
      senderId: 701,
      senderName: 'Demo Admin',
      conversationId: conversationId,
      text: copyText,
    );
    await tester.pumpAndSettle();
    final copyMessageId = MockChatStore.instance
        .messagesFor(groupId: groupId, conversationId: conversationId)
        .singleWhere((message) => message.content == copyText)
        .id;
    await tester.longPress(find.byKey(ValueKey(copyMessageId)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Admin can pin a selected message', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    const groupId = -91035;
    const conversationId = 'admin-pin-test';
    const adminId = 705;
    MockChatStore.instance.sendText(
      groupId: groupId,
      senderId: adminId,
      senderName: 'Demo Admin',
      conversationId: conversationId,
      text: 'Pin this message',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: const MaterialApp(
          home: AdminChatConversationScreen(
            adminId: adminId,
            chatGroupId: groupId,
            adminName: 'Demo Admin',
            contact: MemberChatContact(
              id: 'demo:pin-test',
              name: 'Demo Contact',
              type: ChatContactType.student,
            ),
            conversationIdOverride: conversationId,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final messageId = MockChatStore.instance
        .messagesFor(groupId: groupId, conversationId: conversationId)
        .single
        .id;
    await tester.longPress(find.byKey(ValueKey(messageId)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();

    expect(
      MockChatStore.instance.isPinned(
        memberId: adminId,
        groupId: groupId,
        conversationId: conversationId,
        messageId: messageId,
      ),
      isTrue,
    );
  });

  testWidgets('date separator is visually above its day messages', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    const groupId = -91032;
    const conversationId = 'admin-date-placement-test';
    const latestText = 'Latest day message';
    final store = MockChatStore.instance;
    store.sendText(
      groupId: groupId,
      senderId: 702,
      senderName: 'Demo Contact',
      conversationId: conversationId,
      text: 'Earlier day message',
    );
    store.sendText(
      groupId: groupId,
      senderId: 703,
      senderName: 'Demo Admin',
      conversationId: conversationId,
      text: latestText,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: const MaterialApp(
          home: AdminChatConversationScreen(
            adminId: 703,
            chatGroupId: groupId,
            adminName: 'Demo Admin',
            contact: MemberChatContact(
              id: 'demo:date-placement-test',
              name: 'Demo Contact',
              type: ChatContactType.student,
            ),
            conversationIdOverride: conversationId,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Today')).dy,
      lessThan(tester.getTopLeft(find.text('Earlier day message')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Earlier day message')).dy,
      lessThan(tester.getTopLeft(find.text(latestText)).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('composer action icons use the light foreground in dark mode', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    final darkTheme = ThemeData.dark();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: MaterialApp(
          theme: darkTheme,
          home: const AdminChatConversationScreen(
            adminId: 704,
            chatGroupId: -91034,
            adminName: 'Demo Admin',
            contact: MemberChatContact(
              id: 'demo:dark-mode-test',
              name: 'Dark Mode Test',
              type: ChatContactType.student,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final tooltip in ['Emoji', 'Attachment', 'Camera']) {
      final button = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == tooltip,
      );
      expect(
        IconTheme.of(tester.element(button)).color,
        flutter_material.Colors.white,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Admin and Member direct chat share only their own thread', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final storage = StorageService(preferences);
    final member = MockDb.members.firstWhere((item) => item.id == 1);
    final group = MockDb.groups.firstWhere((item) => item.id == member.groupId);
    final contacts = MemberChatContact.forGroup(
      memberId: member.id,
      group: group,
    );
    final otherMemberContact = contacts.singleWhere(
      (contact) => contact.type == ChatContactType.student,
    );
    final conversationId = MockChatStore.instance.conversationKey(
      memberId: member.id,
      contactId: otherMemberContact.id,
    );
    final memberMessage =
        'Member direct ${DateTime.now().microsecondsSinceEpoch}';

    await tester.pumpWidget(
      _memberChatApp(member.id, group.id, member.name, otherMemberContact),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, memberMessage);
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text(memberMessage), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: MaterialApp(
          localizationsDelegates: const [
            flutter_material.DefaultMaterialLocalizations.delegate,
          ],
          home: AdminChatConversationScreen(
            adminId: 9001,
            chatGroupId: group.id,
            adminName: 'Demo Admin',
            contact: otherMemberContact,
            conversationIdOverride: conversationId,
            member: const MemberModel(
              id: 'm_01',
              name: 'Demo Member',
              initial: 'D',
              email: '',
              phone: '',
              groupName: 'Grade 10 Maths',
              status: 'Active',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(memberMessage), findsOneWidget);

    final adminMessage =
        'Admin direct ${DateTime.now().microsecondsSinceEpoch}';
    await tester.enterText(find.byType(TextField).last, adminMessage);
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text(adminMessage), findsOneWidget);
    expect(find.byTooltip('Saved locally'), findsOneWidget);

    await tester.tap(find.byTooltip('Emoji'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('GIF'));
    await tester.pumpAndSettle();
    expect(find.text('Choose GIF'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.sticky_note_2_outlined).last);
    await tester.pumpAndSettle();
    expect(find.text('Choose sticker'), findsOneWidget);

    await tester.pumpWidget(
      _memberChatApp(member.id, group.id, member.name, otherMemberContact),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(memberMessage), findsOneWidget);
    expect(find.text(adminMessage), findsOneWidget);

    final teacherContact = contacts.singleWhere(
      (contact) => contact.id == 'teacher:${group.id}',
    );
    await tester.pumpWidget(
      _memberChatApp(member.id, group.id, member.name, teacherContact),
    );
    await tester.pumpAndSettle();
    expect(find.text(adminMessage), findsNothing);

    final groupContact = contacts.singleWhere(
      (contact) => contact.id == 'group:${group.id}',
    );
    await tester.pumpWidget(
      _memberChatApp(member.id, group.id, member.name, groupContact),
    );
    await tester.pumpAndSettle();
    expect(find.text(adminMessage), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _chatApp(StorageService storage) {
  return ProviderScope(
    overrides: [storageServiceProvider.overrideWithValue(storage)],
    child: const MaterialApp(home: Scaffold(body: ChatScreen())),
  );
}

Widget _memberChatApp(
  int memberId,
  int groupId,
  String memberName,
  MemberChatContact contact,
) {
  return MaterialApp(
    localizationsDelegates: const [
      flutter_material.DefaultMaterialLocalizations.delegate,
    ],
    home: MemberChatScreen(
      key: ValueKey(contact.id),
      memberId: memberId,
      groupId: groupId,
      memberName: memberName,
      contact: contact,
    ),
  );
}
