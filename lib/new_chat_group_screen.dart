import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'chat_contact_store.dart';

class NewChatGroupScreen extends StatefulWidget {
  final int memberId;

  const NewChatGroupScreen({super.key, required this.memberId});

  @override
  State<NewChatGroupScreen> createState() => _NewChatGroupScreenState();
}

class _NewChatGroupScreenState extends State<NewChatGroupScreen> {
  static const teal = Color(0xFF1B9A85);

  List<SavedChatContact> _contacts = [];
  final Set<String> _selected = {};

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

  void _toggleContact(SavedChatContact contact) {
    setState(() {
      if (_selected.contains(contact.phone)) {
        _selected.remove(contact.phone);
      } else {
        _selected.add(contact.phone);
      }
    });
  }

  List<SavedChatContact> get _selectedContacts =>
      _contacts.where((contact) => _selected.contains(contact.phone)).toList();

  Widget _avatar(SavedChatContact contact) {
    return CircleAvatar(
      backgroundColor: teal.withValues(alpha: 0.15),
      child: Text(
        contact.name.isEmpty
            ? '?'
            : contact.name.characters.first.toUpperCase(),
        style: const TextStyle(color: teal, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final filtered = _contacts.where((contact) {
      final query = _query.toLowerCase();
      final digits = query.replaceAll(RegExp(r'\D'), '');

      return contact.name.toLowerCase().contains(query) ||
          (digits.isNotEmpty && contact.phone.contains(digits));
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_tr('New group')),
            Text(
              '${_selected.length} ${_tr('selected')}',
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

            if (_selected.isNotEmpty)
              SizedBox(
                height: 95,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _selectedContacts.length,
                  itemBuilder: (context, index) {
                    final contact = _selectedContacts[index];

                    return Padding(
                      padding: const EdgeInsets.all(6),
                      child: SizedBox(
                        width: 70,
                        child: Column(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                _avatar(contact),
                                Positioned(
                                  right: -5,
                                  bottom: -3,
                                  child: GestureDetector(
                                    onTap: () => _toggleContact(contact),
                                    child: const CircleAvatar(
                                      radius: 10,
                                      backgroundColor: teal,
                                      child: Icon(
                                        Icons.close,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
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
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final contact = filtered[index];

                        return ListTile(
                          leading: _avatar(contact),
                          title: Text(contact.name),
                          subtitle: Text('+${contact.phone}'),
                          trailing: Checkbox(
                            activeColor: teal,
                            value: _selected.contains(contact.phone),
                            onChanged: (_) => _toggleContact(contact),
                          ),
                          onTap: () => _toggleContact(contact),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: _selected.isEmpty
          ? null
          : FloatingActionButton(
              backgroundColor: teal,
              foregroundColor: Colors.white,
              tooltip: _tr('Next'),
              onPressed: () {
                Navigator.pop(context, _selectedContacts);
              },
              child: const Icon(Icons.arrow_forward),
            ),
    );
  }
}
