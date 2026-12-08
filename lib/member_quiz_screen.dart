import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'quiz_model.dart';

class MemberQuizQuestion {
  final String id;
  final String question;
  final List<String> options;

  MemberQuizQuestion({
    required this.id,
    required this.question,
    required List<String> options,
  }) : options = List.unmodifiable(options);
}

class MemberQuizScreen extends StatefulWidget {
  final QuizModel quiz;
  final List<MemberQuizQuestion> questions;
  final String Function(String, String, String) translate;

  final Future<void> Function(Map<String, int> answers) onSubmit;

  const MemberQuizScreen({
    super.key,
    required this.quiz,
    required this.questions,
    required this.translate,
    required this.onSubmit,
  });

  @override
  State<MemberQuizScreen> createState() => _MemberQuizScreenState();
}

class _MemberQuizScreenState extends State<MemberQuizScreen> {
  static const _teal = Color(0xFF1B9A85);

  final Map<String, int> _answers = {};

  Timer? _timer;

  int _index = 0;

  bool _submitting = false;
  bool _submitted = false;
  bool _confirming = false;

  String _t(String en, String ta, String si) => widget.translate(en, ta, si);

  Duration get _remaining {
    final remaining = widget.quiz.endTime.difference(DateTime.now());

    return remaining.isNegative ? Duration.zero : remaining;
  }

  bool get _canAnswer => widget.quiz.isActive && !_submitting && !_submitted;

  String get _timerText {
    final seconds = _remaining.inSeconds;

    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');

    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:$mm:$ss'
        : '$mm:$ss';
  }

  @override
  void initState() {
    super.initState();

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _submitted) return;

      setState(() {});

      if (widget.quiz.isCompleted) {
        _timer?.cancel();

        if (widget.questions.isNotEmpty) {
          unawaited(_submit());
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _confirmSubmit() async {
    if (_submitting || _submitted || _confirming) {
      return;
    }

    _confirming = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _t(
            'Submit Quiz?',
            'வினாடி வினாவை சமர்ப்பிக்கவா?',
            'ප්‍රශ්නාවලිය ඉදිරිපත් කරන්නද?',
          ),
        ),
        content: Text(
          '${_t('Answered', 'பதிலளித்தவை', 'පිළිතුරු දුන්')}: '
          '${_answers.length}/${widget.questions.length}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_t('Cancel', 'ரத்து செய்', 'අවලංගු කරන්න')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_t('Submit', 'சமர்ப்பி', 'ඉදිරිපත් කරන්න')),
          ),
        ],
      ),
    );

    _confirming = false;

    if (confirmed == true && mounted) {
      await _submit();
    }
  }

  Future<void> _submit() async {
    if (!mounted ||
        _submitting ||
        _submitted ||
        widget.quiz.isUpcoming ||
        widget.questions.isEmpty) {
      return;
    }

    setState(() => _submitting = true);

    try {
      await widget.onSubmit(Map<String, int>.unmodifiable(_answers));

      if (!mounted) return;

      _timer?.cancel();

      setState(() => _submitted = true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t(
              'Could not submit quiz. Please retry.',
              'சமர்ப்பிக்க முடியவில்லை. மீண்டும் முயற்சிக்கவும்.',
              'ඉදිරිපත් කළ නොහැක. නැවත උත්සාහ කරන්න.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Widget _buildQuestionNavigation() {
    final colors = Theme.of(context).colorScheme;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < widget.questions.length; i++)
          ChoiceChip(
            label: Text('${i + 1}'),
            selected: i == _index,
            avatar: _answers.containsKey(widget.questions[i].id)
                ? const Icon(Icons.check_circle, color: _teal, size: 16)
                : null,
            backgroundColor: colors.surfaceContainerLow,
            onSelected: _submitting ? null : (_) => setState(() => _index = i),
          ),
      ],
    );
  }

  Widget _buildQuestion() {
    final question = widget.questions[_index];
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${_index + 1}. ${question.question}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 20),
        for (var i = 0; i < question.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: _answers[question.id] == i
                  ? _teal.withValues(alpha: 0.12)
                  : colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: _answers[question.id] == i
                        ? _teal
                        : colors.outlineVariant,
                  ),
                ),
                leading: Icon(
                  _answers[question.id] == i
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: _answers[question.id] == i
                      ? _teal
                      : colors.onSurfaceVariant,
                ),
                title: Text(question.options[i]),
                onTap: _canAnswer
                    ? () {
                        if (!_canAnswer) return;

                        setState(() {
                          _answers[question.id] = i;
                        });
                      }
                    : null,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSubmitted() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle_outline, color: _teal, size: 76),
            const SizedBox(height: 16),
            Text(
              _t(
                'Quiz submitted successfully',
                'வினாடி வினா சமர்ப்பிக்கப்பட்டது',
                'ප්‍රශ්නාවලිය සාර්ථකව ඉදිරිපත් කරන ලදී',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              '${_t('Answered', 'பதிலளித்தவை', 'පිළිතුරු දුන්')}: '
              '${_answers.length}/${widget.questions.length}',
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(_t('Done', 'முடிந்தது', 'අවසන්')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_submitted) return _buildSubmitted();

    if (widget.questions.isEmpty) {
      return Center(
        child: Text(
          _t(
            'No questions available.',
            'வினாக்கள் கிடைக்கவில்லை.',
            'ප්‍රශ්න නොමැත.',
          ),
        ),
      );
    }

    if (widget.quiz.isUpcoming) {
      return Center(
        child: Text(
          _t(
            'The quiz has not started yet.',
            'வினாடி வினா இன்னும் ஆரம்பிக்கவில்லை.',
            'ප්‍රශ්නාවලිය තවම ආරම්භ වී නැත.',
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.quiz.teacherName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(widget.quiz.subject),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_t('Question', 'வினா', 'ප්‍රශ්නය')} '
                    '${_index + 1}/${widget.questions.length}',
                  ),
                ),
                Text(
                  '${_answers.length}/${widget.questions.length} '
                  '${_t('Answered', 'பதிலளித்தவை', 'පිළිතුරු දුන්')}',
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: _answers.length / widget.questions.length,
              color: _teal,
            ),
            const SizedBox(height: 20),
            _buildQuestionNavigation(),
            const Divider(height: 32),
            _buildQuestion(),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _index > 0 && !_submitting
                        ? () => setState(() => _index--)
                        : null,
                    child: Text(_t('Previous', 'முந்தையது', 'පෙර')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed:
                        _index < widget.questions.length - 1 && !_submitting
                        ? () => setState(() => _index++)
                        : null,
                    child: Text(_t('Next', 'அடுத்து', 'ඊළඟ')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _submitting
                  ? null
                  : widget.quiz.isCompleted
                  ? _submit
                  : _confirmSubmit,
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_outlined),
              label: Text(
                _t(
                  'Submit Quiz',
                  'வினாடி வினாவை சமர்ப்பி',
                  'ප්‍රශ්නාවලිය ඉදිරිපත් කරන්න',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.quiz.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!_submitted)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                children: [
                  Icon(
                    Icons.timer_outlined,
                    color: _remaining.inMinutes < 1 ? Colors.red : _teal,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _timerText,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _remaining.inMinutes < 1 ? Colors.red : _teal,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: SafeArea(child: _buildBody()),
    );
  }
}
