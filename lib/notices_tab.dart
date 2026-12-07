import 'package:material_ui/material_ui.dart';

import 'mock_data.dart';
import 'app_settings.dart';

class MemberNoticeCard extends StatelessWidget {
  final Notice notice;

  const MemberNoticeCard({super.key, required this.notice});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final translate = AppSettings.instance.tr;
    const teal = Color(0xFF1B9A85);

    return Card(
      elevation: 0,
      color: colors.surface,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.campaign_outlined,
                    color: teal,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    translate('Notice board'),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              translate(notice.title),
              style: TextStyle(
                color: colors.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              translate(notice.body),
              style: TextStyle(
                color: colors.onSurface,
                fontSize: 14,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MemberNoticeBoard extends StatelessWidget {
  final List<Notice> notices;

  const MemberNoticeBoard({super.key, required this.notices});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final translate = AppSettings.instance.tr;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          translate('Notice board'),
          style: TextStyle(
            color: colors.onSurface,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        if (notices.isEmpty)
          Text(
            translate('No notices for you yet.'),
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 14),
          )
        else
          for (final notice in notices) MemberNoticeCard(notice: notice),
      ],
    );
  }
}

class NoticesTab extends StatelessWidget {
  final List<Notice> notices;

  const NoticesTab({super.key, required this.notices});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = constraints.maxWidth < 420 ? 16.0 : 24.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(padding, 18, padding, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: MemberNoticeBoard(notices: notices),
            ),
          ),
        );
      },
    );
  }
}
