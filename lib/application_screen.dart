import 'package:material_ui/material_ui.dart';

import 'home_shell.dart';
import 'mock_data.dart';
<<<<<<< Updated upstream
import 'teacher_squares.dart';
=======
import 'services/accepted_service.dart';
>>>>>>> Stashed changes

/// Opens the member dashboard directly (no "Choose an application" page).
class ApplicationScreen extends StatefulWidget {
  final Member member;

  const ApplicationScreen({super.key, required this.member});

  @override
  State<ApplicationScreen> createState() => _ApplicationScreenState();
}

class _ApplicationScreenState extends State<ApplicationScreen> {
<<<<<<< Updated upstream
  late final Future<List<Group>> _groups = loadMemberGroups(widget.member);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Group>>(
      future: _groups,
      builder: (context, snapshot) {
        final groups = snapshot.data;
        if (groups == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        // Chat, notices, meetings and calendar still use the first teacher.
        return HomeShell(
          member: widget.member,
          group: groups.isEmpty
              ? const Group(id: -1, name: '', teacher: '', code: '')
              : groups.first,
        );
      },
=======
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => openHome());
  }

  Future<void> openHome() async {
    setState(() => _error = null);

    try {
      final memberGroups = MockDb.groupsForMember(widget.member);
      final groups = memberGroups.isNotEmpty
          ? memberGroups
          : await loadAcceptedTeachers();
      final group = groups.isNotEmpty
          ? groups.first
          : Group(
              id: widget.member.groupId,
              name: 'Home',
              teacher: '',
              code: '',
            );

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => HomeShell(member: widget.member, group: group),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not open your home page.'),
                  const SizedBox(height: 8),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: openHome,
                    child: const Text('Retry'),
                  ),
                ],
              ),
      ),
>>>>>>> Stashed changes
    );
  }
}
