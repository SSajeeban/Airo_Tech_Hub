import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin/models/app_models.dart';
import 'app_settings.dart';
import 'services/meeting_service.dart';

String _t(String english, String tamil, String sinhala) {
  if (AppSettings.instance.isTamil) return tamil;
  if (AppSettings.instance.isSinhala) return sinhala;
  return english;
}

/// The meetings one teacher has published.
class TeacherMeetings extends StatefulWidget {
  final String teacherEmail;

  const TeacherMeetings({super.key, required this.teacherEmail});

  @override
  State<TeacherMeetings> createState() => _TeacherMeetingsState();
}

class _TeacherMeetingsState extends State<TeacherMeetings> {
  late final Stream<List<MeetingModel>> _stream =
      watchTeacherMeetings(widget.teacherEmail);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget message(String text) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      ),
    );

    return StreamBuilder<List<MeetingModel>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('Teacher meetings: ${snapshot.error}');
          return message(
            _t(
              'Could not load meetings.',
              'கூட்டங்களை ஏற்ற முடியவில்லை.',
              'රැස්වීම් පූරණය කළ නොහැකි විය.',
            ),
          );
        }
        final meetings = snapshot.data;
        if (meetings == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (meetings.isEmpty) {
          return message(
            _t(
              'No meetings yet.',
              'இன்னும் கூட்டங்கள் இல்லை.',
              'තවම රැස්වීම් නැත.',
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: meetings.length,
          itemBuilder: (context, i) {
            final m = meetings[i];
            return Card(
              child: ListTile(
                leading: const Icon(
                  Icons.videocam_outlined,
                  color: Color(0xFF1B9A85),
                ),
                title: Text(m.title),
                subtitle: Text(
                  DateFormat('dd MMM yyyy, h:mm a').format(m.scheduledTime),
                ),
                trailing: FilledButton(
                  onPressed: () => launchUrl(
                    Uri.parse(m.meetingUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text(_t('Join', 'சேர்', 'එක්වන්න')),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
