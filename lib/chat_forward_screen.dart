import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'member_chat_contact.dart';

class ChatForwardScreen extends StatefulWidget {
  final List<MemberChatContact> contacts;
  final int messageCount;
  final String Function(String value)? translate;

  const ChatForwardScreen({
    super.key,
    required this.contacts,
    required this.messageCount,
    this.translate,
  });

  @override
  State<ChatForwardScreen> createState() => _ChatForwardScreenState();
}

class _ChatForwardScreenState extends State<ChatForwardScreen> {
  final Set<String> _selectedIds = {};
  final _searchController = TextEditingController();

  bool _searchOpen = false;
  String _query = '';

  static const _accent = Color(0xFF1B9A85);

  String _tr(String value) =>
      widget.translate?.call(value) ?? AppSettings.instance.tr(value);

  List<MemberChatContact> get _selectedContacts => widget.contacts
      .where((contact) => _selectedIds.contains(contact.id))
      .toList();

  String _role(MemberChatContact contact) {
    return switch (contact.type) {
      ChatContactType.teacher => _tr('Teacher'),
      ChatContactType.student => _tr('Student'),
      ChatContactType.group => _tr('Group'),
    };
  }

  void _toggle(MemberChatContact contact) {
    setState(() {
      if (_selectedIds.contains(contact.id)) {
        _selectedIds.remove(contact.id);
      } else {
        _selectedIds.add(contact.id);
      }
    });
  }

  Widget _avatar(MemberChatContact contact, {double radius = 23}) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: _accent.withValues(alpha: 0.15),
      child: Icon(
        contact.type == ChatContactType.group ? Icons.groups : Icons.person,
        color: _accent,
        size: radius,
      ),
    );
  }

  Widget _buildSelectedContacts() {
    if (_selectedIds.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(10),
            itemCount: _selectedContacts.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final contact = _selectedContacts[index];

              return GestureDetector(
                onTap: () => _toggle(contact),
                child: SizedBox(
                  width: 65,
                  child: Column(
                    children: [
                      Stack(
                        children: [
                          _avatar(contact),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: _accent,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        contact.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }

  Widget _buildContact(MemberChatContact contact) {
    final selected = _selectedIds.contains(contact.id);

    return Material(
      color: Colors.transparent,
      child: ListTile(
        onTap: () => _toggle(contact),
        leading: _avatar(contact),
        title: Text(contact.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(_role(contact)),
        trailing: Icon(
          selected ? Icons.check_circle : Icons.radio_button_unchecked,
          color: selected ? _accent : Theme.of(context).colorScheme.outline,
        ),
      ),
    );
  }

  Widget _buildFooter() {
    if (_selectedIds.isEmpty) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            top: BorderSide(color: Theme.of(context).dividerColor),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _selectedContacts.map((contact) => contact.name).join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            FloatingActionButton(
              heroTag: 'forward_messages',
              backgroundColor: _accent,
              tooltip: _tr('Forward'),
              onPressed: () {
                Navigator.pop(context, Set<String>.from(_selectedIds));
              },
              child: const Icon(Icons.send, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final contacts = widget.contacts.where((contact) {
      return _query.isEmpty ||
          contact.name.toLowerCase().contains(_query) ||
          _role(contact).toLowerCase().contains(_query);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: _tr('Search contacts'),
                  border: InputBorder.none,
                ),
                onChanged: (value) {
                  setState(() {
                    _query = value.trim().toLowerCase();
                  });
                },
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_tr('Forward to...')),
                  Text(
                    '${widget.messageCount} ${_tr('messages')}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
        actions: [
          IconButton(
            tooltip: _tr(_searchOpen ? 'Close search' : 'Search'),
            icon: Icon(_searchOpen ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                _query = '';
                _searchController.clear();
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSelectedContacts(),
          Expanded(
            child: contacts.isEmpty
                ? Center(child: Text(_tr('No contacts found')))
                : ListView.builder(
                    itemCount: contacts.length,
                    itemBuilder: (context, index) =>
                        _buildContact(contacts[index]),
                  ),
          ),
          _buildFooter(),
        ],
      ),
    );
  }
}
