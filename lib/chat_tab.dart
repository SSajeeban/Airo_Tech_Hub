import 'chat_bell.dart';
import 'chat_group_store.dart';
import 'new_chat_group_screen.dart';
import 'chat_group_details_screen.dart';

import 'chat_contacts_screen.dart';

import 'package:material_ui/material_ui.dart';

import 'admin/core/constants/app_icons.dart';
import 'app_settings.dart';
import 'mock_data.dart';
import 'member_chat_contact.dart';
import 'chat_profile_avatar.dart';
import 'chat_contact_store.dart';
import 'new_chat_contact_screen.dart';
import 'member_chat_screen.dart';
import 'mock_chat_store.dart';
import 'services/accepted_service.dart';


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
  List<SavedChatContact> _savedContacts = [];
  List<SavedChatGroup> _savedGroups = [];
  List<Group> _acceptedTeachers = [];

  @override
  void initState() {
    super.initState();
    _loadAcceptedTeachers();
    _loadSavedGroups();
    _loadSavedContacts();
  }

  @override
  void didUpdateWidget(ChatTab oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.memberId != widget.memberId ||
        oldWidget.group?.id != widget.group?.id) {
      _savedGroups = [];
      _loadSavedGroups();
    }
    if (oldWidget.memberId != widget.memberId) {
      _savedContacts = [];
      _loadSavedContacts();
    }
  }

  Future<void> _loadAcceptedTeachers() async {
    try {
      final teachers = await loadAcceptedTeachers();
      if (!mounted) return;
      final groupId = widget.group?.id;
      if (groupId != null) {
        for (final t in teachers) {
          MockChatStore.instance.startFirebaseSync(
            teacherEmail: t.teacherEmail,
            groupId: groupId,
          );
        }
      }
      setState(() => _acceptedTeachers = teachers);
    } catch (e) {
      debugPrint('Accepted teachers: $e');
    }
  }

  Future<void> _loadSavedContacts() async {
    final memberId = widget.memberId;
    if (memberId == null) return;

    try {
      final contacts = await ChatContactStore.load(memberId);

      if (!mounted || widget.memberId != memberId) return;

      setState(() => _savedContacts = contacts);
    } catch (_) {
      if (!mounted || widget.memberId != memberId) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_tr('Could not load contacts'))));
    }
  }

  Future<void> _loadSavedGroups() async {
    final memberId = widget.memberId;
    final classGroupId = widget.group?.id;

    if (memberId == null || classGroupId == null) return;

    try {
      final groups = await ChatGroupStore.load(
        memberId: memberId,
        classGroupId: classGroupId,
      );

      if (!mounted ||
          widget.memberId != memberId ||
          widget.group?.id != classGroupId) {
        return;
      }

      setState(() => _savedGroups = groups);
    } catch (_) {
      if (!mounted ||
          widget.memberId != memberId ||
          widget.group?.id != classGroupId) {
        return;
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_tr('Could not load groups'))));
    }
  }

  List<MemberChatContact> _allContacts({
    required int memberId,
    required Group group,
  }) {
    return [
      ...MemberChatContact.forGroup(memberId: memberId, group: group),
      ..._acceptedTeachers.map(
        (t) => MemberChatContact(
          id: 'fbteacher:${t.teacherEmail}',
          name: t.teacher.isEmpty ? t.teacherEmail : t.teacher,
          type: ChatContactType.teacher,
        ),
      ),
      ..._savedGroups.map(
        (savedGroup) => MemberChatContact(
          id: savedGroup.id,
          name: savedGroup.name,
          photoBase64: savedGroup.photoBase64,
          type: ChatContactType.group,
        ),
      ),
      ..._savedContacts.map(
        (contact) => MemberChatContact(
          id: 'saved:${contact.phone}',
          name: contact.name,
          type: ChatContactType.student,
        ),
      ),
    ];
  }

  Future<void> _openNewContact() async {
    final memberId = widget.memberId;
    if (memberId == null) return;

    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: Theme.of(context),
          child: NewChatContactScreen(memberId: memberId),
        ),
      ),
    );

    if (!mounted || saved != true) return;

    await _loadSavedContacts();

    if (!mounted) return;

    setState(() => _filter = 'All');

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr('Contact saved'))));
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);
    const filters = ['All', 'Unread', 'Teachers', 'Groups', 'Channels'];
    final colors = Theme.of(context).colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _tr('Chat'),
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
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
          child: Align(
            alignment: Alignment.centerLeft,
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
        ),
        if (widget.onOpenAiTeacher != null)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 5,
            ),
            leading: Container(
              width: 50,
              height: 50,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF1B9A85), Color(0xFF6366F1)],
                ),
              ),
              child: const Icon(
                Icons.auto_awesome,
                color: Colors.white,
                size: 26,
              ),
            ),
            title: Text(
              'Airo AI Teacher',
              style: TextStyle(
                color: colors.onSurface,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              _tr('Ask AI Teacher'),
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
            ),
            onTap: widget.onOpenAiTeacher,
          ),
        const SizedBox(height: 12),
        Expanded(
          child: ListenableBuilder(
            listenable: MockChatStore.instance,
            builder: (context, child) {
              final memberId = widget.memberId;
              final group = widget.group;
              if (memberId == null || group == null) {
                return const SizedBox.shrink();
              }

              final store = MockChatStore.instance;
              final contacts = _allContacts(memberId: memberId, group: group);

              final chats = contacts.where((contact) {
                if (!contact.name.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                )) {
                  return false;
                }

                if (_filter == 'Teachers' &&
                    contact.type != ChatContactType.teacher) {
                  return false;
                }

                if (_filter == 'Groups' &&
                    contact.type != ChatContactType.group) {
                  return false;
                }

                if (_filter == 'Unread' || _filter == 'Channels') return false;

                return true;
              }).toList();

              List<MemberChatMessage> messagesFor(MemberChatContact contact) {
                return store.messagesFor(
                  groupId: group.id,
                  viewerId: memberId,
                  conversationId: store.conversationKey(
                    memberId: memberId,
                    contactId: contact.id,
                  ),
                );
              }

              chats.sort((a, b) {
                final aMessages = messagesFor(a);
                final bMessages = messagesFor(b);

                final aTime = aMessages.isEmpty
                    ? 0
                    : aMessages.last.sentAt.millisecondsSinceEpoch;

                final bTime = bMessages.isEmpty
                    ? 0
                    : bMessages.last.sentAt.millisecondsSinceEpoch;

                return bTime.compareTo(aTime);
              });

              final wanted = ChatHub.instance.pending;
              if (wanted != null) {
                for (final c in contacts) {
                  if (c.id.toLowerCase() != 'fbteacher:$wanted') continue;
                  ChatHub.instance.pending = null;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _openConversation(c);
                  });
                  break;
                }
              }

              if (chats.isEmpty) {
                return Center(
                  child: Text(
                    _tr('No matching chats'),
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: chats.length,
                itemBuilder: (context, index) {
                  final contact = chats[index];
                  final messages = messagesFor(contact);
                  final last = messages.isEmpty ? null : messages.last;

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 5,
                    ),
                    leading: ChatProfileAvatar(
                      key: ValueKey(contact.id),
                      name: contact.name,
                      photoBase64: contact.photoBase64,
                      memberId: contact.id.startsWith('student:')
                          ? int.tryParse(contact.id.split(':').last)
                          : null,
                      isGroup: contact.type == ChatContactType.group,
                      radius: 25,
                    ),
                    title: Text(
                      contact.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      last?.content ?? _tr('Start a conversation'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                    trailing: ChatTrailing(
                      email: contact.id.startsWith('fbteacher:')
                          ? contact.id.substring(10)
                          : null,
                      time: last?.sentAt,
                    ),
                    onTap: () => _openConversation(contact),
                  );
                },
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Align(
            alignment: Alignment.centerRight,
            child: FloatingActionButton(
              heroTag: 'member_chat_add',
              backgroundColor: teal,
              foregroundColor: Colors.white,
              tooltip: _tr('New chat'),
              onPressed: _showAddMenu,
              child: const Icon(Icons.add, size: 28),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openAllContacts() async {
    final memberId = widget.memberId;
    if (memberId == null) return;

    final selected = await Navigator.of(context).push<SavedChatContact>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: Theme.of(context),
          child: ChatContactsScreen(memberId: memberId),
        ),
      ),
    );

    if (!mounted || widget.memberId != memberId) return;

    await _loadSavedContacts();

    if (!mounted || widget.memberId != memberId) return;

    setState(() {
      _filter = 'All';
      _searchQuery = '';
    });

    if (selected != null) {
      await _openConversation(
        MemberChatContact(
          id: 'saved:${selected.phone}',
          name: selected.name,
          type: ChatContactType.student,
        ),
      );
    }
  }

  Future<void> _openNewGroup() async {
    final memberId = widget.memberId;
    final classGroupId = widget.group?.id;

    if (memberId == null || classGroupId == null) return;

    final members = await Navigator.of(context).push<List<SavedChatContact>>(
      MaterialPageRoute(builder: (_) => NewChatGroupScreen(memberId: memberId)),
    );

    if (!mounted ||
        widget.memberId != memberId ||
        widget.group?.id != classGroupId ||
        members == null ||
        members.isEmpty) {
      return;
    }

    final created = await Navigator.of(context).push<SavedChatGroup>(
      MaterialPageRoute(
        builder: (_) => ChatGroupDetailsScreen(
          memberId: memberId,
          classGroupId: classGroupId,
          members: members,
        ),
      ),
    );

    if (!mounted ||
        widget.memberId != memberId ||
        widget.group?.id != classGroupId) {
      return;
    }

    await _loadSavedGroups();

    if (!mounted ||
        widget.memberId != memberId ||
        widget.group?.id != classGroupId ||
        created == null) {
      return;
    }

    setState(() {
      _filter = 'Groups';
    });

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(_tr('Group created successfully'))));

    await _openConversation(
      MemberChatContact(
        id: created.id,
        name: created.name,
        photoBase64: created.photoBase64,
        type: ChatContactType.group,
      ),
    );
  }

  Future<void> _showAddMenu() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.group_add),
                title: Text(_tr('New group')),
                onTap: () => Navigator.pop(sheetContext, 'group'),
              ),
              ListTile(
                leading: const Icon(Icons.person_add),
                title: Text(_tr('New contact')),
                onTap: () => Navigator.pop(sheetContext, 'contact'),
              ),
              ListTile(
                leading: const Icon(Icons.contacts),
                title: Text(_tr('All contacts')),
                onTap: () => Navigator.pop(sheetContext, 'contacts'),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );

    if (!mounted || selected == null) return;

    if (selected == 'group') {
      await _openNewGroup();
      return;
    }

    if (selected == 'contact') {
      await _openNewContact();
      return;
    }

    if (selected == 'contacts') {
      await _openAllContacts();
      return;
    }

    if (selected == 'chat') {
      _showNewChatContacts();
      return;
    }

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr('Coming soon'))));
  }

  Future<void> _openConversation(MemberChatContact contact) async {
    final memberId = widget.memberId;
    final group = widget.group;

    if (!mounted || memberId == null || group == null) {
      return;
    }

    if (contact.id.startsWith('fbteacher:')) {
      ChatHub.instance.open(contact.id.substring(10));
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
            forwardContactsProvider: () {
              if (!mounted ||
                  widget.memberId != memberId ||
                  widget.group?.id != group.id) {
                return <MemberChatContact>[];
              }

              return _allContacts(memberId: memberId, group: group);
            },
          ),
        ),
      ),
    );

    ChatHub.instance.close();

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

    final contacts = _allContacts(memberId: memberId, group: group);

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

                                return ListTile(
                                  leading: ChatProfileAvatar(
                                    key: ValueKey(contact.id),
                                    name: contact.name,
                                    photoBase64: contact.photoBase64,
                                    memberId: contact.id.startsWith('student:')
                                        ? int.tryParse(
                                            contact.id.split(':').last,
                                          )
                                        : null,
                                    isGroup:
                                        contact.type == ChatContactType.group,
                                    radius: 25,
                                  ),
                                  title: Text(contact.name),
                                  subtitle: Text(
                                    contact.id.startsWith('saved:')
                                        ? '+${contact.id.split(':').last}'
                                        : _tr(role),
                                  ),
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
}
