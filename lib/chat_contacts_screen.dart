import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'chat_contact_store.dart';
import 'new_chat_contact_screen.dart';

class ChatContactsScreen extends StatefulWidget {
  final int memberId;

  const ChatContactsScreen({super.key, required this.memberId});

  @override
  State<ChatContactsScreen> createState() => _ChatContactsScreenState();
}

class _ChatContactsScreenState extends State<ChatContactsScreen> {
  static const teal = Color(0xFF1B9A85);

  List<SavedChatContact> _contacts = [];
  String _query = '';
  bool _loading = true;
  bool _loadFailed = false;

  String _tr(String value) => AppSettings.instance.tr(value);

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  Future<void> _loadContacts() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });

    try {
      final contacts = await ChatContactStore.load(widget.memberId);

      contacts.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );

      if (!mounted) return;

      setState(() {
        _contacts = contacts;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _addContact() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NewChatContactScreen(memberId: widget.memberId),
      ),
    );

    if (!mounted || saved != true) return;

    await _loadContacts();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final filtered = _contacts.where((contact) {
      final query = _query.toLowerCase();
      final digits = query.replaceAll(RegExp(r'\D'), '');

      return contact.name.toLowerCase().contains(query) ||
          (digits.isNotEmpty &&
              (contact.phone.contains(digits) ||
                  (digits.startsWith('0') &&
                      contact.phone.contains('94${digits.substring(1)}'))));
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_tr('All contacts')),
            Text(
              '${_contacts.length} ${_tr('Contacts')}',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                onChanged: (value) {
                  setState(() => _query = value.trim());
                },
                decoration: InputDecoration(
                  hintText: _tr('Search contacts'),
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: teal,
                child: Icon(Icons.person_add, color: Colors.white),
              ),
              title: Text(_tr('New contact')),
              onTap: _addContact,
            ),
            const Divider(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _loadFailed
                  ? Center(
                      child: TextButton(
                        onPressed: _loadContacts,
                        child: Text(_tr('Retry')),
                      ),
                    )
                  : filtered.isEmpty
                  ? Center(child: Text(_tr('No contacts found')))
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 16),
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final contact = filtered[index];

                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: teal,
                            child: Text(
                              contact.name.isEmpty
                                  ? '?'
                                  : contact.name.characters.first.toUpperCase(),
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          title: Text(contact.name),
                          subtitle: Text('+${contact.phone}'),

                          onTap: () {
                            Navigator.pop(context, contact);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
