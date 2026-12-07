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
  final DateTime? selectedDate;
  final bool embedded;

  const TeacherMeetings({
    super.key,
    required this.teacherEmail,
    this.selectedDate,
    this.embedded = false,
  });

  @override
  State<TeacherMeetings> createState() => _TeacherMeetingsState();
}

class _TeacherMeetingsState extends State<TeacherMeetings> {
  late final Stream<List<MeetingModel>> _stream = watchTeacherMeetings(
    widget.teacherEmail,
  );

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
        final meetings = snapshot.data?.where(
          (meeting) {
            final date = widget.selectedDate;
            return date == null ||
                DateUtils.isSameDay(meeting.scheduledTime.toLocal(), date);
          },
        ).toList()?..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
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
          shrinkWrap: widget.embedded,
          physics: widget.embedded
              ? const NeverScrollableScrollPhysics()
              : null,
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: meetings.length,
          itemBuilder: (context, i) {
            final m = meetings[i];
            final start = m.scheduledTime.toLocal();
            final end = start.add(Duration(minutes: m.durationMinutes));

            const teal = Color(0xFF1B9A85);

            final dateText = DateFormat('dd MMM yyyy').format(start);
            final startText = DateFormat('h:mm a').format(start);
            final endText = DateUtils.isSameDay(start, end)
                ? DateFormat('h:mm a').format(end)
                : DateFormat('dd MMM, h:mm a').format(end);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.outlineVariant),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(left: BorderSide(color: teal, width: 4)),
                ),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.title,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: colors.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                m.groupName,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: teal.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.videocam_outlined,
                            color: teal,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 14,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                dateText,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.onSurface,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.access_time,
                                color: teal,
                                size: 15,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '$startText - $endText',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: teal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: teal,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => launchUrl(
                          Uri.parse(m.meetingUrl),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: const Icon(Icons.videocam_outlined, size: 18),
                        label: Text(
                          _t(
                            'Join Meeting',
                            'கூட்டத்தில் இணையுங்கள்',
                            'රැස්වීමට එක්වන්න',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
