import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invetory_system/admin/core/constants/app_colors.dart';
import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/features/groups/screens/group_meetings_screen.dart';
import 'package:invetory_system/admin/features/groups/screens/group_quiz_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('group quizzes support create, edit, delete, and persistence', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final storage = await StorageService.init();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: const MaterialApp(home: GroupQuizScreen(groupId: 'grp_01')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Create quiz'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('quiz-title')), 'Algebra');
    await tester.enterText(
      find.byKey(const ValueKey('quiz-description')),
      'Linear equations',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quiz-question-0')),
      'What is 2 + 2?',
    );
    for (var index = 0; index < 4; index++) {
      await tester.enterText(
        find.byKey(ValueKey('quiz-question-0-option-$index')),
        ['3', '4', '5', '6'][index],
      );
    }
    await tester.ensureVisible(
      find.byKey(const ValueKey('quiz-question-0-correct-1')),
    );
    await tester.tap(find.byKey(const ValueKey('quiz-question-0-correct-1')));
    await tester.ensureVisible(find.byKey(const ValueKey('quiz-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quiz-save')));
    await tester.pumpAndSettle();

    var quizzes = storage.getGroupQuizzes();
    expect(quizzes, hasLength(1));
    expect(quizzes.single.groupId, 'grp_01');
    expect(quizzes.single.questions.single.correctOptionIndex, 1);
    expect(find.text('Algebra'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('quiz-edit-${quizzes.single.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('quiz-title')),
      'Algebra 1',
    );
    await tester.tap(find.byKey(const ValueKey('quiz-save')));
    await tester.pumpAndSettle();
    expect(storage.getGroupQuizzes().single.title, 'Algebra 1');

    await tester.tap(find.byTooltip('Quiz actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(storage.getGroupQuizzes(), isEmpty);
    expect(find.text('Algebra 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'group meetings support scheduling, participant selection, editing, and deletion',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = await StorageService.init();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageServiceProvider.overrideWithValue(storage)],
          child: const MaterialApp(
            home: GroupMeetingsScreen(groupId: 'grp_01'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Schedule meeting'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('group-meeting-title')),
        'Algebra review',
      );
      await tester.enterText(
        find.byKey(const ValueKey('group-meeting-description')),
        'Review for the exam',
      );
      await tester.enterText(
        find.byKey(const ValueKey('group-meeting-link')),
        'https://meet.example.com/algebra',
      );
      await tester.ensureVisible(find.byType(CheckboxListTile).first);
      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.ensureVisible(
        find.byKey(const ValueKey('group-meeting-add-participant')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('group-meeting-add-participant')),
        'guest@example.com',
      );
      await tester.ensureVisible(find.byTooltip('Add participant'));
      final addParticipantButton = tester.widget<IconButton>(
        find.byKey(
          const ValueKey('group-meeting-add-participant-button'),
        ),
      );
      expect(
        addParticipantButton.style?.backgroundColor?.resolve({}),
        AppColors.profileGreen,
      );
      expect(
        addParticipantButton.style?.foregroundColor?.resolve({}),
        Colors.white,
      );
      await tester.tap(find.byTooltip('Add participant'));
      await tester.ensureVisible(
        find.byKey(const ValueKey('group-meeting-save')),
      );
      await tester.tap(find.byKey(const ValueKey('group-meeting-save')));
      await tester.pumpAndSettle();

      var meetings = storage.getGroupMeetings();
      expect(meetings, hasLength(1));
      expect(meetings.single.groupId, 'grp_01');
      expect(meetings.single.description, 'Review for the exam');
      expect(meetings.single.meetingLink, 'https://meet.example.com/algebra');
      expect(meetings.single.participantEmails, [
        'guest@example.com',
        'kavindu@gmail.com',
      ]);
      final calendarMeetings = ProviderScope.containerOf(
        tester.element(find.byType(GroupMeetingsScreen)),
        listen: false,
      ).read(meetingsProvider);
      expect(
        calendarMeetings.any(
          (meeting) => meeting.id == 'group-scheduled-${meetings.single.id}',
        ),
        isTrue,
      );

      await tester.tap(find.byTooltip('Meeting actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('group-meeting-title')),
        'Algebra review updated',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('group-meeting-save')),
      );
      await tester.tap(find.byKey(const ValueKey('group-meeting-save')));
      await tester.pumpAndSettle();
      expect(storage.getGroupMeetings().single.title, 'Algebra review updated');

      await tester.tap(find.byTooltip('Meeting actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      meetings = storage.getGroupMeetings();
      expect(meetings, isEmpty);
      expect(find.text('Algebra review updated'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
