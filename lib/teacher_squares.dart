import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin/admin_entry.dart' show AdminEntry;
import 'app_settings.dart';
import 'meetings_tab.dart';
import 'teacher_meetings.dart';
import 'mock_data.dart';
import 'services/accepted_service.dart';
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final groups = await loadMemberGroups(widget.member);
    if (mounted) setState(() => _groups = groups);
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
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const FindTeachersScreen()),
    );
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
                  title: group.name,
                  subtitle: group.teacher,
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

/// One teacher's page: files, documents and meetings.
class TeacherSpaceScreen extends StatelessWidget {
  final Member member;
  final Group group;

  const TeacherSpaceScreen({
    super.key,
    required this.member,
    required this.group,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Files and documents are not connected to a data source yet.
    Widget empty(String text) => Center(
      child: Text(text, style: TextStyle(color: colors.onSurfaceVariant)),
    );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            group.teacher.isEmpty
                ? group.name
                : '${group.name} · ${group.teacher}',
          ),
          bottom: TabBar(
            tabs: [
              Tab(text: _t('Files', 'கோப்புகள்', 'ගොනු')),
              Tab(text: _t('Docs', 'ஆவணங்கள்', 'ලේඛන')),
              Tab(text: _t('Meetings', 'கூட்டங்கள்', 'රැස්වීම්')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            empty(_t('No files yet.', 'இன்னும் கோப்புகள் இல்லை.', 'තවම ගොනු නැත.')),
            empty(_t('No documents yet.', 'இன்னும் ஆவணங்கள் இல்லை.', 'තවම ලේඛන නැත.')),
            if (group.teacherEmail.isNotEmpty)
              TeacherMeetings(teacherEmail: group.teacherEmail)
            else
              MeetingsTab(
                memberName: member.name,
                groupId: group.id,
                isTamil: AppSettings.instance.isTamil,
              ),
          ],
        ),
      ),
    );
  }
}
