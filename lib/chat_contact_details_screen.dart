import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'member_chat_contact.dart';
import 'chat_profile_avatar.dart';
import 'mock_data.dart';

class ChatContactDetailsScreen extends StatelessWidget {
  final MemberChatContact contact;
  final ValueChanged<String> onAction;
  final int mediaCount;
  final bool isBlocked;

  const ChatContactDetailsScreen({
    super.key,
    required this.contact,
    required this.onAction,
    this.mediaCount = 0,
    this.isBlocked = false,
  });

  String _tr(String value) => AppSettings.instance.tr(value);

  int? get _memberId {
    if (!contact.id.startsWith('student:')) return null;
    return int.tryParse(contact.id.split(':').last);
  }

  String? get _phone {
    if (contact.id.startsWith('saved:')) {
      final phone = contact.id.split(':').last;

      if (phone.length == 11 && phone.startsWith('94')) {
        return '0${phone.substring(2)}';
      }

      return phone;
    }

    for (final member in MockDb.members) {
      if (member.id == _memberId) {
        return member.phone;
      }
    }

    return null;
  }

  Widget _action(IconData icon, String label, String action) {
    return Expanded(
      child: OutlinedButton(
        onPressed: isBlocked && action != 'search'
            ? null
            : () => onAction(action),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFF1B9A85), size: 26),
            const SizedBox(height: 8),
            Text(_tr(label)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isGroup = contact.type == ChatContactType.group;
    final phone = _phone;

    final role = switch (contact.type) {
      ChatContactType.teacher => 'Teacher',
      ChatContactType.student => 'Student',
      ChatContactType.group => 'Group Chat',
    };

    return Scaffold(
      appBar: AppBar(title: Text(_tr(isGroup ? 'Group info' : 'Contact info'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          children: [
            Center(
              child: ChatProfileAvatar(
                name: contact.name,
                memberId: _memberId,
                photoBase64: contact.photoBase64,
                isGroup: isGroup,
                radius: 58,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              contact.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              _tr(role),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            if (phone != null && phone.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                phone,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: colors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                _action(Icons.call_outlined, 'Audio', 'audio'),
                const SizedBox(width: 10),
                _action(Icons.videocam_outlined, 'Video', 'video'),
                const SizedBox(width: 10),
                _action(Icons.search, 'Search', 'search'),
              ],
            ),
            const SizedBox(height: 24),
            const Divider(),
            if (!isGroup)
              ListTile(
                leading: const Icon(Icons.phone_outlined),
                title: Text(_tr('Phone number')),
                subtitle: Text(phone ?? _tr('Not available')),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(_tr('Media, links and docs')),
              subtitle: Text('$mediaCount ${_tr('attachments')}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onAction('media'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: Text(_tr('Chat theme')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onAction('theme'),
            ),
            const Divider(),
            if (!isGroup)
              ListTile(
                leading: Icon(
                  isBlocked ? Icons.lock_open : Icons.block,
                  color: Colors.red,
                ),
                title: Text(
                  '${_tr(isBlocked ? 'Unblock' : 'Block')} ${contact.name}',
                  style: const TextStyle(color: Colors.red),
                ),
                onTap: () => onAction('block'),
              ),
          ],
        ),
      ),
    );
  }
}
