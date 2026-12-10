import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/group_learning_models.dart';
import '../widgets/group_action_panel.dart';
import '../widgets/group_activity_navigation.dart';

class GroupQuizScreen extends ConsumerStatefulWidget {
  const GroupQuizScreen({
    super.key,
    required this.groupId,
    this.embedded = false,
  });

  final String groupId;
  final bool embedded;

  @override
  ConsumerState<GroupQuizScreen> createState() => _GroupQuizScreenState();
}

class _GroupQuizScreenState extends ConsumerState<GroupQuizScreen> {
  String _text(String language, String english, String tamil, String sinhala) {
    return adminUiText(
      language,
      english: english,
      tamil: tamil,
      sinhala: sinhala,
    );
  }

  Future<void> _editQuiz(String language, {GroupQuiz? existing}) async {
    final quiz = await showDialog<GroupQuiz>(
      context: context,
      builder: (context) => _QuizEditorDialog(
        language: language,
        groupId: widget.groupId,
        existing: existing,
      ),
    );
    if (quiz == null || !mounted) return;

    final current = ref.read(groupQuizzesProvider);
    final updated = existing == null
        ? [quiz, ...current]
        : current.map((item) => item.id == quiz.id ? quiz : item).toList();
    await _saveQuizzes(updated, language);
  }

  Future<void> _deleteQuiz(GroupQuiz quiz, String language) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          _text(
            language,
            'Delete quiz?',
            'வினாடி வினாவை நீக்கவா?',
            'ප්‍රශ්නාවලිය මකන්නද?',
          ),
        ),
        content: Text(
          _text(
            language,
            'Delete "${quiz.title}" and all of its questions?',
            '"${quiz.title}" மற்றும் அதன் கேள்விகளை நீக்கவா?',
            '"${quiz.title}" සහ එහි ප්‍රශ්න මකන්නද?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_text(language, 'Cancel', 'ரத்து', 'අවලංගු කරන්න')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(_text(language, 'Delete', 'நீக்கு', 'මකන්න')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final updated = ref
        .read(groupQuizzesProvider)
        .where((item) => item.id != quiz.id)
        .toList();
    await _saveQuizzes(updated, language);
  }

  Future<void> _saveQuizzes(List<GroupQuiz> quizzes, String language) async {
    try {
      await ref.read(storageServiceProvider).saveGroupQuizzes(quizzes);
      ref.read(groupQuizzesProvider.notifier).state = quizzes;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _text(
              language,
              'Quiz saved.',
              'வினாடி வினா சேமிக்கப்பட்டது.',
              'ප්‍රශ්නාවලිය සුරැකුණි.',
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _text(
              language,
              'Could not save quiz: $error',
              'வினாடி வினாவைச் சேமிக்க முடியவில்லை: $error',
              'ප්‍රශ්නාවලිය සුරැකිය නොහැකි විය: $error',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quizzes = ref
        .watch(groupQuizzesProvider)
        .where((quiz) => quiz.groupId == widget.groupId)
        .toList();
    final titleColor = isDark ? AppColors.headingDark : AppColors.headingLight;
    final group = ref
        .watch(groupsProvider)
        .where((item) => item.id == widget.groupId)
        .firstOrNull;

    final pageContent = SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.all(widget.embedded ? 0 : 20),
            shrinkWrap: widget.embedded,
            physics: widget.embedded
                ? const NeverScrollableScrollPhysics()
                : null,
            children: [
              GroupActivityNavigation(
                groupId: widget.groupId,
                currentAction: GroupActivityAction.createQuiz,
                showOtherActions: !widget.embedded,
                currentContent: GroupActionPanel(
                  icon: Icons.quiz_outlined,
                  label: _text(
                    language,
                    'Create Quiz',
                    'வினாடி வினாவை உருவாக்கு',
                    'ප්‍රශ්නාවලිය සාදන්න',
                  ),
                  toggleTooltip: _text(
                    language,
                    'Show or hide details',
                    'விவரங்களைக் காட்டு அல்லது மறை',
                    'විස්තර පෙන්වන්න හෝ සඟවන්න',
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _text(
                                    language,
                                    'Quiz management',
                                    'வினாடி வினா மேலாண்மை',
                                    'ප්‍රශ්නාවලි කළමනාකරණය',
                                  ),
                                  style: TextStyle(
                                    color: titleColor,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (group != null)
                                  Text(
                                    group.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isDark
                                          ? AppColors.mutedDark
                                          : AppColors.mutedLight,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton.filled(
                            tooltip: _text(
                              language,
                              'Create quiz',
                              'வினாடி வினாவை உருவாக்கு',
                              'ප්‍රශ්නාවලිය සාදන්න',
                            ),
                            onPressed: () => _editQuiz(language),
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (quizzes.isEmpty)
                        _EmptyFeatureCard(
                          isDark: isDark,
                          icon: Icons.quiz_outlined,
                          title: _text(
                            language,
                            'No quizzes yet',
                            'வினாடி வினாக்கள் இல்லை',
                            'තවම ප්‍රශ්නාවලි නැත',
                          ),
                          message: _text(
                            language,
                            'Create a quiz with multiple-choice questions for this group.',
                            'இந்தக் குழுவிற்குப் பல்தேர்வு கேள்விகளுடன் வினாடி வினாவை உருவாக்கவும்.',
                            'මෙම කණ්ඩායම සඳහා බහුවරණ ප්‍රශ්න සහිත ප්‍රශ්නාවලියක් සාදන්න.',
                          ),
                          actionLabel: _text(
                            language,
                            'Create quiz',
                            'வினாடி வினாவை உருவாக்கு',
                            'ප්‍රශ්නාවලිය සාදන්න',
                          ),
                          onAction: () => _editQuiz(language),
                        )
                      else
                        for (final quiz in quizzes)
                          _QuizCard(
                            quiz: quiz,
                            isDark: isDark,
                            language: language,
                            text: _text,
                            onEdit: () => _editQuiz(language, existing: quiz),
                            onDelete: () => _deleteQuiz(quiz, language),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (widget.embedded) return pageContent;
    return Scaffold(
      backgroundColor: isDark ? AppColors.bgDark : AppColors.bgLight,
      body: pageContent,
    );
  }
}

class _QuizCard extends StatelessWidget {
  const _QuizCard({
    required this.quiz,
    required this.isDark,
    required this.language,
    required this.text,
    required this.onEdit,
    required this.onDelete,
  });

  final GroupQuiz quiz;
  final bool isDark;
  final String language;
  final String Function(String, String, String, String) text;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final card = isDark ? AppColors.cardDark : AppColors.cardLight;
    final border = isDark ? AppColors.lineDark : AppColors.lineLight;
    final ink = isDark ? AppColors.inkDark : AppColors.inkLight;
    final muted = isDark ? AppColors.mutedDark : AppColors.mutedLight;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: AppColors.accentLight,
              foregroundColor: AppColors.accent,
              child: const Icon(Icons.quiz_outlined),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    quiz.title,
                    style: TextStyle(
                      color: ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (quiz.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(quiz.description, style: TextStyle(color: muted)),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    text(
                      language,
                      '${quiz.questions.length} questions',
                      '${quiz.questions.length} கேள்விகள்',
                      '${quiz.questions.length} ප්‍රශ්න',
                    ),
                    style: TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: ValueKey('quiz-edit-${quiz.id}'),
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(
                      text(language, 'Edit quiz', 'திருத்து', 'සංස්කරණය'),
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: text(language, 'Quiz actions', 'செயல்கள்', 'ක්‍රියා'),
              onSelected: (action) {
                if (action == 'edit') onEdit();
                if (action == 'delete') onDelete();
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(text(language, 'Edit', 'திருத்து', 'සංස්කරණය')),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(text(language, 'Delete', 'நீக்கு', 'මකන්න')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyFeatureCard extends StatelessWidget {
  const _EmptyFeatureCard({
    required this.isDark,
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final bool isDark;
  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final ink = isDark ? AppColors.inkDark : AppColors.inkLight;
    final muted = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    return Card(
      color: isDark ? AppColors.cardDark : AppColors.cardLight,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark ? AppColors.lineDark : AppColors.lineLight,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 42, color: AppColors.accent),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuizEditorDialog extends StatefulWidget {
  const _QuizEditorDialog({
    required this.language,
    required this.groupId,
    this.existing,
  });

  final String language;
  final String groupId;
  final GroupQuiz? existing;

  @override
  State<_QuizEditorDialog> createState() => _QuizEditorDialogState();
}

class _QuizEditorDialogState extends State<_QuizEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final List<_QuestionDraft> _questions;
  String? _questionError;

  String _text(String english, String tamil, String sinhala) => adminUiText(
    widget.language,
    english: english,
    tamil: tamil,
    sinhala: sinhala,
  );

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.existing?.title ?? '',
    );
    _descriptionController = TextEditingController(
      text: widget.existing?.description ?? '',
    );
    _questions =
        widget.existing?.questions.map(_QuestionDraft.fromQuestion).toList() ??
        [_QuestionDraft()];
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    for (final question in _questions) {
      question.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final incompleteQuestion = _questions.indexWhere(
      (question) =>
          question.prompt.text.trim().isEmpty ||
          question.options.any((option) => option.text.trim().isEmpty),
    );
    if (incompleteQuestion != -1) {
      setState(() {
        _questionError = _text(
          'Complete each question and all four answer options.',
          'ஒவ்வொரு கேள்வியையும் நான்கு பதில் விருப்பங்களையும் நிரப்பவும்.',
          'සෑම ප්‍රශ්නයක්ම සහ පිළිතුරු විකල්ප හතරම සම්පූර්ණ කරන්න.',
        );
      });
      return;
    }

    final now = DateTime.now();
    Navigator.pop(
      context,
      GroupQuiz(
        id: widget.existing?.id ?? 'quiz_${now.microsecondsSinceEpoch}',
        groupId: widget.groupId,
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        questions: _questions
            .map(
              (question) => GroupQuizQuestion(
                id: question.id,
                prompt: question.prompt.text.trim(),
                options: question.options
                    .map((option) => option.text.trim())
                    .toList(),
                correctOptionIndex: question.correctOptionIndex,
              ),
            )
            .toList(),
        createdAt: widget.existing?.createdAt ?? now,
        updatedAt: now,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.lineDark : AppColors.lineLight;
    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.existing == null
                            ? _text(
                                'Create quiz',
                                'வினாடி வினாவை உருவாக்கு',
                                'ප්‍රශ්නාවලිය සාදන්න',
                              )
                            : _text(
                                'Edit quiz',
                                'வினாடி வினாவைத் திருத்து',
                                'ප්‍රශ්නාවලිය සංස්කරණය',
                              ),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _text('Close', 'மூடு', 'වසන්න'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: border),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const ValueKey('quiz-title'),
                        controller: _titleController,
                        decoration: InputDecoration(
                          labelText: _text(
                            'Quiz title',
                            'வினாடி வினா தலைப்பு',
                            'ප්‍රශ්නාවලි මාතෘකාව',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        textInputAction: TextInputAction.next,
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? _text(
                                'Enter a quiz title.',
                                'தலைப்பை உள்ளிடவும்.',
                                'මාතෘකාවක් ඇතුළත් කරන්න.',
                              )
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const ValueKey('quiz-description'),
                        controller: _descriptionController,
                        decoration: InputDecoration(
                          labelText: _text(
                            'Description',
                            'விளக்கம்',
                            'විස්තරය',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        minLines: 2,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _text('Questions', 'கேள்விகள்', 'ප්‍රශ්න'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => setState(() {
                              _questions.add(_QuestionDraft());
                              _questionError = null;
                            }),
                            icon: const Icon(Icons.add, size: 18),
                            label: Text(
                              _text(
                                'Add question',
                                'கேள்வியைச் சேர்',
                                'ප්‍රශ්නය එක් කරන්න',
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_questionError != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          _questionError!,
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      ],
                      const SizedBox(height: 8),
                      for (var index = 0; index < _questions.length; index++)
                        _buildQuestionCard(index, isDark, border),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: border),
              Padding(
                padding: const EdgeInsets.all(16),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(_text('Cancel', 'ரத்து', 'අවලංගු කරන්න')),
                    ),
                    FilledButton(
                      key: const ValueKey('quiz-save'),
                      onPressed: _save,
                      child: Text(_text('Save quiz', 'சேமி', 'සුරකින්න')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionCard(int index, bool isDark, Color border) {
    final question = _questions[index];
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _text(
                      'Question ${index + 1}',
                      'கேள்வி ${index + 1}',
                      'ප්‍රශ්නය ${index + 1}',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (_questions.length > 1)
                  IconButton(
                    tooltip: _text(
                      'Remove question',
                      'கேள்வியை நீக்கு',
                      'ප්‍රශ්නය ඉවත් කරන්න',
                    ),
                    onPressed: () => setState(() {
                      _questions.removeAt(index).dispose();
                      _questionError = null;
                    }),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            TextFormField(
              key: ValueKey('quiz-question-$index'),
              controller: question.prompt,
              decoration: InputDecoration(
                labelText: _text('Question', 'கேள்வி', 'ප්‍රශ්නය'),
                border: const OutlineInputBorder(),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? _text(
                      'Enter a question.',
                      'கேள்வியை உள்ளிடவும்.',
                      'ප්‍රශ්නයක් ඇතුළත් කරන්න.',
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            RadioGroup<int>(
              groupValue: question.correctOptionIndex,
              onChanged: (value) {
                if (value != null) {
                  setState(() => question.correctOptionIndex = value);
                }
              },
              child: Column(
                children: [
                  for (
                    var optionIndex = 0;
                    optionIndex < question.options.length;
                    optionIndex++
                  )
                    Row(
                      children: [
                        Radio<int>(
                          key: ValueKey(
                            'quiz-question-$index-correct-$optionIndex',
                          ),
                          value: optionIndex,
                        ),
                        Expanded(
                          child: TextFormField(
                            key: ValueKey(
                              'quiz-question-$index-option-$optionIndex',
                            ),
                            controller: question.options[optionIndex],
                            decoration: InputDecoration(
                              labelText: _text(
                                'Option ${String.fromCharCode(65 + optionIndex)}',
                                'விருப்பம் ${String.fromCharCode(65 + optionIndex)}',
                                'විකල්පය ${String.fromCharCode(65 + optionIndex)}',
                              ),
                              border: const OutlineInputBorder(),
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? _text(
                                    'Enter an option.',
                                    'விருப்பத்தை உள்ளிடவும்.',
                                    'විකල්පයක් ඇතුළත් කරන්න.',
                                  )
                                : null,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _text(
                'Select the radio button beside the correct answer.',
                'சரியான பதிலுக்கு அருகிலுள்ள வட்டத்தைத் தேர்ந்தெடுக்கவும்.',
                'නිවැරදි පිළිතුර අසල ඇති රේඩියෝ බොත්තම තෝරන්න.',
              ),
              style: TextStyle(
                color: isDark ? AppColors.mutedDark : AppColors.mutedLight,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionDraft {
  _QuestionDraft({
    String? id,
    String prompt = '',
    List<String>? options,
    int? correctOptionIndex,
  }) : id = id ?? 'question_${DateTime.now().microsecondsSinceEpoch}',
       prompt = TextEditingController(text: prompt),
       options = List.generate(
         4,
         (index) => TextEditingController(
           text: options != null && index < options.length
               ? options[index]
               : '',
         ),
       ),
       correctOptionIndex = correctOptionIndex ?? 0;

  factory _QuestionDraft.fromQuestion(GroupQuizQuestion question) =>
      _QuestionDraft(
        id: question.id,
        prompt: question.prompt,
        options: question.options,
        correctOptionIndex: question.correctOptionIndex,
      );

  final String id;
  final TextEditingController prompt;
  final List<TextEditingController> options;
  int correctOptionIndex;

  void dispose() {
    prompt.dispose();
    for (final option in options) {
      option.dispose();
    }
  }
}
