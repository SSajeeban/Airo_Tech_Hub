import 'package:material_ui/material_ui.dart';

import 'admin/core/constants/app_icons.dart';
import 'app_settings.dart';
import 'mock_data.dart';
import 'member_chat_contact.dart';
import 'member_chat_screen.dart';

enum _PresenceStatus {
  online,
  available,
  busy,
  doNotDisturb,
  beRightBack,
  appearAway,
  appearOffline,
  reset,
}

class ChatTab extends StatefulWidget {
  final String memberName;

  final int? memberId;
  final Group? group;
  final VoidCallback? onOpenAiTeacher;

  const ChatTab({
    super.key,
    required this.memberName,
    this.memberId,
    this.group,
    this.onOpenAiTeacher,
  });

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  String _tr(String value) => AppSettings.instance.tr(value);
  String _filter = 'All';
  String _searchQuery = '';
  _PresenceStatus _presenceStatus = _PresenceStatus.online;
  bool _isPresenceMenuOpen = false;

  static const _presenceStatuses = [
    _PresenceStatus.online,
    _PresenceStatus.available,
    _PresenceStatus.busy,
    _PresenceStatus.doNotDisturb,
    _PresenceStatus.beRightBack,
    _PresenceStatus.appearAway,
    _PresenceStatus.appearOffline,
  ];

  String _statusLabel(_PresenceStatus status) => switch (status) {
    _PresenceStatus.online => _tr('Online'),
    _PresenceStatus.available => _tr('Available'),
    _PresenceStatus.busy => _tr('Busy'),
    _PresenceStatus.doNotDisturb => _tr('Do not disturb'),
    _PresenceStatus.beRightBack => _tr('Be right back'),
    _PresenceStatus.appearAway => _tr('Appear away'),
    _PresenceStatus.appearOffline => _tr('Appear offline'),
    _PresenceStatus.reset => _tr('Reset status'),
  };

  Color _statusColor(_PresenceStatus status) => switch (status) {
    _PresenceStatus.online ||
    _PresenceStatus.available => const Color(0xFF00B884),
    _PresenceStatus.busy ||
    _PresenceStatus.doNotDisturb => const Color(0xFFFF303B),
    _PresenceStatus.beRightBack ||
    _PresenceStatus.appearAway => const Color(0xFFFFB400),
    _PresenceStatus.appearOffline ||
    _PresenceStatus.reset => const Color(0xFF94A3B8),
  };

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);
    const filters = ['All', 'Unread', 'Teachers', 'Groups'];
    final colors = Theme.of(context).colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Row(
            children: [
              Text(
                _tr('Chat'),
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              IconButton(
                tooltip: _tr('Groups'),
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _filter = 'Groups'),
                icon: Icon(
                  AppIcons.groups,
                  color: _filter == 'Groups' ? teal : colors.onSurfaceVariant,
                ),
              ),
              IconButton(
                tooltip: _tr('New chat'),
                visualDensity: VisualDensity.compact,
                onPressed: _showNewChatContacts,
                icon: Icon(
                  AppIcons.conversation,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            onChanged: (value) => setState(() => _searchQuery = value.trim()),
            decoration: InputDecoration(
              hintText: _tr('Search chats'),
              prefixIcon: const Icon(AppIcons.search),
              filled: true,
              fillColor: colors.surfaceContainerHighest,
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Material(
                      color: _filter == f
                          ? teal
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => setState(() => _filter = f),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            _tr(f),
                            style: TextStyle(
                              color: _filter == f
                                  ? Colors.white
                                  : colors.onSurface,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (widget.onOpenAiTeacher != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Material(
              color: teal.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                leading: Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF1B9A85), Color(0xFF6366F1)],
                    ),
                  ),
                  child: const Icon(Icons.auto_awesome, color: Colors.white),
                ),
                title: const Text(
                  'Airo AI Teacher',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(_tr('Ask AI Teacher')),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.onOpenAiTeacher,
              ),
            ),
          ),
        Divider(height: 24, color: colors.outlineVariant),
        Expanded(
          child: Center(
            child: Text(
              _filter == 'All'
                  ? (_searchQuery.isEmpty
                        ? _tr('No chats yet. Start a conversation.')
                        : _tr('No matching chats'))
                  : _tr('Nothing in this section yet.'),
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                _buildAvatar(teal, showStatusDot: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.memberName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _statusLabel(_presenceStatus),
                        style: TextStyle(
                          color: colors.brightness == Brightness.dark
                              ? colors.onSurface
                              : Colors.black,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<_PresenceStatus>(
                  tooltip: _tr('Change status'),
                  initialValue: _presenceStatus,
                  onOpened: () => setState(() => _isPresenceMenuOpen = true),
                  onCanceled: () => setState(() => _isPresenceMenuOpen = false),
                  onSelected: (status) => setState(() {
                    _isPresenceMenuOpen = false;
                    _presenceStatus = status == _PresenceStatus.reset
                        ? _PresenceStatus.online
                        : status;
                  }),
                  itemBuilder: _buildPresenceMenu,
                  icon: Icon(
                    _isPresenceMenuOpen
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openConversation(MemberChatContact contact) async {
    final memberId = widget.memberId;
    final group = widget.group;

    if (!mounted || memberId == null || group == null) {
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: Theme.of(context),
          child: MemberChatScreen(
            memberId: memberId,
            groupId: group.id,
            memberName: widget.memberName,
            contact: contact,
          ),
        ),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  void _showNewChatContacts() {
    final memberId = widget.memberId;
    final group = widget.group;

    if (memberId == null || group == null) {
      return;
    }

    final contacts = MemberChatContact.forGroup(
      memberId: memberId,
      group: group,
    );

    String query = '';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, updateSheet) {
            final filtered = contacts.where((contact) {
              return contact.name.toLowerCase().contains(query.toLowerCase());
            }).toList();

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.60,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _tr('New chat'),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        onChanged: (value) {
                          updateSheet(() => query = value.trim());
                        },
                        decoration: InputDecoration(
                          hintText: _tr('Search contacts'),
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(child: Text(_tr('No contacts found')))
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final contact = filtered[index];

                                final role = switch (contact.type) {
                                  ChatContactType.teacher => 'Teacher',
                                  ChatContactType.student => 'Student',
                                  ChatContactType.group => 'Group Chat',
                                };

                                final icon = switch (contact.type) {
                                  ChatContactType.teacher => Icons.school,
                                  ChatContactType.student => Icons.person,
                                  ChatContactType.group => Icons.groups,
                                };

                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFF1B9A85)
                                        .withValues(alpha: 0.12),
                                    child: Icon(
                                      icon,
                                      color: const Color(0xFF1B9A85),
                                    ),
                                  ),
                                  title: Text(contact.name),
                                  subtitle: Text(_tr(role)),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () {
                                    Navigator.pop(sheetContext);
                                    _openConversation(contact);
                                  },
                                );
                              },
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

  Widget _buildAvatar(Color teal, {bool showStatusDot = false}) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: 24,
          backgroundColor: teal.withValues(alpha: 0.14),
          child: Text(
            widget.memberName.isNotEmpty
                ? widget.memberName[0].toUpperCase()
                : 'S',
            style: TextStyle(color: teal, fontWeight: FontWeight.w700),
          ),
        ),
        if (showStatusDot)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                shape: BoxShape.circle,
              ),
              child: _statusDot(_presenceStatus, size: 12),
            ),
          ),
      ],
    );
  }

  Widget _statusDot(_PresenceStatus status, {required double size}) {
    final color = _statusColor(status);
    if (status == _PresenceStatus.doNotDisturb) {
      return Icon(Icons.do_not_disturb_on, color: color, size: size + 4);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  List<PopupMenuEntry<_PresenceStatus>> _buildPresenceMenu(
    BuildContext context,
  ) {
    final colors = Theme.of(context).colorScheme;

    return [
      PopupMenuItem<_PresenceStatus>(
        enabled: false,
        height: 76,
        child: Row(
          children: [
            _buildAvatar(const Color(0xFF1B9A85), showStatusDot: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.memberName,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _tr('Member'),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(height: 8),
      for (final status in _presenceStatuses)
        PopupMenuItem<_PresenceStatus>(
          value: status,
          height: 52,
          child: Row(
            children: [
              _statusDot(status, size: 20),
              const SizedBox(width: 14),
              Expanded(child: Text(_statusLabel(status))),
              if (_presenceStatus == status)
                const Icon(Icons.check, color: Color(0xFF1B9A85), size: 20)
              else
                Icon(
                  Icons.chevron_right,
                  color: colors.onSurfaceVariant,
                  size: 20,
                ),
            ],
          ),
        ),
      const PopupMenuDivider(height: 8),
      PopupMenuItem<_PresenceStatus>(
        value: _PresenceStatus.reset,
        height: 44,
        child: Text(
          _tr('Reset status'),
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      ),
    ];
  }
}
