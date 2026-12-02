import 'package:material_ui/material_ui.dart';

import 'home_shell.dart';
import 'mock_data.dart';
import 'teacher_squares.dart';

/// Opens the member dashboard directly (no "Choose an application" page).
class ApplicationScreen extends StatefulWidget {
  final Member member;

  const ApplicationScreen({super.key, required this.member});

  @override
  State<ApplicationScreen> createState() => _ApplicationScreenState();
}

class _ApplicationScreenState extends State<ApplicationScreen> {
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
    );
  }
}
