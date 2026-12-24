import 'package:intl/intl.dart';

import 'chat_bell.dart';
import 'airo_history.dart';
import 'admin/core/services/admin_ai_history.dart';
import 'app_lock.dart';
import 'chat_settings_store.dart';
import 'chat_block_store.dart';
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
  final VoidCallback? onOpenMetaAiChat;
  final String? adminAiHistoryId;
  final VoidCallback? onOpenAiTeacher;
  final Future<void> Function(
    List<MemberChatContact> Function() contactsProvider,
  )?
  onOpenAiTeacherWithContacts;
  final List<MemberChatContact> Function()? contactsProvider;
  final int? Function(MemberChatContact contact)? groupIdProvider;
  final String? Function(MemberChatContact contact)? conversationIdProvider;
  final Future<void> Function(MemberChatContact contact)? onOpenConversation;
  final Future<void> Function()? onNewChatMenu;
  final String Function(String value)? translate;
  final String? filterKeyPrefix;
  final bool useSelectionToolbarForChatActions;
  final String? notificationContactId;
  final VoidCallback? onNotificationConsumed;

  const ChatTab({
    super.key,
    required this.memberName,
    this.memberId,
    this.group,
    this.onOpenMetaAiChat,
    this.adminAiHistoryId,
    this.onOpenAiTeacher,
    this.onOpenAiTeacherWithContacts,
    this.contactsProvider,
    this.groupIdProvider,
    this.conversationIdProvider,
    this.onOpenConversation,
    this.onNewChatMenu,
    this.translate,
    this.filterKeyPrefix,
    this.useSelectionToolbarForChatActions = false,
    this.notificationContactId,
    this.onNotificationConsumed,
  });

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  String _tr(String value) =>
      widget.translate?.call(value) ?? AppSettings.instance.tr(value);
  final Map<String, MemberChatContact> _selectedChats = {};
  bool get _selectionMode => _selectedChats.isNotEmpty || _aiSelected;
  bool _busy = false;
  List<MemberChatContact> _visibleChats = [];
  bool _aiVisible = false;
  void _select(MemberChatContact contact) {
    if (_busy) return;
    setState(() {
      if (_selectedChats.containsKey(contact.id)) {
        _selectedChats.remove(contact.id);
      } else {
        _selectedChats[contact.id] = contact;
      }
    });
  }

  Future<void> _batch(String action) async {
    if (_busy) return;
    final contacts = _selectedChats.values.toList();
    final ai = _aiSelected;
    final member = widget.memberId;
    final group = widget.group?.id;
    setState(() => _busy = true);
    try {
      for (final contact in contacts) {
        if (!mounted ||
            widget.memberId != member ||
            widget.group?.id != group) {
          return;
        }
        if (action == 'delete') {
          await _deleteConversation(contact);
        } else {
          await _toggleFlag(contact, action);
        }
      }
      if (ai &&
          mounted &&
          widget.memberId == member &&
          widget.group?.id == group) {
        if (action == 'delete') {
          await _deleteAiChat();
        } else {
          await _toggleAiFlag(action);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _selectedChats.clear();
          _aiSelected = false;
        });
      }
    }
  }

  bool _aiSelected = false;
  bool _notificationOpening = false;

  String _filter = 'All';
  String _searchQuery = '';
  List<SavedChatContact> _savedContacts = [];
  List<SavedChatGroup> _savedGroups = [];
  List<Group> _acceptedTeachers = [];
  MemberChatContact? _selectedContact;
  Set<String> _selectedChatFlags = {};
  bool _isSelectingChats = false;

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
      _selectedChats.clear();
      _aiSelected = false;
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
    if (memberId == null || widget.contactsProvider != null) return;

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
          photoBase64: contact.photoBase64,
          type: ChatContactType.student,
        ),
      ),
    ];
  }

  Future<void> _openAiWithContacts() async {
    final callback = widget.onOpenAiTeacherWithContacts;
    final memberId = widget.memberId;
    final group = widget.group;

    if (callback == null || memberId == null || group == null) {
      widget.onOpenAiTeacher?.call();
      return;
    }

    await callback(() {
      if (!mounted ||
          widget.memberId != memberId ||
          widget.group?.id != group.id) {
        return <MemberChatContact>[];
      }

      return _allContacts(memberId: memberId, group: group);
    });
  }

  int? _groupIdFor(MemberChatContact contact) {
    final provider = widget.groupIdProvider;
    return provider == null ? widget.group?.id : provider(contact);
  }

  String _conversationIdFor(MemberChatContact contact) {
    final provider = widget.conversationIdProvider;
    if (provider != null) return provider(contact) ?? '';
    final memberId = widget.memberId;
    if (memberId == null) return '';
    return MockChatStore.instance.conversationKey(
      memberId: memberId,
      contactId: contact.id,
    );
  }

  List<MemberChatContact> _contactsFor({
    required int memberId,
    required Group? group,
  }) {
    final provider = widget.contactsProvider;
    if (provider != null) return provider();
    if (group == null) return const [];
    return _allContacts(memberId: memberId, group: group);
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

  void _selectContact(MemberChatContact contact, Set<String> flags) {
    setState(() {
      _isSelectingChats = true;
      _selectedContact = contact;
      _selectedChatFlags = Set<String>.of(flags);
    });
  }

  void _clearSelectedContact() {
    setState(() {
      _isSelectingChats = false;
      _selectedContact = null;
      _selectedChatFlags = {};
    });
  }

  Future<void> _markAllChatsRead() async {
    final memberId = widget.memberId;
    if (memberId == null) return;

    try {
      final group = widget.group;
      final contacts = _contactsFor(memberId: memberId, group: group);
      for (final contact in contacts) {
        await ChatSettingsStore.setFlag(
          memberId: memberId,
          groupId: _groupIdFor(contact) ?? group?.id ?? 0,
          contactId: contact.id,
          setting: 'unread',
          value: false,
        );
      }

      if (!mounted || widget.memberId != memberId) return;
      setState(() {
        _filter = 'All';
        _isSelectingChats = false;
        _selectedContact = null;
        _selectedChatFlags = {};
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_tr('All chats marked as read'))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_tr('Could not update chat'))));
    }
  }

  Future<void> _handleContactAction(
    MemberChatContact contact,
    String action,
  ) async {
    if (action == 'block') {
      await _toggleContactBlock(contact);
    } else if (action == 'delete') {
      await _deleteConversation(contact);
    } else {
      await _toggleFlag(contact, action);
    }
  }

  Future<void> _handleSelectedContactAction(String action) async {
    final contact = _selectedContact;
    if (contact == null) return;

    await _handleContactAction(contact, action);
    if (mounted && _selectedContact?.id == contact.id) {
      _clearSelectedContact();
    }
  }

  Widget _buildContactActionsMenu({
    required MemberChatContact contact,
    required Set<String> flags,
    required ValueChanged<String> onSelected,
  }) {
    final memberId = widget.memberId;
    if (memberId == null) return const SizedBox.shrink();

    return FutureBuilder<bool>(
      future: ChatBlockStore.isBlocked(
        memberId: memberId,
        contactId: contact.id,
      ),
      builder: (context, snapshot) {
        final blocked = snapshot.data ?? false;

        return PopupMenuButton<String>(
          tooltip: _tr('More options'),
          icon: Icon(
            Icons.more_vert,
            color:
                widget.filterKeyPrefix == 'admin-chat-filter' &&
                    Theme.of(context).brightness == Brightness.dark
                ? Theme.of(context).colorScheme.onSurface
                : null,
          ),
          onSelected: onSelected,
          itemBuilder: (_) => [
            for (final entry in const [
              ('pinned', 'Pin chat', 'Unpin chat', Icons.push_pin),
              (
                'muted',
                'Mute notifications',
                'Unmute notifications',
                Icons.notifications_off,
              ),
              ('locked', 'Lock chat', 'Unlock chat', Icons.lock_outline),
              (
                'archived',
                'Archive chat',
                'Unarchive chat',
                Icons.archive_outlined,
              ),
              ('unread', 'Mark as unread', 'Mark as read', Icons.mail_outline),
            ])
              PopupMenuItem<String>(
                value: entry.$1,
                child: Row(
                  children: [
                    Icon(
                      entry.$4,
                      color:
                          widget.filterKeyPrefix == 'admin-chat-filter' &&
                              Theme.of(context).brightness == Brightness.dark
                          ? Theme.of(context).colorScheme.onSurface
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        _tr(flags.contains(entry.$1) ? entry.$3 : entry.$2),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            if (contact.type != ChatContactType.group)
              PopupMenuItem(
                value: 'block',
                enabled:
                    snapshot.connectionState == ConnectionState.done &&
                    !snapshot.hasError,
                child: Row(
                  children: [
                    Icon(
                      blocked ? Icons.lock_open : Icons.block,
                      color:
                          widget.filterKeyPrefix == 'admin-chat-filter' &&
                              Theme.of(context).brightness == Brightness.dark
                          ? Theme.of(context).colorScheme.onSurface
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        _tr(blocked ? 'Unblock' : 'Block'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      _tr('Delete chat'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSelectedContactActions(MemberChatContact contact) {
    return _buildContactActionsMenu(
      contact: contact,
      flags: _selectedChatFlags,
      onSelected: _handleSelectedContactAction,
    );
  }

  Widget _buildChatOverflowMenu() {
    return PopupMenuButton<String>(
      tooltip: _tr('Chat list options'),
      icon: Icon(
        Icons.more_vert,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      onSelected: (action) {
        switch (action) {
          case 'all':
            setState(() {
              _filter = 'All';
              _isSelectingChats = false;
              _selectedContact = null;
              _selectedChatFlags = {};
            });
            break;
          case 'select':
            setState(() {
              _filter = 'All';
              _isSelectingChats = true;
              _selectedContact = null;
              _selectedChatFlags = {};
            });
            break;
          case 'read_all':
            _markAllChatsRead();
            break;
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'all',
          child: Row(
            children: [
              Icon(
                Icons.chat_outlined,
                color:
                    widget.filterKeyPrefix == 'admin-chat-filter' &&
                        Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : null,
              ),
              const SizedBox(width: 12),
              Text(_tr('All')),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'select',
          child: Row(
            children: [
              Icon(
                Icons.checklist,
                color:
                    widget.filterKeyPrefix == 'admin-chat-filter' &&
                        Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : null,
              ),
              const SizedBox(width: 12),
              Text(_tr('Select chat')),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'read_all',
          child: Row(
            children: [
              Icon(
                Icons.mark_email_read_outlined,
                color:
                    widget.filterKeyPrefix == 'admin-chat-filter' &&
                        Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : null,
              ),
              const SizedBox(width: 12),
              Text(_tr('Read all')),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAdminAiConversation() {
    final adminId = widget.adminAiHistoryId!;
    final colors = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: AdminAiHistory.changes,
      builder: (context, _) {
        return FutureBuilder<List<AdminAiMessage>>(
          key: ValueKey('admin-ai-$adminId'),
          future: AdminAiHistory.load(adminId),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ListTile(
                title: const Text('Airo AI'),
                subtitle: Text(
                  _tr('Could not load chats'),
                  style: TextStyle(color: colors.error),
                ),
                onTap: widget.onOpenMetaAiChat,
              );
            }

            final messages = snapshot.data;
            if (messages == null || messages.isEmpty) {
              return const SizedBox.shrink();
            }

            final last = messages.last;

            return ListTile(
              key: const ValueKey('admin-ai-conversation'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 5,
              ),
              leading: Container(
                width: 50,
                height: 50,
                padding: const EdgeInsets.all(9),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [
                      Color(0xFF29CFFF),
                      Color(0xFF6558FF),
                      Color(0xFFDA54ED),
                      Color(0xFF29CFFF),
                    ],
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.surface,
                  ),
                ),
              ),
              title: Text(
                'Airo AI',
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                last.preview,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
              ),
              trailing: Text(
                DateFormat('h:mm a').format(last.time.toLocal()),
                style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
              ),
              onTap: () {
                if (_busy || _isSelectingChats || _selectionMode) return;
                widget.onOpenMetaAiChat?.call();
              },
            );
          },
        );
      },
    );
  }

  // ignore: unused_element
  Widget _buildMetaAiButton() {
    final onOpenMetaAiChat = widget.onOpenMetaAiChat;
    if (onOpenMetaAiChat == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final buttonColor =
        widget.filterKeyPrefix == 'admin-chat-filter' &&
            theme.brightness == Brightness.dark
        ? theme.colorScheme.surfaceContainerHighest
        : Colors.white;

    return FloatingActionButton(
      heroTag: 'chat-meta-ai',
      tooltip: 'Airo AI',
      backgroundColor: buttonColor,
      elevation: 5,
      onPressed: onOpenMetaAiChat,
      child: Container(
        width: 36,
        height: 36,
        padding: const EdgeInsets.all(4),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(
            colors: [
              Color(0xFF00D2FF),
              Color(0xFF3A7BD5),
              Color(0xFF8A3FFC),
              Color(0xFFE949A8),
              Color(0xFFFFC857),
              Color(0xFF00D2FF),
            ],
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, color: buttonColor),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);
    const filters = [
      'All',
      'Unread',
      'Teachers',
      'Groups',
      'Favorites',
      'Channels',
      'Archived',
    ];
    final colors = Theme.of(context).colorScheme;
    final onlineStatus = Text(
      _tr('Online'),
      style: TextStyle(
        color: colors.brightness == Brightness.dark
            ? colors.onSurface
            : Colors.black,
        fontSize: 12,
      ),
    );
    _aiVisible = false;
    _visibleChats = [];
    final selectedContact = _selectedContact;

    final chatContent = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: widget.group == null
              ? _isSelectingChats
                    ? Row(
                        children: [
                          IconButton(
                            tooltip: _tr('Cancel selection'),
                            onPressed: _clearSelectedContact,
                            icon: Icon(
                              Icons.arrow_back,
                              color:
                                  widget.filterKeyPrefix ==
                                          'admin-chat-filter' &&
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                  ? Theme.of(context).colorScheme.onSurface
                                  : null,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              selectedContact == null ? '0' : '1',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (selectedContact != null)
                            _buildSelectedContactActions(selectedContact),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(
                              _tr('Chat'),
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          onlineStatus,
                          _buildChatOverflowMenu(),
                        ],
                      )
              : Row(
                  children: [
                    if (_selectionMode)
                      IconButton(
                        tooltip: _tr('Cancel'),
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _selectedChats.clear();
                                _aiSelected = false;
                              }),
                        icon: Icon(
                          Icons.arrow_back,
                          color:
                              widget.filterKeyPrefix == 'admin-chat-filter' &&
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                              ? Theme.of(context).colorScheme.onSurface
                              : null,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        _selectionMode
                            ? '${_selectedChats.length + (_aiSelected ? 1 : 0)}'
                            : _tr('Chat'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    onlineStatus,
                    if (_selectionMode) ...[
                      IconButton(
                        tooltip: _tr('Pin chat'),
                        onPressed: _busy ? null : () => _batch('pinned'),
                        icon: const Icon(Icons.push_pin),
                      ),
                      IconButton(
                        tooltip: _tr('Delete chat'),
                        onPressed: _busy ? null : () => _batch('delete'),
                        icon: const Icon(Icons.delete_outline),
                      ),
                      ...[
                        IconButton(
                          tooltip: _tr('Mute notifications'),
                          onPressed: _busy ? null : () => _batch('muted'),
                          icon: const Icon(Icons.notifications_off),
                        ),
                        IconButton(
                          tooltip: _tr('Archive chat'),
                          onPressed: _busy ? null : () => _batch('archived'),
                          icon: const Icon(Icons.archive_outlined),
                        ),
                      ],
                      if (_busy || _aiSelected || _selectedChats.length != 1)
                        PopupMenuButton<String>(
                          enabled: !_busy,
                          onSelected: (_) => setState(() {
                            for (final contact in _visibleChats) {
                              _selectedChats[contact.id] = contact;
                            }
                            _aiSelected = _aiVisible;
                          }),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'all',
                              child: Text(_tr('Select all')),
                            ),
                          ],
                        ),
                      if (!_aiSelected && _selectedChats.length == 1 && !_busy)
                        _buildSelectedChatMenu(_selectedChats.values.single),
                    ] else
                      PopupMenuButton<String>(
                        tooltip: _tr('More options'),
                        onSelected: (value) => setState(() => _filter = value),
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'All', child: Text(_tr('All'))),
                          PopupMenuItem(
                            value: 'Unread',
                            child: Text(_tr('Unread')),
                          ),
                          PopupMenuItem(
                            value: 'Archived',
                            child: Text(_tr('Archived')),
                          ),
                        ],
                      ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (value) => setState(() {
                    if (_busy) return;
                    _selectedChats.clear();
                    _aiSelected = false;
                    _searchQuery = value.trim();
                    _selectedContact = null;
                    _selectedChatFlags = {};
                    _isSelectingChats = false;
                  }),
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
            ],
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
                  for (final (index, f) in filters.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Material(
                        key: widget.filterKeyPrefix == null
                            ? null
                            : ValueKey('${widget.filterKeyPrefix}-$index'),
                        color: _filter == f
                            ? teal
                            : colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => setState(() {
                            if (_busy) return;
                            _selectedChats.clear();
                            _aiSelected = false;
                            _filter = f;
                            _isSelectingChats = false;
                            _selectedContact = null;
                            _selectedChatFlags = {};
                          }),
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
        const SizedBox(height: 12),
        if (widget.adminAiHistoryId?.isNotEmpty == true &&
            widget.onOpenMetaAiChat != null &&
            widget.filterKeyPrefix == 'admin-chat-filter' &&
            _filter == 'All' &&
            'airo ai'.contains(_searchQuery.toLowerCase().trim()))
          _buildAdminAiConversation(),
        if (widget.memberId != null &&
            widget.group != null &&
            widget.onOpenAiTeacher != null &&
            (_filter == 'All' || _filter == 'Archived') &&
            'airo ai'.contains(_searchQuery.toLowerCase()))
          ListenableBuilder(
            listenable: AiroHistory.changes,
            builder: (context, _) => FutureBuilder<List<AiroMessage>>(
              key: ValueKey('${widget.memberId}_${widget.group!.id}'),
              future: AiroHistory.load(widget.memberId!, widget.group!.id),
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  _aiVisible = false;
                  return const SizedBox.shrink();
                }
                return FutureBuilder<Set<String>>(
                  future: _loadAiFlags(widget.memberId!, widget.group!.id),
                  builder: (context, flagSnapshot) {
                    if (!flagSnapshot.hasData) {
                      _aiVisible = false;
                      return const SizedBox.shrink();
                    }

                    final flags = flagSnapshot.data!;

                    if (flags.contains('archived') != (_filter == 'Archived')) {
                      _aiVisible = false;
                      return const SizedBox.shrink();
                    }

                    _aiVisible = true;
                    final last = snapshot.data!.last;
                    return ListTile(
                      leading: Container(
                        width: 50,
                        height: 50,
                        padding: const EdgeInsets.all(9),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(
                            colors: [
                              Color(0xFF29CFFF),
                              Color(0xFF6558FF),
                              Color(0xFFDA54ED),
                              Color(0xFF29CFFF),
                            ],
                          ),
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.surface,
                          ),
                        ),
                      ),
                      title: const Text('Airo AI'),
                      subtitle: Text(
                        last.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (flags.contains('pinned'))
                            const Icon(Icons.push_pin, size: 16),
                          if (flags.contains('muted'))
                            const Icon(Icons.notifications_off, size: 16),
                          const SizedBox(width: 4),
                          Text(DateFormat('h:mm a').format(last.time)),
                        ],
                      ),
                      selected: _aiSelected,
                      selectedTileColor: teal.withValues(alpha: 0.15),
                      onLongPress: () => setState(() {
                        if (!_busy) _aiSelected = !_aiSelected;
                      }),
                      onTap: () {
                        if (_selectionMode) {
                          setState(() {
                            if (!_busy) _aiSelected = !_aiSelected;
                          });
                        } else {
                          _openAiWithContacts();
                        }
                      },
                    );
                  },
                );
              },
            ),
          ),
        Expanded(
          child: ListenableBuilder(
            listenable: MockChatStore.instance,
            builder: (context, child) {
              final memberId = widget.memberId;
              final group = widget.group;
              if (memberId == null ||
                  (group == null && widget.contactsProvider == null)) {
                return const SizedBox.shrink();
              }

              final store = MockChatStore.instance;
              final contacts = _contactsFor(memberId: memberId, group: group);
              final notificationContactId = widget.notificationContactId;

              if (notificationContactId != null && !_notificationOpening) {
                for (final contact in contacts) {
                  if (contact.id != notificationContactId) {
                    continue;
                  }

                  _notificationOpening = true;

                  WidgetsBinding.instance.addPostFrameCallback((_) async {
                    try {
                      if (!mounted ||
                          widget.notificationContactId !=
                              notificationContactId) {
                        return;
                      }

                      widget.onNotificationConsumed?.call();

                      await _openConversation(contact);
                    } finally {
                      _notificationOpening = false;
                    }
                  });

                  break;
                }
              }

              final wantedTeacher =
                  notificationContactId == null && !_notificationOpening
                  ? ChatHub.instance.pending
                  : null;
              if (wantedTeacher != null) {
                for (final contact in contacts) {
                  if (contact.id.toLowerCase() !=
                      'fbteacher:${wantedTeacher.toLowerCase()}') {
                    continue;
                  }
                  ChatHub.instance.pending = null;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _openConversation(contact);
                  });
                  break;
                }
              }

              final candidates = contacts.where((contact) {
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

                if (_filter == 'Channels') {
                  return widget.contactsProvider != null &&
                      contact.id.startsWith('channel:');
                }

                if (_filter == 'Groups' &&
                    widget.contactsProvider != null &&
                    contact.id.startsWith('channel:')) {
                  return false;
                }

                return true;
              }).toList();

              List<MemberChatMessage> messagesFor(MemberChatContact contact) {
                return store.messagesFor(
                  groupId: _groupIdFor(contact) ?? group?.id ?? 0,
                  viewerId: memberId,
                  conversationId: _conversationIdFor(contact),
                );
              }

              return FutureBuilder<Map<String, Set<String>>>(
                future: _loadChatFlags(
                  memberId: memberId,
                  contacts: candidates,
                  groupIdFor: (contact) =>
                      _groupIdFor(contact) ?? group?.id ?? 0,
                ),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text(_tr('Could not load chats')));
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final flags = snapshot.data!;
                  bool has(MemberChatContact contact, String flag) =>
                      flags[contact.id]?.contains(flag) ?? false;
                  final chats = candidates
                      .where(
                        (contact) =>
                            !(has(contact, 'deleted') &&
                                messagesFor(contact).isEmpty) &&
                            (has(contact, 'archived') ==
                                (_filter == 'Archived')) &&
                            (_filter != 'Unread' || has(contact, 'unread')) &&
                            (_filter != 'Favorites' ||
                                has(contact, 'favorite')),
                      )
                      .toList();

                  chats.sort((a, b) {
                    final pinOrder = (has(b, 'pinned') ? 1 : 0).compareTo(
                      has(a, 'pinned') ? 1 : 0,
                    );
                    if (pinOrder != 0) return pinOrder;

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

                  _visibleChats = chats;
                  if (chats.isEmpty) {
                    return Center(
                      child: Text(
                        _tr('No matching chats'),
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    );
                  }

                  final hasAiButton =
                      widget.onOpenAiTeacher != null ||
                      widget.onOpenMetaAiChat != null;
                  return ListView.builder(
                    padding: EdgeInsets.only(bottom: hasAiButton ? 148 : 84),
                    itemCount: chats.length,
                    itemBuilder: (context, index) {
                      final contact = chats[index];
                      final messages = messagesFor(contact);
                      final last = messages.isEmpty ? null : messages.last;
                      var preview =
                          last?.content ?? _tr('Start a conversation');

                      if (last != null &&
                          !last.isDeleted &&
                          !has(contact, 'locked')) {
                        final reactions = store.reactionsFor(
                          memberId: memberId,
                          groupId: _groupIdFor(contact) ?? group?.id ?? 0,
                          conversationId: _conversationIdFor(contact),
                          messageId: last.id,
                        );

                        if (reactions.containsKey(memberId)) {
                          preview =
                              '${_tr('You reacted')} ${reactions[memberId]} ${_tr('to')} "${last.content}"';
                        } else if (reactions.isNotEmpty) {
                          preview =
                              '${contact.name} ${_tr('reacted')} ${reactions.values.first} ${_tr('to')} "${last.content}"';
                        }
                      }

                      final contactSelected = widget.group == null
                          ? _selectedContact?.id == contact.id
                          : _selectedChats.containsKey(contact.id);
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 5,
                        ),
                        leading: ChatProfileAvatar(
                          key: ValueKey(contact.id),
                          name: contact.name,
                          photoBase64: contact.photoBase64,
                          photoUrl: contact.photoUrl,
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
                          has(contact, 'locked') ? _tr('Locked chat') : preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (has(contact, 'favorite'))
                              const Icon(Icons.star_outline, size: 16),
                            if (has(contact, 'pinned'))
                              const Icon(Icons.push_pin, size: 16),
                            if (has(contact, 'muted'))
                              const Icon(Icons.notifications_off, size: 16),
                            if (has(contact, 'unread'))
                              const Icon(Icons.circle, size: 10, color: teal),
                            if (contact.id.startsWith('fbteacher:') &&
                                !has(contact, 'locked'))
                              ChatTrailing(
                                email: contact.id.substring(10),
                                time: last?.sentAt,
                              ),
                            if (!contact.id.startsWith('fbteacher:') &&
                                last != null &&
                                !has(contact, 'locked'))
                              Text(
                                DateFormat('h:mm a').format(last.sentAt),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            if (widget.group == null &&
                                !widget.useSelectionToolbarForChatActions &&
                                !_isSelectingChats)
                              _buildContactActionsMenu(
                                contact: contact,
                                flags: flags[contact.id] ?? const {},
                                onSelected: (action) =>
                                    _handleContactAction(contact, action),
                              ),
                          ],
                        ),
                        selected: contactSelected,
                        selectedTileColor: widget.group == null
                            ? colors.primaryContainer.withValues(alpha: 0.45)
                            : teal.withValues(alpha: 0.15),
                        onLongPress: widget.group != null
                            ? () => _select(contact)
                            : widget.useSelectionToolbarForChatActions
                            ? () => _selectContact(
                                contact,
                                flags[contact.id] ?? {},
                              )
                            : null,
                        onTap: () {
                          if (_busy) return;

                          if (widget.group != null) {
                            if (_selectionMode || _isSelectingChats) {
                              _select(contact);
                            } else {
                              _openConversation(contact);
                            }
                            return;
                          }

                          if (!widget.useSelectionToolbarForChatActions &&
                              !_isSelectingChats) {
                            _openConversation(contact);
                            return;
                          }

                          if (_isSelectingChats) {
                            if (selectedContact?.id == contact.id) {
                              _clearSelectedContact();
                            } else {
                              _selectContact(contact, flags[contact.id] ?? {});
                            }
                            return;
                          }

                          _openConversation(contact);
                        },
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );

    final floatingButtons = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (widget.filterKeyPrefix == 'admin-chat-filter' &&
            widget.onOpenMetaAiChat != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: _buildMetaAiButton(),
            ),
          ),
        if (widget.onOpenAiTeacher != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: FloatingActionButton(
                heroTag: 'member_chat_ai',
                backgroundColor: colors.surfaceContainerHighest,
                tooltip: 'Airo AI',
                onPressed: _openAiWithContacts,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        Color(0xFF29CFFF),
                        Color(0xFF6558FF),
                        Color(0xFFDA54ED),
                        Color(0xFF29CFFF),
                      ],
                    ),
                  ),
                  padding: const EdgeInsets.all(6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.surfaceContainerHighest,
                    ),
                  ),
                ),
              ),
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
              child: const Icon(Icons.add),
            ),
          ),
        ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        chatContent,
        Positioned(right: 0, bottom: 0, child: floatingButtons),
      ],
    );
  }

  Future<void> _toggleAiFlag(String flag) async {
    final member = widget.memberId;
    final group = widget.group?.id;

    if (member == null || group == null) return;

    try {
      final current = await ChatSettingsStore.getFlag(
        memberId: member,
        groupId: group,
        contactId: 'airo:ai',
        setting: flag,
      );

      if (!mounted || widget.memberId != member || widget.group?.id != group) {
        return;
      }

      await ChatSettingsStore.setFlag(
        memberId: member,
        groupId: group,
        contactId: 'airo:ai',
        setting: flag,
        value: !current,
      );

      if (mounted && widget.memberId == member && widget.group?.id == group) {
        setState(() {});
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update AI chat settings')),
        );
      }
    }
  }

  Future<Set<String>> _loadAiFlags(int member, int group) async {
    final flags = <String>{};

    for (final flag in ['pinned', 'muted', 'archived']) {
      final enabled = await ChatSettingsStore.getFlag(
        memberId: member,
        groupId: group,
        contactId: 'airo:ai',
        setting: flag,
      );

      if (enabled) flags.add(flag);
    }

    return flags;
  }

  Future<void> _deleteAiChat() async {
    final member = widget.memberId;
    final group = widget.group?.id;
    if (member == null || group == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('Delete chat')),
        content: const Text('Delete Airo AI conversation history?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_tr('Delete')),
          ),
        ],
      ),
    );
    if (!mounted ||
        confirmed != true ||
        widget.memberId != member ||
        widget.group?.id != group) {
      return;
    }
    try {
      await AiroHistory.save(member, group, []);
      if (mounted) setState(() => _aiSelected = false);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete AI chat')),
        );
      }
    }
  }

  Widget _buildSelectedChatMenu(MemberChatContact contact) {
    final memberId = widget.memberId;
    final group = widget.group;
    if (memberId == null || group == null) return const SizedBox.shrink();

    return FutureBuilder<Map<String, Set<String>>>(
      key: ValueKey('menu_${memberId}_${group.id}_${contact.id}'),
      future: _loadChatFlags(
        memberId: memberId,
        contacts: [contact],
        groupIdFor: (_) => group.id,
      ),
      builder: (context, flagSnapshot) {
        if (!flagSnapshot.hasData ||
            flagSnapshot.connectionState != ConnectionState.done ||
            flagSnapshot.hasError) {
          return const IconButton(onPressed: null, icon: Icon(Icons.more_vert));
        }
        bool has(MemberChatContact c, String flag) =>
            flagSnapshot.data![c.id]?.contains(flag) ?? false;
        return FutureBuilder<bool>(
          future: ChatBlockStore.isBlocked(
            memberId: memberId,
            contactId: contact.id,
          ),
          builder: (context, snapshot) {
            final blocked = snapshot.data ?? false;

            return PopupMenuButton<String>(
              tooltip: _tr('More options'),
              icon: Icon(
                Icons.more_vert,
                color:
                    widget.filterKeyPrefix == 'admin-chat-filter' &&
                        Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : null,
              ),
              onSelected: (value) async {
                if (!mounted ||
                    widget.memberId != memberId ||
                    widget.group?.id != group.id ||
                    !_selectedChats.containsKey(contact.id)) {
                  return;
                }
                if (value == 'select_all') {
                  setState(() {
                    for (final c in _visibleChats) {
                      _selectedChats[c.id] = c;
                    }
                    _aiSelected = _aiVisible;
                  });
                  return;
                }
                setState(() => _selectedChats.clear());
                if (value == 'block') {
                  await _toggleContactBlock(contact);
                } else if (value == 'delete') {
                  await _deleteConversation(contact);
                } else {
                  await _toggleFlag(contact, value);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'select_all',
                  child: Text(_tr('Select all')),
                ),
                for (final entry in const [
                  (
                    'favorite',
                    'Add to favorites',
                    'Remove from favorites',
                    Icons.star_outline,
                  ),
                  ('locked', 'Lock chat', 'Unlock chat', Icons.lock_outline),
                  (
                    'unread',
                    'Mark as unread',
                    'Mark as read',
                    Icons.mail_outline,
                  ),
                ])
                  PopupMenuItem<String>(
                    value: entry.$1,
                    child: Row(
                      children: [
                        Icon(
                          entry.$4,
                          color:
                              widget.filterKeyPrefix == 'admin-chat-filter' &&
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                              ? Theme.of(context).colorScheme.onSurface
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Text(_tr(has(contact, entry.$1) ? entry.$3 : entry.$2)),
                      ],
                    ),
                  ),
                if (contact.type != ChatContactType.group)
                  PopupMenuItem(
                    value: 'block',
                    enabled:
                        snapshot.connectionState == ConnectionState.done &&
                        !snapshot.hasError,
                    child: Row(
                      children: [
                        Icon(
                          blocked ? Icons.lock_open : Icons.block,
                          color:
                              widget.filterKeyPrefix == 'admin-chat-filter' &&
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                              ? Theme.of(context).colorScheme.onSurface
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Text(_tr(blocked ? 'Unblock' : 'Block')),
                      ],
                    ),
                  ),
              ],
            );
          },
        );
      },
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
    final onNewChatMenu = widget.onNewChatMenu;
    if (onNewChatMenu != null) {
      await onNewChatMenu();
      return;
    }

    final memberId = widget.memberId;
    final group = widget.group;
    if (memberId == null || group == null) return;
    final contacts = _allContacts(memberId: memberId, group: group);
    String query = '';
    final selected = await Navigator.of(context).push<Object>(
      MaterialPageRoute<Object>(
        builder: (routeContext) => StatefulBuilder(
          builder: (context, update) => Scaffold(
            appBar: AppBar(title: Text(_tr('Select contact'))),
            body: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: _tr('Search contacts'),
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onChanged: (value) =>
                          update(() => query = value.trim().toLowerCase()),
                    ),
                  ),
                  for (final entry in const [
                    ('group', 'New group', Icons.group_add),
                    ('contact', 'New contact', Icons.person_add),
                    ('contacts', 'All contacts', Icons.contacts),
                  ])
                    ListTile(
                      leading: CircleAvatar(child: Icon(entry.$3)),
                      title: Text(_tr(entry.$2)),
                      onTap: () => Navigator.pop(routeContext, entry.$1),
                    ),
                  const Divider(),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final contact in contacts.where(
                          (c) => c.name.toLowerCase().contains(query),
                        ))
                          ListTile(
                            leading: ChatProfileAvatar(
                              name: contact.name,
                              photoBase64: contact.photoBase64,
                              isGroup: contact.type == ChatContactType.group,
                              radius: 25,
                            ),
                            title: Text(contact.name),
                            onTap: () => Navigator.pop(routeContext, contact),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted ||
        widget.memberId != memberId ||
        widget.group?.id != group.id) {
      return;
    }
    if (selected == 'group') {
      await _openNewGroup();
    } else if (selected == 'contact') {
      await _openNewContact();
    } else if (selected == 'contacts') {
      await _openAllContacts();
    } else if (selected is MemberChatContact) {
      await _openConversation(selected);
    }
  }

  Future<void> _toggleContactBlock(MemberChatContact contact) async {
    final memberId = widget.memberId;

    if (memberId == null || contact.type == ChatContactType.group) {
      return;
    }

    try {
      final blocked = await ChatBlockStore.isBlocked(
        memberId: memberId,
        contactId: contact.id,
      );

      if (!mounted || widget.memberId != memberId) return;

      final shouldBlock = !blocked;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            '${_tr(shouldBlock ? 'Block' : 'Unblock')} ${contact.name}?',
          ),
          content: Text(
            _tr(
              shouldBlock
                  ? 'You will not be able to send messages or make calls to this contact.'
                  : 'You will be able to send messages and make calls to this contact again.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_tr(shouldBlock ? 'Block' : 'Unblock')),
            ),
          ],
        ),
      );

      if (!mounted || widget.memberId != memberId || confirmed != true) {
        return;
      }

      await ChatBlockStore.setBlocked(
        memberId: memberId,
        contactId: contact.id,
        blocked: shouldBlock,
      );

      if (!mounted || widget.memberId != memberId) return;

      setState(() {});

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(shouldBlock ? 'Contact blocked' : 'Contact unblocked'),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tr('Could not update blocked status'))),
      );
    }
  }

  Future<Map<String, Set<String>>> _loadChatFlags({
    required int memberId,
    required List<MemberChatContact> contacts,
    required int Function(MemberChatContact contact) groupIdFor,
  }) async {
    final result = <String, Set<String>>{};
    for (final contact in contacts) {
      final flags = <String>{};
      for (final flag in [
        'deleted',
        'pinned',
        'favorite',
        'muted',
        'locked',
        'archived',
        'unread',
      ]) {
        if (await ChatSettingsStore.getFlag(
          memberId: memberId,
          groupId: groupIdFor(contact),
          contactId: contact.id,
          setting: flag,
        )) {
          flags.add(flag);
        }
      }
      result[contact.id] = flags;
    }
    return result;
  }

  AppLockStore _chatLock(int memberId, int groupId, String contactId) =>
      AppLockStore('chat_${memberId}_${groupId}_$contactId');

  Future<bool> _authenticateChat(
    int memberId,
    int groupId,
    String contactId,
  ) async {
    final store = _chatLock(memberId, groupId, contactId);
    final type = await store.loadType();
    if (!mounted || type == LockType.none) return false;
    return await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (routeContext) => LockUnlockScreen(
              type: type,
              store: store,
              onUnlocked: () => Navigator.pop(routeContext, true),
              onExit: () => Navigator.pop(routeContext, false),
            ),
          ),
        ) ==
        true;
  }

  Future<void> _toggleFlag(MemberChatContact contact, String flag) async {
    final memberId = widget.memberId;
    final groupId = _groupIdFor(contact);
    if (memberId == null || groupId == null) return;
    try {
      final current = await ChatSettingsStore.getFlag(
        memberId: memberId,
        groupId: groupId,
        contactId: contact.id,
        setting: flag,
      );
      if (!mounted ||
          widget.memberId != memberId ||
          _groupIdFor(contact) != groupId) {
        return;
      }
      if (flag == 'locked') {
        if (current) {
          if (!await _authenticateChat(memberId, groupId, contact.id)) return;
        } else {
          final store = _chatLock(memberId, groupId, contact.id);
          final saved = await Navigator.of(context).push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => LockSetupScreen(type: LockType.pin, store: store),
            ),
          );
          if (saved != true) return;
        }
      }
      if (!mounted ||
          widget.memberId != memberId ||
          _groupIdFor(contact) != groupId) {
        return;
      }
      await ChatSettingsStore.setFlag(
        memberId: memberId,
        groupId: groupId,
        contactId: contact.id,
        setting: flag,
        value: !current,
      );
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_tr('Could not update chat'))));
      }
    }
  }

  Future<void> _deleteConversation(MemberChatContact contact) async {
    final memberId = widget.memberId;
    final groupId = _groupIdFor(contact);

    if (memberId == null || groupId == null) return;

    try {
      final locked = await ChatSettingsStore.getFlag(
        memberId: memberId,
        groupId: groupId,
        contactId: contact.id,
        setting: 'locked',
      );
      if (!mounted ||
          widget.memberId != memberId ||
          _groupIdFor(contact) != groupId) {
        return;
      }
      if (locked && !await _authenticateChat(memberId, groupId, contact.id)) {
        return;
      }
      if (!mounted ||
          widget.memberId != memberId ||
          _groupIdFor(contact) != groupId) {
        return;
      }
    } catch (_) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('Delete chat')),
        content: Text('${_tr('Delete chat')} - ${contact.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_tr('Delete')),
          ),
        ],
      ),
    );

    if (!mounted ||
        confirmed != true ||
        widget.memberId != memberId ||
        _groupIdFor(contact) != groupId) {
      return;
    }

    try {
      await ChatSettingsStore.setFlag(
        memberId: memberId,
        groupId: groupId,
        contactId: contact.id,
        setting: 'deleted',
        value: true,
      );

      final previous = MockChatStore.instance.clearChat(
        memberId: memberId,
        groupId: groupId,
        conversationId: _conversationIdFor(contact),
      );

      if (!mounted ||
          widget.memberId != memberId ||
          _groupIdFor(contact) != groupId) {
        return;
      }

      setState(() {});

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tr('Chat deleted')),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await ChatSettingsStore.setFlag(
                memberId: memberId,
                groupId: groupId,
                contactId: contact.id,
                setting: 'deleted',
                value: false,
              );
              MockChatStore.instance.restoreClearedBefore(
                memberId: memberId,
                groupId: groupId,
                conversationId: _conversationIdFor(contact),
                previous: previous,
              );
              if (mounted) setState(() {});
            },
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_tr('Could not delete chat'))));
    }
  }

  Future<void> _openConversation(MemberChatContact contact) async {
    final memberId = widget.memberId;
    final group = widget.group;
    final groupId = _groupIdFor(contact);

    if (!mounted ||
        memberId == null ||
        groupId == null ||
        (group == null && widget.onOpenConversation == null)) {
      return;
    }

    try {
      final locked = await ChatSettingsStore.getFlag(
        memberId: memberId,
        groupId: groupId,
        contactId: contact.id,
        setting: 'locked',
      );
      if (!mounted ||
          widget.memberId != memberId ||
          _groupIdFor(contact) != groupId) {
        return;
      }
      if (locked && !await _authenticateChat(memberId, groupId, contact.id)) {
        return;
      }
      if (!mounted ||
          widget.memberId != memberId ||
          _groupIdFor(contact) != groupId) {
        return;
      }
    } catch (_) {
      return;
    }

    try {
      await ChatSettingsStore.setFlag(
        memberId: memberId,
        groupId: groupId,
        contactId: contact.id,
        setting: 'deleted',
        value: false,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_tr('Could not open chat'))));
      }
      return;
    }

    if (!mounted ||
        widget.memberId != memberId ||
        _groupIdFor(contact) != groupId) {
      return;
    }

    await ChatSettingsStore.setFlag(
      memberId: memberId,
      groupId: groupId,
      contactId: contact.id,
      setting: 'unread',
      value: false,
    );
    if (!mounted ||
        widget.memberId != memberId ||
        _groupIdFor(contact) != groupId) {
      return;
    }
    if (contact.id.startsWith('fbteacher:')) {
      ChatHub.instance.open(contact.id.substring(10));
    }
    final onOpenConversation = widget.onOpenConversation;
    if (onOpenConversation != null) {
      await onOpenConversation(contact);
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Theme(
            data: Theme.of(context),
            child: MemberChatScreen(
              memberId: memberId,
              groupId: group!.id,
              memberName: widget.memberName,
              contact: contact,
              forwardContactsProvider: () async {
                if (!mounted ||
                    widget.memberId != memberId ||
                    widget.group?.id != group.id) {
                  return <MemberChatContact>[];
                }

                final contacts = _allContacts(
                  memberId: memberId,
                  group: group,
                ).where(
                  (contact) => contact.type != ChatContactType.teacher,
                );

                final teachers = await loadAcceptedTeachers();

                if (!mounted ||
                    widget.memberId != memberId ||
                    widget.group?.id != group.id) {
                  return <MemberChatContact>[];
                }

                final result = <MemberChatContact>[
                  ...contacts,
                ];

                for (final teacher in teachers) {
                  final email = teacher.teacherEmail.trim().toLowerCase();
                  if (email.isEmpty) continue;

                  MockChatStore.instance.startFirebaseSync(
                    teacherEmail: email,
                    groupId: group.id,
                  );

                  result.add(
                    MemberChatContact(
                      id: 'fbteacher:$email',
                      name: teacher.teacher.isEmpty
                          ? email
                          : teacher.teacher,
                      type: ChatContactType.teacher,
                    ),
                  );
                }

                return result;
              },
            ),
          ),
        ),
      );
    }
    ChatHub.instance.close();

    if (!mounted ||
        widget.memberId != memberId ||
        _groupIdFor(contact) != groupId) {
      return;
    }

    if (widget.group != null) {
      await _loadSavedContacts();
      await _loadSavedGroups();
    }

    if (mounted) {
      setState(() {});
    }
  }

  // ignore: unused_element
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
                                    photoUrl: contact.photoUrl,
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

