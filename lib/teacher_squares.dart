import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin/admin_entry.dart' show AdminEntry;
import 'app_settings.dart';
import 'meetings_tab.dart';
import 'teacher_meetings.dart';
import 'mock_data.dart';
import 'services/accepted_service.dart';
import 'quiz_model.dart';
import 'services/quiz_service.dart';
import 'teachers_screen.dart';

const _teal = Color(0xFF1B9A85);

String _t(String english, String tamil, String sinhala) {
  if (AppSettings.instance.isTamil) return tamil;
  if (AppSettings.instance.isSinhala) return sinhala;
  return english;
}

String signOutLabel() => _t('Sign out', 'வெளியேறு', 'පිටවන්න');

Future<List<Group>> loadMemberGroups(Member member) async {
  final groups = [...MockDb.groupsForMember(member)];
  try {
    groups.addAll(await loadAcceptedTeachers());
  } catch (e) {
    debugPrint('Accepted teachers: $e');
  }
  return groups;
}

Future<void> memberSignOut(BuildContext context) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        _t(
          'Are you sure you want to sign out?',
          'நிச்சயமாக வெளியேற வேண்டுமா?',
          'ඔබට පිටවීමට අවශ්‍ය බව විශ්වාසද?',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(_t('Cancel', 'ரத்து', 'අවලංගු කරන්න')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(signOutLabel()),
        ),
      ],
    ),
  );
  if (confirm != true) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('signed_in_phone');
  await FirebaseAuth.instance.signOut();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const AdminEntry()),
    (route) => false,
  );
}

/// One square for each teacher (admin), plus a "Find teachers" square.
class TeacherSquares extends StatefulWidget {
  final Member member;

  const TeacherSquares({super.key, required this.member});

  @override
  State<TeacherSquares> createState() => _TeacherSquaresState();
}

class _TeacherSquaresState extends State<TeacherSquares> {
  List<Group> _groups = [];

  StreamSubscription<List<Group>>? _teacherSubscription;

  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;

    await _teacherSubscription?.cancel();

    if (!mounted || generation != _loadGeneration) return;

    final localGroups = [...MockDb.groupsForMember(widget.member)];

    setState(() => _groups = localGroups);

    _teacherSubscription = watchAcceptedTeachers().listen(
      (teachers) {
        if (!mounted || generation != _loadGeneration) return;

        final groups = <Group>[
          ...MockDb.groupsForMember(widget.member),
          ...teachers,
        ];

        setState(() => _groups = groups);
      },
      onError: (Object error) {
        if (!mounted || generation != _loadGeneration) return;

        setState(() {
          _groups = [...MockDb.groupsForMember(widget.member)];
        });

        debugPrint('Live accepted teachers: $error');
      },
    );
  }

  @override
  void didUpdateWidget(covariant TeacherSquares oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.member.id != widget.member.id) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _teacherSubscription?.cancel();
    super.dispose();
  }

  void _openTeacher(Group group) {
    // Keep the dashboard's light or dark colours on the new page.
    final theme = Theme.of(context);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: theme,
          child: TeacherSpaceScreen(member: widget.member, group: group),
        ),
      ),
    );
  }

  Future<void> _findTeachers() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const FindTeachersScreen()));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Looks like a search bar; tapping it opens the Find teachers page.
        Material(
          color: colors.surface,
          shape: StadiumBorder(side: BorderSide(color: colors.outlineVariant)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _findTeachers,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  const Icon(Icons.search, color: _teal, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _t(
                        'Find teachers',
                        'ஆசிரியர்களைத் தேடுங்கள்',
                        'ගුරුවරුන් සොයන්න',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_groups.isNotEmpty) ...[
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: width >= 600 ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              for (final group in _groups)
                _Square(
                  icon: Icons.school_outlined,
                  title: group.teacher.isEmpty ? group.name : group.teacher,
                  subtitle: group.teacher.isEmpty ? '' : group.name,
                  onTap: () => _openTeacher(group),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Square extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _Square({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: _teal, size: 34),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Daily activities for the selected teacher and subject.
class TeacherSpaceScreen extends StatefulWidget {
  final Member member;
  final Group group;

  const TeacherSpaceScreen({
    super.key,
    required this.member,
    required this.group,
  });

  @override
  State<TeacherSpaceScreen> createState() => _TeacherSpaceScreenState();
}

class _TeacherSpaceScreenState extends State<TeacherSpaceScreen> {
  StreamSubscription<List<Group>>? _accessSubscription;

  bool _accessLoading = true;
  bool _hasAccess = false;
  bool _accessError = false;

  void _watchAccess() {
    if (widget.group.teacherEmail.trim().isEmpty) {
      _accessLoading = false;
      _hasAccess = true;
      return;
    }

    final teacherEmail = widget.group.teacherEmail.trim().toLowerCase();

    _accessSubscription = watchAcceptedTeachers().listen(
      (teachers) {
        if (!mounted) return;

        setState(() {
          _accessLoading = false;
          _accessError = false;
          _hasAccess = teachers.any(
            (teacher) =>
                teacher.teacherEmail.trim().toLowerCase() == teacherEmail,
          );
        });
      },
      onError: (Object error) {
        if (!mounted) return;

        setState(() {
          _accessLoading = false;
          _hasAccess = false;
          _accessError = true;
        });

        debugPrint('Teacher Space access: $error');
      },
    );
  }

  Widget _buildAccessScreen() {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _t('Daily Activities', 'தினசரி செயல்பாடுகள்', 'දෛනික ක්‍රියාකාරකම්'),
        ),
      ),
      body: Center(
        child: _accessLoading
            ? const CircularProgressIndicator()
            : SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 56,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        _accessError
                            ? _t(
                                'Unable to verify access',
                                'அணுகலைச் சரிபார்க்க முடியவில்லை',
                                'ප්‍රවේශය තහවුරු කළ නොහැක',
                              )
                            : _t(
                                'Access Removed',
                                'அணுகல் நீக்கப்பட்டது',
                                'ප්‍රවේශය ඉවත් කර ඇත',
                              ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _accessError
                            ? _t(
                                'Please check your connection and try again.',
                                'இணைப்பைச் சரிபார்த்து மீண்டும் முயற்சிக்கவும்.',
                                'සම්බන්ධතාවය පරීක්ෂා කර නැවත උත්සාහ කරන්න.',
                              )
                            : _t(
                                'You are no longer a member of this class. Send a new request to join again.',
                                'நீங்கள் இப்போது இந்த வகுப்பின் உறுப்பினர் அல்ல. மீண்டும் இணைய புதிய கோரிக்கையை அனுப்பவும்.',
                                'ඔබ තවදුරටත් මෙම පන්තියේ සාමාජිකයෙකු නොවේ. නැවත එක්වීමට නව ඉල්ලීමක් යවන්න.',
                              ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => Navigator.maybePop(context),
                        child: Text(
                          _t('Go Back', 'திரும்பிச் செல்லவும்', 'ආපසු යන්න'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Timer? _quizStatusTimer;

  @override
  void initState() {
    super.initState();
    _watchAccess();

    if (widget.group.teacherEmail.trim().isNotEmpty) {
      _quizStatusTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _accessSubscription?.cancel();
    _quizStatusTimer?.cancel();
    super.dispose();
  }

  late final Stream<List<QuizModel>> _quizStream = _watchQuizzes();

  Stream<List<QuizModel>> _watchQuizzes() {
    final email = widget.group.teacherEmail.trim();

    if (email.isEmpty) {
      return Stream<List<QuizModel>>.value(<QuizModel>[]).asBroadcastStream();
    }

    return QuizService.instance.watchTeacherQuizzes(email);
  }

  Widget _buildQuizzes() {
    final group = widget.group;

    if (group.teacherEmail.trim().isEmpty) {
      return _message(
        _t(
          'Quiz service is unavailable for this teacher.',
          'இந்த ஆசிரியருக்கான வினாடி வினா சேவை கிடைக்கவில்லை.',
          'මෙම ගුරුවරයා සඳහා ප්‍රශ්නාවලි සේවාව නොමැත.',
        ),
      );
    }

    return StreamBuilder<List<QuizModel>>(
      stream: _quizStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _message(
            _t(
              'Could not load quizzes.',
              'வினாடி வினாக்களைப் பெற முடியவில்லை.',
              'ප්‍රශ්නාවලි ලබාගත නොහැක.',
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final subject = group.name.trim().toLowerCase();

        final quizzes = snapshot.data!.where((quiz) {
          return quiz.subject.trim().toLowerCase() == subject;
        }).toList();

        if (quizzes.isEmpty) {
          return _message(
            _t(
              'No quizzes available yet.',
              'இன்னும் வினாடி வினாக்கள் இல்லை.',
              'තවම ප්‍රශ්නාවලි නොමැත.',
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final quiz in quizzes) _quizCard(quiz)],
        );
      },
    );
  }

  Widget _quizCard(QuizModel quiz) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.quiz_outlined, color: _teal),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  quiz.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      DateFormat('dd MMM yyyy')
                          .format(quiz.startTime.toLocal()),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 11),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('h:mm a').format(quiz.startTime.toLocal()),
                      style: const TextStyle(
                        fontSize: 11,
                        color: _teal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '- ${DateUtils.isSameDay(quiz.startTime.toLocal(), quiz.endTime.toLocal()) ? '' : DateFormat('dd MMM yyyy, ').format(quiz.endTime.toLocal())}${DateFormat('h:mm a').format(quiz.endTime.toLocal())}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 11, color: _teal),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(quiz.subject, style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                avatar: Icon(
                  quiz.isSudden
                      ? Icons.bolt_outlined
                      : Icons.event_note_outlined,
                  size: 18,
                ),
                label: Text(
                  quiz.isSudden
                      ? _t(
                          'Sudden Quiz',
                          'திடீர் வினாடி வினா',
                          'හදිසි ප්‍රශ්නාවලිය',
                        )
                      : _t(
                          'Scheduled Quiz',
                          'திட்டமிட்ட வினாடி வினா',
                          'නියමිත ප්‍රශ්නාවලිය',
                        ),
                ),
              ),
              Chip(
                avatar: Icon(
                  quiz.isCompleted
                      ? Icons.check_circle_outline
                      : quiz.isActive
                      ? Icons.play_circle_outline
                      : Icons.schedule,
                  size: 18,
                  color: quiz.isActive ? _teal : colors.onSurfaceVariant,
                ),
                label: Text(
                  quiz.isCompleted
                      ? _t(
                          'Quiz ended',
                          'வினாடி வினா முடிந்தது',
                          'ප්‍රශ්නාවලිය අවසන්',
                        )
                      : quiz.isActive
                      ? _t(
                          'Live now',
                          'இப்போது நடைபெறுகிறது',
                          'දැන් ක්‍රියාත්මකයි',
                        )
                      : _t('Upcoming', 'வரவிருக்கிறது', 'ඉදිරියේදී'),
                ),
              ),
            ],
          ),
          if (quiz.isActive) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: null,
                icon: const Icon(Icons.play_arrow),
                label: Text(
                  _t(
                    'Start Quiz',
                    'வினாடி வினாவை ஆரம்பி',
                    'ප්‍රශ්නාවලිය ආරම්භ කරන්න',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _t(
                'Question service is not connected yet.',
                'வினா சேவை இன்னும் இணைக்கப்படவில்லை.',
                'ප්‍රශ්න සේවාව තවම සම්බන්ධ කර නැත.',
              ),
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ],
          if (quiz.description.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(quiz.description),
          ],
        ],
      ),
    );
  }

  Widget _section({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey<String>(
            'daily-activity-${widget.group.id}-${icon.codePoint}',
          ),
          initiallyExpanded: false,
          maintainState: true,
          controlAffinity: ListTileControlAffinity.leading,
          iconColor: _teal,
          collapsedIconColor: _teal,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Row(
            children: [
              Icon(icon, color: _teal, size: 21),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(24),
                ),
              ),
              child: child,
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 13,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_accessLoading || !_hasAccess) {
      return _buildAccessScreen();
    }

    final group = widget.group;

    final events = MockDb.eventsForGroup(group.id).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _t('Daily Activities', 'தினசரி செயல்பாடுகள்', 'දෛනික ක්‍රියාකාරකම්'),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _teal,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 25,
                      backgroundColor: Colors.white,
                      child: Icon(
                        Icons.school_outlined,
                        color: _teal,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.teacher.isEmpty ? group.name : group.teacher,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (group.teacher.isNotEmpty)
                            Text(
                              group.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Daily date selection.
              _section(
                icon: Icons.folder_outlined,
                title: _t(
                  'Files & Documents',
                  'கோப்புகள் மற்றும் ஆவணங்கள்',
                  'ගොනු සහ ලේඛන',
                ),
                child: _message(
                  _t(
                    'File service is not connected yet.',
                    'கோப்பு சேவை இன்னும் இணைக்கப்படவில்லை.',
                    'ගොනු සේවාව තවම සම්බන්ධ කර නැත.',
                  ),
                ),
              ),

              _section(
                icon: Icons.schedule,
                title: _t('Class Schedule', 'வகுப்பு அட்டவணை', 'පන්ති කාලසටහන'),
                child: events.isEmpty
                    ? _message(
                        _t(
                          'No classes scheduled yet.',
                          'இன்னும் வகுப்புகள் திட்டமிடப்படவில்லை.',
                          'තවම පන්ති නියම කර නැත.',
                        ),
                      )
                    : Column(
                        children: [
                          for (final event in events)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.access_time,
                                color: _teal,
                              ),
                              title: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: Text(event.title)),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        DateFormat('dd MMM yyyy')
                                            .format(event.date),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${event.startTime} - ${event.endTime}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: _teal,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              subtitle: Text(event.description),
                            ),
                        ],
                      ),
              ),

              _section(
                icon: Icons.videocam_outlined,
                title: _t(
                  'Scheduled Meetings',
                  'திட்டமிடப்பட்ட கூட்டங்கள்',
                  'නියමිත රැස්වීම්',
                ),
                child: group.teacherEmail.isNotEmpty
                    ? TeacherMeetings(
                        teacherEmail: group.teacherEmail,
                        embedded: true,
                      )
                    : SizedBox(
                        height: 260,
                        child: MeetingsTab(
                          memberName: widget.member.name,
                          groupId: group.id,
                          isTamil: AppSettings.instance.isTamil,
                        ),
                      ),
              ),

              _section(
                icon: Icons.quiz_outlined,
                title: _t('Quiz', 'வினாடி வினா', 'ප්‍රශ්නාවලිය'),
                child: _buildQuizzes(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
