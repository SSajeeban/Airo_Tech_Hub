import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../quiz_model.dart';
import '../../../../services/quiz_service.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/constants/app_colors.dart';

class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key});

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  final _formKey = GlobalKey<FormState>();

  final _teacher = TextEditingController();
  final _subject = TextEditingController();
  final _title = TextEditingController();
  final _description = TextEditingController();

  final _service = QuizService.instance;

  DateTime _date = DateUtils.dateOnly(
    DateTime.now().add(const Duration(days: 1)),
  );

  TimeOfDay _start = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 10, minute: 30);

  bool _publishing = false;
  String _quizType = 'scheduled';
  int _durationMinutes = 10;

  bool get _isSudden => _quizType == 'sudden';

  Widget _buildQuizTypeSelector() {
    final theme = Theme.of(context);
    final unselectedColor = theme.brightness == Brightness.dark
        ? (_publishing ? theme.disabledColor : theme.colorScheme.onSurface)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _t('Quiz type', 'வினாடி வினா வகை', 'ප්‍රශ්නාවලි වර්ගය'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            ChoiceChip(
              avatar: Icon(
                Icons.calendar_today_outlined,
                color: !_isSudden ? AppColors.accentInk : unselectedColor,
              ),
              label: Text(
                _t(
                  'Scheduled Quiz',
                  'திட்டமிட்ட வினாடி வினா',
                  'නියමිත ප්‍රශ්නාවලිය',
                ),
              ),
              selectedColor: AppColors.accent,
              showCheckmark: false,
              labelStyle: TextStyle(
                color: !_isSudden ? AppColors.accentInk : unselectedColor,
              ),
              selected: !_isSudden,
              onSelected: _publishing
                  ? null
                  : (_) => setState(() => _quizType = 'scheduled'),
            ),
            ChoiceChip(
              avatar: Icon(
                Icons.bolt_outlined,
                color: _isSudden ? AppColors.accentInk : unselectedColor,
              ),
              label: Text(
                _t('Sudden Quiz', 'திடீர் வினாடி வினா', 'හදිසි ප්‍රශ්නාවලිය'),
              ),
              selectedColor: AppColors.accent,
              showCheckmark: false,
              labelStyle: TextStyle(
                color: _isSudden ? AppColors.accentInk : unselectedColor,
              ),
              selected: _isSudden,
              onSelected: _publishing
                  ? null
                  : (_) => setState(() => _quizType = 'sudden'),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildSuddenDuration() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<int>(
          initialValue: _durationMinutes,
          decoration: InputDecoration(
            labelText: _t(
              'Duration (minutes)',
              'கால அளவு (நிமிடங்கள்)',
              'කාලය (මිනිත්තු)',
            ),
            prefixIcon: const Icon(Icons.timer_outlined),
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final minutes in [5, 10, 15, 20, 30, 45, 60, 90, 120, 180])
              DropdownMenuItem<int>(value: minutes, child: Text('$minutes')),
          ],
          onChanged: _publishing
              ? null
              : (value) {
                  if (value != null) {
                    setState(() => _durationMinutes = value);
                  }
                },
        ),
        const SizedBox(height: 12),
        Text(
          _t(
            'The quiz starts immediately after publishing.',
            'வெளியிட்ட உடனே வினாடி வினா ஆரம்பமாகும்.',
            'ප්‍රකාශ කළ වහාම ප්‍රශ්නාවලිය ආරම්භ වේ.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Stream<List<QuizModel>>? _quizzes;

  String _t(String en, String ta, String si) {
    final language = ref.read(languageProvider);

    if (language == 'ta') return ta;
    if (language == 'si') return si;

    return en;
  }

  @override
  void initState() {
    super.initState();

    _teacher.text = ref.read(sessionProvider)?.user.displayName ?? '';

    try {
      _quizzes = _service.watchMyQuizzes();
    } catch (_) {
      _quizzes = null;
    }
  }

  @override
  void dispose() {
    _teacher.dispose();
    _subject.dispose();
    _title.dispose();
    _description.dispose();

    super.dispose();
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  DateTime _combine(TimeOfDay time) {
    return DateTime(_date.year, _date.month, _date.day, time.hour, time.minute);
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());

    final date = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
    );

    if (date != null && mounted) {
      setState(() => _date = date);
    }
  }

  Future<void> _pickTime(bool start) async {
    final time = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
    );

    if (time == null || !mounted) return;

    setState(() {
      if (start) {
        _start = time;
      } else {
        _end = time;
      }
    });
  }

  Future<void> _publish() async {
    if (_publishing || !_formKey.currentState!.validate()) {
      return;
    }

    final start = _isSudden ? DateTime.now() : _combine(_start);
    final end = _isSudden
        ? start.add(Duration(minutes: _durationMinutes))
        : _combine(_end);

    if (!_isSudden && (!start.isAfter(DateTime.now()) || !end.isAfter(start))) {
      _message(
        _t(
          'Select a valid future quiz time.',
          'சரியான எதிர்கால வினாடி வினா நேரத்தைத் தேர்ந்தெடுக்கவும்.',
          'වලංගු අනාගත ප්‍රශ්නාවලි වේලාවක් තෝරන්න.',
        ),
      );
      return;
    }

    setState(() => _publishing = true);

    try {
      await _service.publishQuiz(
        teacherName: _teacher.text,
        subject: _subject.text,
        title: _title.text,
        description: _description.text,
        startTime: start,
        endTime: end,
        quizType: _quizType,
        durationMinutes: _isSudden ? _durationMinutes : null,
      );

      if (!mounted) return;

      _title.clear();
      _description.clear();

      _message(
        _t(
          'Quiz published successfully.',
          'வினாடி வினா வெற்றிகரமாக வெளியிடப்பட்டது.',
          'ප්‍රශ්නාවලිය සාර්ථකව ප්‍රකාශයට පත් කරන ලදී.',
        ),
      );
    } catch (error) {
      debugPrint('Quiz publish failed: $error');

      _message(
        _t(
          'Could not publish quiz. Check your connection and permissions.',
          'வினாடி வினாவை வெளியிட முடியவில்லை.',
          'ප්‍රශ්නාවලිය ප්‍රකාශයට පත් කළ නොහැක.',
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _publishing = false);
      }
    }
  }

  Future<void> _delete(QuizModel quiz) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _t('Delete quiz?', 'வினாடி வினாவை நீக்கவா?', 'ප්‍රශ්නාවලිය මකන්නද?'),
        ),
        content: Text(quiz.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_t('Cancel', 'ரத்து செய்', 'අවලංගු කරන්න')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_t('Delete', 'நீக்கு', 'මකන්න')),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _service.deleteQuiz(quiz);

      _message(
        _t(
          'Quiz deleted.',
          'வினாடி வினா நீக்கப்பட்டது.',
          'ප්‍රශ්නාවලිය මකා දමන ලදී.',
        ),
      );
    } catch (error) {
      debugPrint('Quiz delete failed: $error');

      _message(
        _t('Could not delete quiz.', 'நீக்க முடியவில்லை.', 'මකා දැමිය නොහැක.'),
      );
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    int maxLength = 150,
    int maxLines = 1,
    bool required = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        enabled: !_publishing,
        maxLength: maxLength,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          counterText: '',
        ),
        validator: required
            ? (value) {
                if (value == null || value.trim().isEmpty) {
                  return _t('Required', 'அவசியம்', 'අවශ්‍යයි');
                }
                return null;
              }
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);

    final colors = Theme.of(context).colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              _t('Create Quiz', 'வினாடி வினா உருவாக்கு', 'ප්‍රශ්නාවලිය සාදන්න'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildQuizTypeSelector(),
                      _field(
                        _teacher,
                        _t('Teacher name', 'ஆசிரியர் பெயர்', 'ගුරුවරයාගේ නම'),
                      ),
                      _field(_subject, _t('Subject', 'பாடம்', 'විෂය')),
                      _field(
                        _title,
                        _t(
                          'Quiz title',
                          'வினாடி வினா தலைப்பு',
                          'ප්‍රශ්නාවලි මාතෘකාව',
                        ),
                        maxLength: 200,
                      ),
                      _field(
                        _description,
                        _t('Description', 'விளக்கம்', 'විස්තරය'),
                        maxLength: 5000,
                        maxLines: 3,
                        required: false,
                      ),
                      if (_isSudden)
                        _buildSuddenDuration()
                      else ...[
                        OutlinedButton.icon(
                          onPressed: _publishing ? null : _pickDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(DateFormat('dd MMM yyyy').format(_date)),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _publishing
                                  ? null
                                  : () => _pickTime(true),
                              icon: const Icon(Icons.access_time),
                              label: Text(
                                '${_t('Start', 'தொடக்கம்', 'ආරම්භය')}: ${_start.format(context)}',
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _publishing
                                  ? null
                                  : () => _pickTime(false),
                              icon: const Icon(Icons.access_time),
                              label: Text(
                                '${_t('End', 'முடிவு', 'අවසානය')}: ${_end.format(context)}',
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _publishing ? null : _publish,
                        icon: _publishing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.publish),
                        label: Text(
                          _isSudden
                              ? _t(
                                  'Start Quiz Now',
                                  'இப்போது ஆரம்பிக்கவும்',
                                  'දැන් ආරම්භ කරන්න',
                                )
                              : _t(
                                  'Schedule Quiz',
                                  'வினாடி வினாவை திட்டமிடு',
                                  'ප්‍රශ්නාවලිය උපලේඛනගත කරන්න',
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _t(
                'Published Quizzes',
                'வெளியிடப்பட்ட வினாடி வினாக்கள்',
                'ප්‍රකාශිත ප්‍රශ්නාවලි',
              ),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (_quizzes == null)
              Text(
                _t(
                  'Verified sign-in required.',
                  'சரிபார்க்கப்பட்ட உள்நுழைவு தேவை.',
                  'තහවුරු කළ පිවිසුමක් අවශ්‍යයි.',
                ),
              )
            else
              StreamBuilder<List<QuizModel>>(
                stream: _quizzes,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Text(
                      _t(
                        'Could not load quizzes.',
                        'வினாடி வினாக்களைப் பெற முடியவில்லை.',
                        'ප්‍රශ්නාවලි ලබාගත නොහැක.',
                      ),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final quizzes = snapshot.data!;

                  if (quizzes.isEmpty) {
                    return Text(
                      _t(
                        'No quizzes published yet.',
                        'இதுவரை வினாடி வினாக்கள் வெளியிடப்படவில்லை.',
                        'තවම ප්‍රශ්නාවලි ප්‍රකාශ කර නැත.',
                      ),
                    );
                  }

                  return Column(
                    children: [
                      for (final quiz in quizzes)
                        Card(
                          child: ListTile(
                            leading: Icon(
                              Icons.quiz_outlined,
                              color: colors.primary,
                            ),
                            title: Text(
                              '${quiz.title} - ${quiz.isSudden ? _t('Sudden Quiz', 'திடீர் வினாடி வினா', 'හදිසි ප්‍රශ්නාවලිය') : _t('Scheduled Quiz', 'திட்டமிட்ட வினாடி வினா', 'නියමිත ප්‍රශ්නාවලිය')}',
                            ),
                            subtitle: Text(
                              '${quiz.subject}\n'
                              '${DateFormat('dd MMM yyyy, h:mm a').format(quiz.startTime)}'
                              ' - ${DateFormat('h:mm a').format(quiz.endTime)}',
                            ),
                            isThreeLine: true,
                            trailing: IconButton(
                              tooltip: _t('Delete', 'நீக்கு', 'මකන්න'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(quiz),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
