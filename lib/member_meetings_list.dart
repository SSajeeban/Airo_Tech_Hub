import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin/models/app_models.dart';
import 'app_settings.dart';
import 'services/accepted_service.dart';
import 'services/meeting_service.dart';

String _t(String english, String tamil, String sinhala) {
  if (AppSettings.instance.isTamil) return tamil;
  if (AppSettings.instance.isSinhala) return sinhala;
  return english;
}

/// Meetings from every accepted teacher, shown under the calendar.
class MemberMeetingsList extends StatefulWidget {
  const MemberMeetingsList({super.key});

  @override
  State<MemberMeetingsList> createState() => _MemberMeetingsListState();
}

class _MemberMeetingsListState extends State<MemberMeetingsList> {
  late final Stream<List<MeetingModel>> _stream = loadAcceptedTeachers()
      .asStream()
      .asyncExpand(
        (groups) => watchMeetingsForTeachers([
          for (final g in groups) g.teacherEmail,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _t('Meetings', 'கூட்டங்கள்', 'රැස්වීම්'),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: colors.onSurface,
          ),
        ),
        StreamBuilder<List<MeetingModel>>(
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              debugPrint('Member meetings: ${snapshot.error}');
              return note(
                _t(
                  'Could not load meetings.',
                  'கூட்டங்களை ஏற்ற முடியவில்லை.',
                  'රැස්වීම් පූරණය කළ නොහැකි විය.',
                ),
              );
            }
            final meetings = snapshot.data;
            if (meetings == null) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (meetings.isEmpty) {
              return note(
                _t(
                  'No meetings yet.',
                  'இன்னும் கூட்டங்கள் இல்லை.',
                  'තවම රැස්වීම් නැත.',
                ),
              );
            }
            return Column(
              children: [
                for (final m in meetings)
                  Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(top: 8),
                    child: ListTile(
                      leading: const Icon(
                        Icons.videocam_outlined,
                        color: Color(0xFF1B9A85),
                      ),
                      title: Text(m.title),
                      subtitle: Text(
                        DateFormat('dd MMM yyyy, h:mm a')
                            .format(m.scheduledTime),
                      ),
                      trailing: FilledButton(
                        onPressed: () => launchUrl(
                          Uri.parse(m.meetingUrl),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: Text(_t('Join', 'சேர்', 'එක්වන්න')),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
