import 'package:firebase_auth/firebase_auth.dart';

import '../../../../chat_bell.dart';
import '../../../../services/chat_service.dart';
import '../../../../services/member_service.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../chat_tab.dart';
import '../../../../translations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/app_models.dart';
import '../../../../member_chat_contact.dart';
import '../../../../mock_chat_store.dart';
import 'admin_chat_conversation_screen.dart';
import 'meta_ai_chat_screen.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _messageController = TextEditingController();
  final _searchController = TextEditingController();
  final List<ChatMessage> _messages = [
    ChatMessage(
      id: 'msg_1',
      senderName: 'Academic Coordinator',
      text: 'Good morning everyone! Please make sure to download the Calculus assignment from the Library tab before today\'s 5:30 PM session.',
      timestamp: DateTime.now().subtract(const Duration(hours: 3)),
      isMe: false,
    ),
    ChatMessage(
      id: 'msg_2',
      senderName: 'Kavindu Perera',
      text: 'Thank you Sir! Is the formula cheat sheet included in the same folder?',
      timestamp: DateTime.now().subtract(const Duration(hours: 2, minutes: 40)),
      isMe: false,
    ),
    ChatMessage(
      id: 'msg_3',
      senderName: 'You',
      text: 'Yes Kavindu, both the assignment set and the formula sheet are uploaded in the Combined Mathematics folder.',
      timestamp: DateTime.now().subtract(const Duration(hours: 2, minutes: 15)),
      isMe: true,
    ),
    ChatMessage(
      id: 'msg_4',
      senderName: 'Senthil Kumar',
      text: 'Will there be a live recording uploaded after the session?',
      timestamp: DateTime.now().subtract(const Duration(minutes: 45)),
      isMe: false,
    ),
  ];

  static const _channelName = 'Advanced Mathematics Cohort 2026';
  static const _adminId = 9001;
  int _selectedTab = 0;
  bool _isChannelOpen = false;
  String _activeChannelName = _channelName;
  late String _chatStatus;
  final List<String> _localChannels = [];
  final List<_LocalChatContact> _localContacts = [];
  final _chatStore = MockChatStore.instance;
  List<ChatPerson> _students = [];

  @override
  void initState() {
    super.initState();
    _chatStatus = ref.read(storageServiceProvider).getChatStatus();
    _chatStore.addListener(_onChatStoreChanged);
    ChatHub.instance.addListener(_onChatStoreChanged);
    _loadStudents();
  }

  void _onChatStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _chatStore.removeListener(_onChatStoreChanged);
    ChatHub.instance.removeListener(_onChatStoreChanged);
    _messageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add(
        ChatMessage(
          id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
          senderName: 'You',
          text: text,
          timestamp: DateTime.now(),
          isMe: true,
        ),
      );
      _messageController.clear();
    });
  }

  Future<void> _loadStudents() async {
    try {
      final list = await loadMyStudents();
      if (!mounted) return;
      for (final s in list) {
        _chatStore.startFirebaseSync(teacherEmail: s.email, groupId: 0);
      }
      setState(() => _students = list);
    } catch (e) {
      debugPrint('Admin chat students: $e');
    }
  }

  List<GroupModel> get _groups => [...ref.read(groupsProvider)];

  List<MemberModel> get _members => ref.read(membersProvider);

  int _chatGroupId(GroupModel group) {
    final digits = RegExp(r'\d+').firstMatch(group.id)?.group(0);
    if (digits == null) {
      throw StateError('Chat group "${group.id}" has no numeric identifier.');
    }
    return int.parse(digits);
  }

  GroupModel? _groupForMember(MemberModel member) {
    final groupIds = <String>{
      if (member.groupId != null) member.groupId!,
      ...member.groupIds,
    };
    for (final group in _groups) {
      if (groupIds.contains(group.id) || group.name == member.groupName) {
        return group;
      }
    }
    return null;
  }

  List<MemberModel> _membersForGroup(GroupModel group) {
    return _members
        .where(
          (member) =>
              member.groupId == group.id ||
              member.groupIds.contains(group.id) ||
              member.groupName == group.name,
        )
        .toList();
  }

  String _translateAdminChat(String value) {
    final language = ref.read(languageProvider);
    return adminUiText(
      language,
      english: value,
      tamil: tamilTexts[value] ?? value,
      sinhala: sinhalaTexts[value] ?? value,
    );
  }

  List<MemberChatContact> _adminContacts() {
    final contacts = <MemberChatContact>[];
    for (final s in _students) {
      contacts.add(
        MemberChatContact(
          id: 'fbteacher:${s.email.toLowerCase()}',
          name: s.name,
          type: ChatContactType.student,
        ),
      );
    }
    for (final member in _members) {
      contacts.add(
        MemberChatContact(
          id: 'student:${member.id}',
          name: member.name,
          type: ChatContactType.student,
          photoUrl: member.photoUrl,
        ),
      );
    }
    for (final group in _groups) {
      final groupId = _chatGroupId(group);
      contacts.add(
        MemberChatContact(
          id: 'group:$groupId',
          name: group.name,
          type: ChatContactType.group,
        ),
      );
    }
    for (final (index, name) in _localChannels.indexed) {
      contacts.add(
        MemberChatContact(
          id: 'channel:$index:${Uri.encodeComponent(name)}',
          name: name,
          type: ChatContactType.group,
        ),
      );
    }
    for (final contact in _localContacts) {
      contacts.add(
        MemberChatContact(
          id: 'saved:${contact.phone}',
          name: contact.name,
          type: ChatContactType.student,
        ),
      );
    }
    return contacts;
  }

  GroupModel? _groupForContact(MemberChatContact contact) {
    if (contact.id.startsWith('group:')) {
      final groupId = int.tryParse(contact.id.substring('group:'.length));
      for (final group in _groups) {
        if (_chatGroupId(group) == groupId) return group;
      }
      return null;
    } else if (contact.id.startsWith('student:')) {
      final memberId = contact.id.substring('student:'.length);
      final member = _members.where((item) => item.id == memberId);
      return member.isEmpty ? null : _groupForMember(member.first);
    }
    return _groups.isEmpty ? null : _groups.first;
  }

  int? _adminGroupId(MemberChatContact contact) {
    if (contact.id.startsWith('fbteacher:')) return 0;
    final group = _groupForContact(contact);
    if (group != null) return _chatGroupId(group);
    if (contact.id.startsWith('student:')) {
      final memberId = contact.id.substring('student:'.length);
      if (_members.any((member) => member.id == memberId)) return 0;
    }
    return null;
  }

  String? _adminConversationId(MemberChatContact contact) {
    if (contact.id.startsWith('fbteacher:')) {
      return 'fb:${contact.id.substring(10)}';
    }
    final groupId = _adminGroupId(contact);
    if (groupId == null) return null;
    if (contact.id.startsWith('group:')) return 'group:$groupId';
    if (contact.id.startsWith('channel:')) {
      return 'channel:$groupId:${contact.id}';
    }
    if (contact.id.startsWith('student:')) {
      return 'admin:$groupId:${contact.id.substring('student:'.length)}';
    }
    if (contact.id.startsWith('saved:')) {
      final phone = contact.id.substring('saved:'.length);
      final localContact = _localContacts.where((item) => item.phone == phone);
      if (localContact.isNotEmpty) {
        return 'admin:$groupId:${localContact.first.id}';
      }
    }
    return 'admin:$groupId:${contact.id}';
  }

  List<AdminChatForwardTarget> _forwardTargetsFor(MemberChatContact current) {
    return [
      for (final contact in _adminContacts())
        if (contact.id != current.id)
          AdminChatForwardTarget(
            name: contact.name,
            contact: contact,
            groupId: _adminGroupId(contact) ?? 0,
            conversationIdOverride: _adminConversationId(contact),
          ),
    ];
  }

  void _openGroupConversation(GroupModel group) {
    final groupId = _chatGroupId(group);
    final members = _membersForGroup(group);
    final contact = MemberChatContact(
      id: 'group:$groupId',
      name: group.name,
      type: ChatContactType.group,
    );
    _openConversation(
      chatGroupId: groupId,
      conversationId: 'group:$groupId',
      contact: contact,
      group: group,
      groupMembers: members,
    );
  }

  void _openMemberConversation(MemberModel member) {
    final group = _groupForMember(member);
    final groupId = group == null ? 0 : _chatGroupId(group);
    _openConversation(
      chatGroupId: groupId,
      conversationId: 'admin:$groupId:${member.id}',
      contact: MemberChatContact(
        id: 'student:${member.id}',
        name: member.name,
        type: ChatContactType.student,
        photoUrl: member.photoUrl,
      ),
      group: group,
      member: member,
      groupMembers: group == null ? const [] : _membersForGroup(group),
    );
  }

  void _openLocalContactConversation(_LocalChatContact contact) {
    final group = _groups.first;
    final groupId = _chatGroupId(group);
    _openConversation(
      chatGroupId: groupId,
      conversationId: 'admin:$groupId:${contact.id}',
      contact: MemberChatContact(
        id: 'saved:${contact.phone}',
        name: contact.name,
        type: ChatContactType.student,
      ),
    );
  }

  void _openConversation({
    required int chatGroupId,
    required String conversationId,
    required MemberChatContact contact,
    GroupModel? group,
    MemberModel? member,
    List<MemberModel> groupMembers = const [],
    List<AdminChatForwardTarget>? forwardTargets,
  }) {
    final resolvedForwardTargets =
        forwardTargets ?? _forwardTargetsFor(contact);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AdminChatConversationScreen(
          adminId: _adminId,
          chatGroupId: chatGroupId,
          adminName: 'Admin',
          contact: contact,
          conversationIdOverride: conversationId,
          group: group,
          member: member,
          groupMembers: groupMembers,
          forwardTargets: resolvedForwardTargets,
        ),
      ),
    );
  }

  Future<void> _openAdminContact(MemberChatContact contact) async {
    if (contact.id.startsWith('fbteacher:')) {
      final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
      if (me == null) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => AdminChatConversationScreen(
            adminId: memberIdFor(me),
            chatGroupId: 0,
            adminName: me.split('@').first,
            contact: contact,
            conversationIdOverride: 'fb:${contact.id.substring(10)}',
          ),
        ),
      );
      return;
    }
    if (contact.id.startsWith('group:')) {
      final group = _groupForContact(contact);
      if (group != null) _openGroupConversation(group);
      return;
    }

    if (contact.id.startsWith('student:')) {
      final memberId = contact.id.substring('student:'.length);
      final member = _members.where((item) => item.id == memberId);
      if (member.isNotEmpty) {
        _openMemberConversation(member.first);
      }
      return;
    }

    if (contact.id.startsWith('saved:')) {
      final phone = contact.id.substring('saved:'.length);
      final localContact = _localContacts.where((item) => item.phone == phone);
      if (localContact.isNotEmpty) {
        _openLocalContactConversation(localContact.first);
      }
      return;
    }

    final group = _groupForContact(contact);
    final groupId = _adminGroupId(contact);
    final conversationId = _adminConversationId(contact);
    if (group == null || groupId == null || conversationId == null) return;
    _openConversation(
      chatGroupId: groupId,
      conversationId: conversationId,
      contact: contact,
      group: group,
      groupMembers: _membersForGroup(group),
    );
  }

  bool _matchesSearch(String value) {
    final query = _searchController.text.trim().toLowerCase();
    return query.isEmpty || value.toLowerCase().contains(query);
  }

  void _disposeAfterDialog(TextEditingController controller) {
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  }

  List<MemberChatMessage> _messagesForGroup(GroupModel group) {
    final groupId = _chatGroupId(group);
    return _chatStore.messagesFor(
      groupId: groupId,
      conversationId: 'group:$groupId',
      viewerId: _adminId,
    );
  }

  Future<void> _showNewChatActions() async {
    final selection = await Navigator.of(context).push<Object>(
      MaterialPageRoute<Object>(
        builder: (_) => _AdminNewChatScreen(
          contacts: _adminContacts(),
          translate: _translateAdminChat,
        ),
      ),
    );
    if (!mounted || selection == null) return;
    if (selection is MemberChatContact) {
      await _openAdminContact(selection);
    } else if (selection == _AdminNewChatAction.group) {
      await _createGroup();
    } else if (selection == _AdminNewChatAction.channel) {
      await _createChannel();
    } else if (selection == _AdminNewChatAction.contact) {
      await _createContact();
    }
  }

  Future<void> _createGroup() async {
    final name = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => _AdminNewGroupScreen(members: _students),
      ),
    );
    if (!mounted || name == null) return;

    final now = DateTime.now();
    final group = GroupModel(
      id: 'local_${now.microsecondsSinceEpoch}',
      name: name,
      code: 'LOCAL',
      description: '',
      memberCount: 0,
      schedule: '',
      createdAt: now,
    );
    ref.read(groupsProvider.notifier).state = [..._groups, group];
    setState(() {
      _selectedTab = 3;
    });
    _openGroupConversation(group);
  }

  Future<void> _createChannel() async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New channel'),
        content: TextField(
          key: const ValueKey('admin-new-channel-name'),
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Channel name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = nameController.text.trim();
              if (value.isNotEmpty) Navigator.pop(dialogContext, value);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    _disposeAfterDialog(nameController);
    if (!mounted || name == null) return;

    setState(() => _localChannels.add(name));
    final contact = _adminContacts()
        .where((item) => item.id.startsWith('channel:') && item.name == name)
        .last;
    await _openAdminContact(contact);
  }

  Future<void> _createContact() async {
    final contact = await Navigator.of(context).push<_LocalChatContact>(
      MaterialPageRoute<_LocalChatContact>(
        builder: (_) => _AdminNewContactScreen(chooseCountry: _chooseCountry),
      ),
    );
    if (!mounted || contact == null) return;
    setState(() => _localContacts.add(contact));
  }

  Future<String?> _chooseCountry(BuildContext context) {
    final searchController = TextEditingController();
    const countries = <(String, String)>[
      ('Canada', '+1'),
      ('Sri Lanka', '+94'),
      ('United Kingdom', '+44'),
    ];

    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: StatefulBuilder(
          builder: (context, setDialogState) {
            final query = searchController.text.toLowerCase();
            final matches = countries.where(
              (country) => country.$1.toLowerCase().contains(query),
            );
            return SizedBox(
              width: 280,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: searchController,
                    decoration: const InputDecoration(
                      labelText: 'Search country',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  SizedBox(
                    height: 220,
                    child: ListView(
                      children: [
                        for (final country in matches)
                          ListTile(
                            title: Text(country.$1),
                            trailing: Text(country.$2),
                            onTap: () =>
                                Navigator.pop(dialogContext, country.$2),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ).whenComplete(() => _disposeAfterDialog(searchController));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(groupsProvider);
    ref.watch(membersProvider);
    ref.watch(languageProvider);
    return ChatTab(
      memberName: 'Admin',
      memberId: _adminId,
      contactsProvider: _adminContacts,
      groupIdProvider: _adminGroupId,
      conversationIdProvider: _adminConversationId,
      onOpenConversation: _openAdminContact,
      onOpenMetaAiChat: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const MetaAiChatScreen()),
      ),
      onNewChatMenu: _showNewChatActions,
      translate: _translateAdminChat,
      filterKeyPrefix: 'admin-chat-filter',
      useSelectionToolbarForChatActions: true,
    );
  }

  Widget buildLegacyInbox(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        if (compact && _isChannelOpen) {
          return _buildConversation(context, compact: true);
        }
        if (compact) return _buildMobileInbox(context);
        return _buildWideInbox(context);
      },
    );
  }

  Widget _buildMobileInbox(BuildContext context) {
    final language = ref.watch(languageProvider);
    final isTamil = language == 'ta';
    final isSinhala = language == 'si';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        _buildInboxHeader(context, isTamil, isSinhala),
        _buildSearchField(isTamil, isSinhala, isDark),
        _buildTabs(context, isTamil, isSinhala),
        Expanded(child: _buildMobileList(context, isTamil, isSinhala)),
        _buildProfileStatus(context, isTamil, isSinhala),
      ],
    );
  }

  Widget _buildWideInbox(BuildContext context) {
    final language = ref.watch(languageProvider);
    final isTamil = language == 'ta';
    final isSinhala = language == 'si';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 12),
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  color: isDark ? AppColors.mutedDark : AppColors.mutedLight,
                  fontSize: 14,
                ),
                children: const [
                  TextSpan(text: 'safran  /  '),
                  TextSpan(
                    text: 'Chat',
                    style: TextStyle(
                      color: AppColors.headingLight,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: isDark ? AppColors.cardDark : AppColors.cardLight,
                border: Border.all(
                  color: isDark ? AppColors.lineDark : AppColors.lineLight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 420,
                    child: Column(
                      children: [
                        _buildInboxHeader(context, isTamil, isSinhala),
                        _buildSearchField(isTamil, isSinhala, isDark),
                        _buildTabs(context, isTamil, isSinhala),
                        Expanded(
                          child: _buildWideList(context, isTamil, isSinhala),
                        ),
                        _buildProfileStatus(context, isTamil, isSinhala),
                      ],
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: isDark ? AppColors.lineDark : AppColors.lineLight,
                  ),
                  Expanded(
                    child: _isChannelOpen
                        ? _buildConversation(context)
                        : _buildEmptyConversation(context, isTamil, isSinhala),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInboxHeader(BuildContext context, bool isTamil, bool isSinhala) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              isTamil
                  ? 'அரட்டை'
                  : isSinhala
                  ? 'කතාබස්'
                  : 'Chat',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: isTamil
                ? 'சேனல்கள்'
                : isSinhala
                ? 'නාලිකා'
                : 'Channels',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              AppIcons.groups,
              color: _selectedTab == 2
                  ? AppColors.accent
                  : (isDark ? AppColors.mutedDark : AppColors.mutedLight),
            ),
            onPressed: () => setState(() {
              _selectedTab = 2;
              _isChannelOpen = false;
            }),
          ),
          IconButton(
            tooltip: isTamil
                ? 'புதிய அரட்டை'
                : isSinhala
                ? 'නව කතාබසක්'
                : 'New chat',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              AppIcons.conversation,
              color: isDark ? AppColors.mutedDark : AppColors.mutedLight,
            ),
            onPressed: _showNewChatActions,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField(bool isTamil, bool isSinhala, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SizedBox(
        height: 42,
        child: TextField(
          controller: _searchController,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: isTamil
                ? 'தேடுங்கள்'
                : isSinhala
                ? 'සොයන්න'
                : 'Search',
            hintStyle: TextStyle(
              color: isDark ? AppColors.mutedDark : AppColors.mutedLight,
              fontSize: 14,
            ),
            prefixIcon: const Icon(AppIcons.search, size: 19),
            prefixIconColor: isDark
                ? AppColors.mutedDark
                : AppColors.mutedLight,
            contentPadding: const EdgeInsets.symmetric(vertical: 0),
            filled: true,
            fillColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: AppColors.accent),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabs(BuildContext context, bool isTamil, bool isSinhala) {
    final labels = isTamil
        ? ['படிக்காதவை', 'அரட்டைகள்', 'சேனல்கள்', 'விருப்பமானவை', 'குழுக்கள்']
        : isSinhala
        ? ['නොකියවූ', 'කතාබස්', 'නාලිකා', 'ප්‍රියතම', 'කණ්ඩායම්']
        : ['Unread', 'Chats', 'Channels', 'Favorites', 'Groups'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(labels.length, (index) {
            final selected = _selectedTab == index;
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Material(
                key: ValueKey('admin-chat-filter-$index'),
                color: selected
                    ? AppColors.accent
                    : (Theme.of(context).brightness == Brightness.dark
                          ? AppColors.surfaceDark
                          : AppColors.surfaceLight),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() {
                    _selectedTab = index;
                    _isChannelOpen = false;
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: selected
                            ? Colors.white
                            : (Theme.of(context).brightness == Brightness.dark
                                  ? AppColors.inkDark
                                  : AppColors.mutedLight),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildMobileList(BuildContext context, bool isTamil, bool isSinhala) {
    return _buildFilteredList(context, isTamil, isSinhala, wide: false);
  }

  Widget _buildWideList(BuildContext context, bool isTamil, bool isSinhala) {
    return _buildFilteredList(context, isTamil, isSinhala, wide: true);
  }

  Widget _buildFilteredList(
    BuildContext context,
    bool isTamil,
    bool isSinhala, {
    required bool wide,
  }) {
    final listPadding = EdgeInsets.fromLTRB(
      wide ? 8 : 12,
      4,
      wide ? 8 : 12,
      12,
    );

    switch (_selectedTab) {
      case 1:
        final members = _members
            .where(
              (member) => _matchesSearch('${member.name} ${member.groupName}'),
            )
            .toList();
        final contacts = _localContacts
            .where((contact) => _matchesSearch(contact.name))
            .toList();
        if (members.isEmpty && contacts.isEmpty) {
          return _buildInboxEmpty(context, isTamil, isSinhala);
        }
        return ListView(
          padding: listPadding,
          children: [
            for (final member in members) _buildMemberTile(member),
            for (final contact in contacts) _buildLocalContactTile(contact),
          ],
        );
      case 2:
        return ListView(
          padding: listPadding,
          children: [
            if (_matchesSearch(_channelName))
              _buildChannelTile(
                context,
                isTamil,
                isSinhala,
                name: _channelName,
              ),
            for (final channel in _localChannels)
              if (_matchesSearch(channel))
                _buildChannelTile(context, isTamil, isSinhala, name: channel),
          ],
        );
      case 4:
        final groups = _groups
            .where((group) => _matchesSearch(group.name))
            .toList();
        if (groups.isEmpty) {
          return _buildInboxEmpty(context, isTamil, isSinhala);
        }
        return ListView(
          padding: listPadding,
          children: [for (final group in groups) _buildGroupTile(group)],
        );
      default:
        return _buildInboxEmpty(context, isTamil, isSinhala);
    }
  }

  Widget _buildMemberTile(MemberModel member) {
    final group = _groupForMember(member);
    final messages = group == null
        ? const <MemberChatMessage>[]
        : _chatStore.messagesFor(
            groupId: _chatGroupId(group),
            conversationId: 'admin:${_chatGroupId(group)}:${member.id}',
            viewerId: _adminId,
          );
    final preview = messages.isEmpty ? member.groupName : messages.last.content;

    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.accentLight,
          child: Text(
            member.initial.isEmpty ? member.name[0] : member.initial,
            style: const TextStyle(
              color: AppColors.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        title: Text(member.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: () => _openMemberConversation(member),
      ),
    );
  }

  Widget _buildLocalContactTile(_LocalChatContact contact) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: AppColors.accentLight,
          child: Icon(Icons.person_outline, color: AppColors.accent),
        ),
        title: Text(contact.name),
        subtitle: Text(contact.phone),
        onTap: () => _openLocalContactConversation(contact),
      ),
    );
  }

  Widget _buildGroupTile(GroupModel group) {
    final messages = _messagesForGroup(group);
    final preview = messages.isEmpty
        ? '${group.memberCount} members'
        : messages.last.content;
    return Material(
      color: Colors.transparent,
      child: ListTile(
        key: ValueKey('admin-chat-group-${group.id}'),
        leading: CircleAvatar(
          backgroundColor: AppColors.accentLight,
          child: const Icon(Icons.groups_outlined, color: AppColors.accent),
        ),
        title: Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: () => _openGroupConversation(group),
      ),
    );
  }

  Widget _buildChannelTile(
    BuildContext context,
    bool isTamil,
    bool isSinhala, {
    required String name,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        selected: _isChannelOpen,
        selectedTileColor: isDark
            ? AppColors.accent.withValues(alpha: 0.18)
            : AppColors.accentLight,
        leading: CircleAvatar(
          backgroundColor: AppColors.accentLight,
          child: const Icon(Icons.tag, color: AppColors.accent, size: 20),
        ),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          isTamil
              ? '42 பேர் செயலில்'
              : isSinhala
              ? '42ක් සක්‍රියයි'
              : '42 active',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: const Icon(Icons.chevron_right_rounded, size: 20),
        onTap: () => setState(() {
          _activeChannelName = name;
          _isChannelOpen = true;
        }),
      ),
    );
  }

  Widget _buildInboxEmpty(BuildContext context, bool isTamil, bool isSinhala) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          _selectedTab == 0
              ? (isTamil
                    ? 'படிக்காத செய்திகள் இல்லை.'
                    : isSinhala
                    ? 'නොකියවූ පණිවිඩ නැත.'
                    : 'You’re all caught up.')
              : (isTamil
                    ? 'இன்னும் அரட்டைகள் இல்லை. உரையாடலைத் தொடங்குங்கள்.'
                    : isSinhala
                    ? 'තවම කතාබස් නැත. සංවාදයක් ආරම්භ කරන්න.'
                    : 'No chats yet. Start a conversation.'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.mutedDark
                : AppColors.mutedLight,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildProfileStatus(
    BuildContext context,
    bool isTamil,
    bool isSinhala,
  ) {
    final session = ref.watch(sessionProvider);
    final displayName = session?.user.displayName.trim().isNotEmpty == true
        ? session!.user.displayName
        : 'Airo Techhub Member';
    final initials = displayName
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = _statusColor(_chatStatus);
    final statusLabel = _statusLabel(_chatStatus, isTamil, isSinhala);

    return InkWell(
      onTap: () => _showStatusMenu(context, displayName, initials),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: isDark ? AppColors.lineDark : AppColors.lineLight,
            ),
          ),
        ),
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: AppColors.accentLight,
                  child: Text(
                    initials.isEmpty ? 'A' : initials,
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? AppColors.cardDark : Colors.white,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      color: isDark
                          ? AppColors.mutedDark
                          : AppColors.mutedLight,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppColors.mutedLight,
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'busy':
      case 'do-not-disturb':
        return status == 'busy' ? Colors.redAccent : Colors.red;
      case 'be-right-back':
      case 'appear-away':
        return Colors.amber;
      case 'appear-offline':
        return const Color(0xFF94A3B8);
      case 'available':
      default:
        return AppColors.success;
    }
  }

  String _statusLabel(String status, bool isTamil, bool isSinhala) {
    if (isTamil) {
      switch (status) {
        case 'busy':
          return 'பிஸியாக';
        case 'do-not-disturb':
          return 'தொந்தரவு செய்யாதீர்கள்';
        case 'be-right-back':
          return 'விரைவில் திரும்புவேன்';
        case 'appear-away':
          return 'வெளியில் இருக்கிறேன்';
        case 'appear-offline':
          return 'ஆஃப்லைனாகத் தோன்ற';
        case 'available':
        default:
          return 'செயலில்';
      }
    }

    if (isSinhala) {
      switch (status) {
        case 'busy':
          return 'කාර්යබහුලයි';
        case 'do-not-disturb':
          return 'බාධා නොකරන්න';
        case 'be-right-back':
          return 'ඉක්මනින් ආපසු එන්නම්';
        case 'appear-away':
          return 'දුරස්ව සිටින ලෙස පෙන්වන්න';
        case 'appear-offline':
          return 'නොබැඳි ලෙස පෙන්වන්න';
        case 'available':
        default:
          return 'ලබා ගත හැක';
      }
    }

    switch (status) {
      case 'busy':
        return 'Busy';
      case 'do-not-disturb':
        return 'Do not disturb';
      case 'be-right-back':
        return 'Be right back';
      case 'appear-away':
        return 'Appear away';
      case 'appear-offline':
        return 'Appear offline';
      case 'available':
      default:
        return 'Available';
    }
  }

  Future<void> _showStatusMenu(
    BuildContext context,
    String displayName,
    String initials,
  ) async {
    final language = ref.read(languageProvider);
    final isTamil = language == 'ta';
    final isSinhala = language == 'si';
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final anchor = context.findRenderObject() as RenderBox;
    final topLeft = anchor.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = anchor.localToGlobal(
      anchor.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromPoints(topLeft, bottomRight),
        Offset.zero & overlay.size,
      ),
      constraints: const BoxConstraints(minWidth: 310, maxWidth: 655),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      items: [
        PopupMenuItem<String>(
          enabled: false,
          height: 74,
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.accentLight,
                child: Text(
                  initials.isEmpty ? 'A' : initials,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    isTamil
                        ? 'நிர்வாகி'
                        : isSinhala
                        ? 'පරිපාලක'
                        : 'Admin',
                    style: TextStyle(color: AppColors.mutedLight),
                  ),
                ],
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'available',
          child: _StatusMenuRow(
            color: AppColors.success,
            label: _statusLabel('available', isTamil, isSinhala),
            selected: _chatStatus == 'available',
          ),
        ),
        PopupMenuItem(
          value: 'busy',
          child: _StatusMenuRow(
            color: Colors.redAccent,
            label: _statusLabel('busy', isTamil, isSinhala),
            selected: _chatStatus == 'busy',
          ),
        ),
        PopupMenuItem(
          value: 'do-not-disturb',
          child: _StatusMenuRow(
            color: Colors.red,
            label: _statusLabel('do-not-disturb', isTamil, isSinhala),
            showMinus: true,
            selected: _chatStatus == 'do-not-disturb',
          ),
        ),
        PopupMenuItem(
          value: 'be-right-back',
          child: _StatusMenuRow(
            color: Colors.amber,
            label: _statusLabel('be-right-back', isTamil, isSinhala),
            selected: _chatStatus == 'be-right-back',
          ),
        ),
        PopupMenuItem(
          value: 'appear-away',
          child: _StatusMenuRow(
            color: Colors.amber,
            label: _statusLabel('appear-away', isTamil, isSinhala),
            selected: _chatStatus == 'appear-away',
          ),
        ),
        PopupMenuItem(
          value: 'appear-offline',
          child: _StatusMenuRow(
            color: Color(0xFF94A3B8),
            label: _statusLabel('appear-offline', isTamil, isSinhala),
            selected: _chatStatus == 'appear-offline',
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'reset',
          child: Text(
            isTamil
                ? 'நிலையை மீட்டமை'
                : isSinhala
                ? 'තත්ත්වය යළි පිහිටුවන්න'
                : 'Reset status',
            style: TextStyle(color: AppColors.mutedLight),
          ),
        ),
      ],
    );

    if (selected == null) return;
    final status = selected == 'reset' ? 'available' : selected;
    await ref.read(storageServiceProvider).setChatStatus(status);
    if (!mounted) return;
    setState(() => _chatStatus = status);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          selected == 'reset'
              ? (isTamil
                    ? 'நிலை மீட்டமைக்கப்பட்டது.'
                    : isSinhala
                    ? 'තත්ත්වය යළි පිහිටුවන ලදී.'
                    : 'Status reset to Available.')
              : (isTamil
                    ? 'நிலை ${_statusLabel(status, isTamil, isSinhala)} என மாற்றப்பட்டது.'
                    : isSinhala
                    ? 'තත්ත්වය ${_statusLabel(status, isTamil, isSinhala)} ලෙස වෙනස් කරන ලදී.'
                    : 'Status changed to ${_statusLabel(status, false, false)}.'),
        ),
      ),
    );
  }

  Widget _buildEmptyConversation(
    BuildContext context,
    bool isTamil,
    bool isSinhala,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              AppIcons.conversation,
              size: 44,
              color: isDark ? AppColors.mutedDark : AppColors.lineLight,
            ),
            const SizedBox(height: 14),
            Text(
              isTamil
                  ? 'செய்தி அனுப்ப அரட்டையைத் தேர்ந்தெடுக்கவும்'
                  : isSinhala
                  ? 'පණිවිඩ යැවීමට කතාබසක් තෝරන්න'
                  : 'Pick a chat to start messaging',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              isTamil
                  ? 'அரட்டையைத் தொடங்கவும், சேனலை உருவாக்கவும் அல்லது பட்டியலிலிருந்து உரையாடலைத் திறக்கவும்.'
                  : isSinhala
                  ? 'කතාබසක් අරඹන්න, නාලිකාවක් සාදන්න, නැතහොත් ලැයිස්තුවෙන් සංවාදයක් විවෘත කරන්න.'
                  : 'Start a chat, create a channel, or open a conversation from the list.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? AppColors.mutedDark : AppColors.mutedLight,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConversation(BuildContext context, {bool compact = false}) {
    final language = ref.watch(languageProvider);
    final isTamil = language == 'ta';
    final isSinhala = language == 'si';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(compact ? 8 : 16, 8, 12, 8),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            border: Border(
              bottom: BorderSide(
                color: isDark ? AppColors.lineDark : AppColors.lineLight,
              ),
            ),
          ),
          child: Row(
            children: [
              if (compact)
                IconButton(
                  tooltip: isTamil
                      ? 'பின்னால்'
                      : isSinhala
                      ? 'කතාබස් වෙත ආපසු'
                      : 'Back to chats',
                  icon: const Icon(AppIcons.back),
                  onPressed: () => setState(() => _isChannelOpen = false),
                ),
              const Icon(Icons.tag, color: AppColors.accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _activeChannelName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isTamil
                      ? '42 செயலில்'
                      : isSinhala
                      ? '42ක් සක්‍රියයි'
                      : '42 active',
                  style: const TextStyle(
                    color: AppColors.success,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _messages.length,
            itemBuilder: (context, index) =>
                _buildMessageBubble(context, _messages[index], isDark),
          ),
        ),
        _buildMessageComposer(context, isTamil, isSinhala, isDark),
      ],
    );
  }

  Widget _buildMessageComposer(
    BuildContext context,
    bool isTamil,
    bool isSinhala,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        border: Border(
          top: BorderSide(
            color: isDark ? AppColors.lineDark : AppColors.lineLight,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            IconButton(
              tooltip: isTamil
                  ? 'கோப்பை இணைக்கவும்'
                  : isSinhala
                  ? 'ගොනුව අමුණන්න'
                  : 'Attach file',
              icon: const Icon(AppIcons.attach, color: AppColors.mutedLight),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isTamil
                          ? 'கோப்பு இணைப்பு விரைவில் கிடைக்கும்.'
                          : isSinhala
                          ? 'ගොනු ඇමුණුම් ළඟදීම ලබා ගත හැක.'
                          : 'File attachments are coming soon.',
                    ),
                  ),
                );
              },
            ),
            Expanded(
              child: TextField(
                controller: _messageController,
                textInputAction: TextInputAction.send,
                decoration: InputDecoration(
                  hintText: isTamil
                      ? 'செய்தியை உள்ளிடவும்...'
                      : isSinhala
                      ? 'පණිවිඩයක් ටයිප් කරන්න...'
                      : 'Type a message...',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: isDark ? AppColors.surfaceDark : AppColors.bgLight,
                ),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: isTamil
                  ? 'அனுப்பு'
                  : isSinhala
                  ? 'පණිවිඩය යවන්න'
                  : 'Send message',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(AppIcons.send, size: 18),
              onPressed: _sendMessage,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    BuildContext context,
    ChatMessage msg,
    bool isDark,
  ) {
    return Align(
      alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: msg.isMe
              ? AppColors.accent
              : (isDark ? AppColors.cardDark : AppColors.surfaceLight),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: msg.isMe ? const Radius.circular(16) : Radius.zero,
            bottomRight: msg.isMe ? Radius.zero : const Radius.circular(16),
          ),
          border: msg.isMe
              ? null
              : Border.all(
                  color: isDark ? AppColors.lineDark : AppColors.lineLight,
                ),
        ),
        child: Column(
          crossAxisAlignment: msg.isMe
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (!msg.isMe) ...[
              Text(
                msg.senderName,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  color: AppColors.brandBlue,
                ),
              ),
              const SizedBox(height: 2),
            ],
            Text(
              msg.text,
              style: TextStyle(
                color: msg.isMe
                    ? Colors.white
                    : (isDark ? AppColors.inkDark : AppColors.inkLight),
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${msg.timestamp.hour.toString().padLeft(2, '0')}:${msg.timestamp.minute.toString().padLeft(2, '0')}',
              style: TextStyle(
                color: msg.isMe ? Colors.white70 : AppColors.mutedLight,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalChatContact {
  const _LocalChatContact({
    required this.id,
    required this.name,
    required this.phone,
  });

  final String id;
  final String name;
  final String phone;
}

enum _AdminNewChatAction { group, channel, contact }

class _AdminNewChatScreen extends StatefulWidget {
  const _AdminNewChatScreen({required this.contacts, required this.translate});

  final List<MemberChatContact> contacts;
  final String Function(String) translate;

  @override
  State<_AdminNewChatScreen> createState() => _AdminNewChatScreenState();
}

class _AdminNewChatScreenState extends State<_AdminNewChatScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final contacts = widget.contacts
        .where((contact) => contact.name.toLowerCase().contains(query))
        .toList();

    return Scaffold(
      appBar: AppBar(title: Text(widget.translate('New chat'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              key: const ValueKey('admin-new-chat-search'),
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: widget.translate('Search name or number'),
                prefixIcon: const Icon(Icons.search),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                _buildAction(
                  context,
                  icon: Icons.group_add_outlined,
                  label: widget.translate('New group'),
                  action: _AdminNewChatAction.group,
                ),
                _buildAction(
                  context,
                  icon: Icons.campaign_outlined,
                  label: widget.translate('New channel'),
                  action: _AdminNewChatAction.channel,
                ),
                _buildAction(
                  context,
                  icon: Icons.person_add_alt_outlined,
                  label: widget.translate('New contact'),
                  action: _AdminNewChatAction.contact,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    widget.translate('All Contacts'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (contacts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      widget.translate('No contacts found'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: AppColors.mutedLight),
                    ),
                  )
                else
                  for (final contact in contacts)
                    _buildContact(context, contact),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required _AdminNewChatAction action,
  }) {
    return ListTile(
      minVerticalPadding: 8,
      leading: CircleAvatar(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        child: Icon(icon),
      ),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      onTap: () => Navigator.pop(context, action),
    );
  }

  Widget _buildContact(BuildContext context, MemberChatContact contact) {
    final isGroup = contact.type == ChatContactType.group;
    final isChannel = contact.id.startsWith('channel:');
    final subtitle = isChannel
        ? widget.translate('Channel')
        : isGroup
        ? widget.translate('Group')
        : widget.translate('Student');

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: AppColors.accentLight,
        foregroundColor: AppColors.accent,
        child: isGroup
            ? Icon(isChannel ? Icons.campaign_outlined : Icons.groups_outlined)
            : Text(
                contact.name.isEmpty
                    ? '?'
                    : contact.name.characters.first.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
      ),
      title: Text(contact.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle),
      onTap: () => Navigator.pop(context, contact),
    );
  }
}

class _AdminNewGroupScreen extends StatefulWidget {
  const _AdminNewGroupScreen({required this.members});

  final List<ChatPerson> members;

  @override
  State<_AdminNewGroupScreen> createState() => _AdminNewGroupScreenState();
}

class _AdminNewGroupScreenState extends State<_AdminNewGroupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _create() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _nameController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    const teal = AppColors.accent;

    return Scaffold(
      appBar: AppBar(title: const Text('New group')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 52,
                        backgroundColor: teal.withValues(alpha: 0.15),
                        child: const Icon(Icons.groups, size: 48, color: teal),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Center(child: Text('Add group photo')),
                    const SizedBox(height: 28),
                    TextFormField(
                      key: const ValueKey('admin-new-group-name'),
                      controller: _nameController,
                      maxLength: 100,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: 'Group name',
                        hintText: 'Enter group name',
                        prefixIcon: const Icon(Icons.edit),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a group name'
                          : null,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Members: ${widget.members.length}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: widget.members.map((member) {
                        final initial = member.name.isEmpty
                            ? '?'
                            : member.name.characters.first.toUpperCase();
                        return SizedBox(
                          width: 75,
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 25,
                                backgroundColor: teal.withValues(alpha: 0.15),
                                child: Text(
                                  initial,
                                  style: const TextStyle(
                                    color: teal,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                member.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 32),
                    FilledButton.icon(
                      onPressed: _create,
                      style: FilledButton.styleFrom(
                        backgroundColor: teal,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 50),
                      ),
                      icon: const Icon(Icons.check),
                      label: const Text('Create group'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminNewContactScreen extends StatefulWidget {
  const _AdminNewContactScreen({required this.chooseCountry});

  final Future<String?> Function(BuildContext) chooseCountry;

  @override
  State<_AdminNewContactScreen> createState() => _AdminNewContactScreenState();
}

class _AdminNewContactScreenState extends State<_AdminNewContactScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  String _countryCode = '+94';

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final digits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    final localNumber = digits.startsWith('0') ? digits.substring(1) : digits;
    Navigator.pop(
      context,
      _LocalChatContact(
        id: 'contact_${DateTime.now().microsecondsSinceEpoch}',
        name: _nameController.text.trim(),
        phone: '${_countryCode.replaceAll('+', '')}$localNumber',
      ),
    );
  }

  Future<void> _selectCountry() async {
    final selected = await widget.chooseCountry(context);
    if (selected == null || !mounted) return;
    setState(() => _countryCode = selected);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New contact'),
        actions: [
          TextButton(onPressed: _save, child: const Text('Save')),
          const SizedBox(width: 8),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          children: [
            Center(
              child: CircleAvatar(
                radius: 38,
                backgroundColor: AppColors.accentLight,
                foregroundColor: AppColors.accent,
                child: const Icon(Icons.add_a_photo_outlined, size: 28),
              ),
            ),
            const SizedBox(height: 28),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Name',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? 'Enter a name' : null,
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 8),
                  child: TextButton(
                    key: const ValueKey('admin-new-contact-country-code'),
                    onPressed: _selectCountry,
                    child: Text(_countryCode),
                  ),
                ),
                Expanded(
                  child: TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone number',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: (value) {
                      final digits = (value ?? '').replaceAll(
                        RegExp(r'\D'),
                        '',
                      );
                      return digits.length == 10
                          ? null
                          : 'Enter exactly 10 digits';
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusMenuRow extends StatelessWidget {
  const _StatusMenuRow({
    required this.color,
    required this.label,
    this.selected = false,
    this.showMinus = false,
  });

  final Color color;
  final String label;
  final bool selected;
  final bool showMinus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: showMinus
              ? const Icon(Icons.remove, color: Colors.white, size: 15)
              : null,
        ),
        const SizedBox(width: 14),
        Expanded(child: Text(label)),
        Icon(
          selected ? Icons.check : Icons.chevron_right,
          color: selected ? AppColors.accent : AppColors.mutedLight,
          size: 20,
        ),
      ],
    );
  }
}
