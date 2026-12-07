import 'app_lock.dart';
import 'chat_settings_store.dart';

import 'dart:convert';

import 'package:image_picker/image_picker.dart';

import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'member_chat_contact.dart';
import 'chat_profile_avatar.dart';
import 'mock_data.dart';
import 'chat_group_store.dart';
import 'chat_contact_store.dart';

class ChatContactDetailsScreen extends StatefulWidget {
  final MemberChatContact contact;
  final ValueChanged<String> onAction;
  final int mediaCount;
  final int? ownerMemberId;
  final int? classGroupId;
  final bool isBlocked;

  const ChatContactDetailsScreen({
    super.key,
    required this.contact,
    required this.onAction,
    this.mediaCount = 0,
    this.ownerMemberId,
    this.classGroupId,
    this.isBlocked = false,
  });

  @override
  State<ChatContactDetailsScreen> createState() =>
      _ChatContactDetailsScreenState();
}

class _ChatContactDetailsScreenState extends State<ChatContactDetailsScreen> {
  MemberChatContact get contact => widget.contact;
  int get mediaCount => widget.mediaCount;
  bool get isBlocked => widget.isBlocked;
  ValueChanged<String> get onAction => widget.onAction;

  SavedChatGroup? _group;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadGroup();
  }

  Future<void> _loadGroup() async {
    try {
      if (widget.ownerMemberId == null ||
          widget.classGroupId == null ||
          contact.type != ChatContactType.group) {
        return;
      }

      final groups = await ChatGroupStore.load(
        memberId: widget.ownerMemberId!,
        classGroupId: widget.classGroupId!,
      );

      if (!mounted) return;

      for (final group in groups) {
        if (group.id == contact.id) {
          _group = group;
          break;
        }
      }
    } catch (_) {
      _notify('Could not load group');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr(message))));
  }

  Future<void> _updateGroup({
    String? name,
    List<SavedChatContact>? members,
  }) async {
    if (_group == null || _saving) return;

    setState(() => _saving = true);

    try {
      final updated = await ChatGroupStore.updateGroup(
        memberId: widget.ownerMemberId!,
        classGroupId: widget.classGroupId!,
        groupId: contact.id,
        name: name,
        members: members,
      );

      if (mounted) setState(() => _group = updated);
    } catch (_) {
      _notify('Could not update group');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editGroupName() async {
    if (_group == null || _saving) return;

    String name = _group!.name;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('Edit group name')),
        content: TextFormField(
          initialValue: name,
          maxLength: 100,
          onChanged: (value) => name = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_tr('Cancel')),
          ),
          TextButton(
            onPressed: () {
              if (name.trim().isNotEmpty) {
                Navigator.pop(ctx, name.trim());
              }
            },
            child: Text(_tr('Save')),
          ),
        ],
      ),
    );

    if (!mounted || result == null) return;
    await _updateGroup(name: result);
  }

  Future<void> _addMembers() async {
    if (_group == null || _saving) return;

    try {
      final contacts = await ChatContactStore.load(widget.ownerMemberId!);

      if (!mounted) return;

      final existing = _group!.members
          .map((m) => ChatContactStore.normalizePhone(m.phone))
          .toSet();

      final available = contacts
          .where(
            (c) => !existing.contains(ChatContactStore.normalizePhone(c.phone)),
          )
          .toList();

      if (available.isEmpty) {
        _notify('No additional saved contacts');
        return;
      }

      final selected = <SavedChatContact>{};

      final result = await showDialog<List<SavedChatContact>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => AlertDialog(
            title: Text(_tr('Add members')),
            content: SizedBox(
              width: 360,
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final person in available)
                    CheckboxListTile(
                      title: Text(person.name),
                      subtitle: Text(person.phone),
                      value: selected.contains(person),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) {
                          selected.add(person);
                        } else {
                          selected.remove(person);
                        }
                      }),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(_tr('Cancel')),
              ),
              TextButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, selected.toList()),
                child: Text(_tr('Add')),
              ),
            ],
          ),
        ),
      );

      if (!mounted || result == null) return;

      await _updateGroup(members: [..._group!.members, ...result]);
    } catch (_) {
      _notify('Could not load contacts');
    }
  }

  Future<void> _removeMember(SavedChatContact person) async {
    if (_group == null || _saving) return;

    if (_group!.members.length <= 1) {
      _notify('Keep at least one group member');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('Remove member')),
        content: Text(person.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_tr('Remove')),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    await _updateGroup(
      members: _group!.members.where((m) => m.phone != person.phone).toList(),
    );
  }

  String? _contactPhoto;
  bool _photoChanged = false;

  bool get _canEditPhoto =>
      widget.ownerMemberId != null &&
      (_group != null || contact.id.startsWith('saved:'));

  String? get _profilePhoto => _group != null
      ? _group!.photoBase64
      : _photoChanged
      ? _contactPhoto
      : contact.photoBase64;

  Future<void> _editPhoto() async {
    if (!_canEditPhoto || _saving) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: Text(_tr('Camera')),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(_tr('Gallery')),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            if (_profilePhoto != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: Text(_tr('Remove photo')),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );

    if (!mounted || action == null || _saving) return;

    setState(() => _saving = true);

    try {
      String? photo;

      if (action != 'remove') {
        final image = await ImagePicker().pickImage(
          source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 512,
          maxHeight: 512,
          imageQuality: 80,
        );

        if (!mounted || image == null) return;

        if (await image.length() > 1024 * 1024) {
          _notify('Photo must be under 1 MB');
          return;
        }

        final bytes = await image.readAsBytes();

        if (!mounted) return;

        if (bytes.length > 1024 * 1024) {
          _notify('Photo must be under 1 MB');
          return;
        }

        photo = base64Encode(bytes);
      }

      if (_group != null) {
        await ChatGroupStore.updatePhoto(
          memberId: widget.ownerMemberId!,
          classGroupId: widget.classGroupId!,
          groupId: contact.id,
          photoBase64: photo,
        );

        if (!mounted) return;

        await _loadGroup();
      } else {
        await ChatContactStore.updatePhoto(
          memberId: widget.ownerMemberId!,
          phone: contact.id.substring(6),
          photoBase64: photo,
        );

        if (!mounted) return;

        setState(() {
          _contactPhoto = photo;
          _photoChanged = true;
        });
      }

      _notify(action == 'remove' ? 'Photo removed' : 'Profile photo updated');
    } catch (_) {
      _notify('Could not update profile photo');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _updatedContactName;

  String get _profileName =>
      _group?.name ?? _updatedContactName ?? contact.name;

  bool get _canEditContactName =>
      widget.ownerMemberId != null && contact.id.startsWith('saved:');

  Future<void> _editContactName() async {
    if (!_canEditContactName || _saving) return;

    String name = _profileName;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('Edit contact name')),
        content: TextFormField(
          initialValue: name,
          maxLength: 100,
          autofocus: true,
          onChanged: (value) => name = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_tr('Cancel')),
          ),
          TextButton(
            onPressed: () {
              if (name.trim().isNotEmpty) {
                Navigator.pop(ctx, name.trim());
              }
            },
            child: Text(_tr('Save')),
          ),
        ],
      ),
    );

    if (!mounted || result == null || _saving) return;

    setState(() => _saving = true);

    try {
      await ChatContactStore.updateName(
        memberId: widget.ownerMemberId!,
        phone: contact.id.substring(6),
        name: result,
      );

      if (!mounted) return;

      setState(() => _updatedContactName = result);

      _notify('Contact name updated');
    } catch (_) {
      _notify('Could not update contact name');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _settingsSaving = false;

  Future<bool> _readProfileFlag(String flag) async {
    final memberId = widget.ownerMemberId;
    final groupId = widget.classGroupId;

    if (memberId == null || groupId == null) return false;

    return ChatSettingsStore.getFlag(
      memberId: memberId,
      groupId: groupId,
      contactId: contact.id,
      setting: flag,
    );
  }

  Future<void> _changeProfileFlag(String flag, bool value) async {
    final memberId = widget.ownerMemberId;
    final groupId = widget.classGroupId;

    if (memberId == null || groupId == null || _settingsSaving) {
      return;
    }

    if (flag != 'muted' && flag != 'favorite') return;

    setState(() => _settingsSaving = true);

    try {
      await ChatSettingsStore.setFlag(
        memberId: memberId,
        groupId: groupId,
        contactId: contact.id,
        setting: flag,
        value: value,
      );
    } catch (_) {
      _notify('Could not update chat settings');
    } finally {
      if (mounted) {
        setState(() => _settingsSaving = false);
      }
    }
  }

  Future<void> _changeProfileLock(bool value) async {
    final memberId = widget.ownerMemberId;
    final groupId = widget.classGroupId;

    if (memberId == null || groupId == null || _settingsSaving) {
      return;
    }

    setState(() => _settingsSaving = true);

    try {
      final current = await _readProfileFlag('locked');

      if (!mounted || current == value) return;

      final store = AppLockStore('chat_${memberId}_${groupId}_${contact.id}');

      if (current) {
        final type = await store.loadType();

        if (!mounted) return;

        if (type == LockType.none) {
          _notify('Chat lock configuration unavailable');
          return;
        }

        final authenticated = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (routeContext) => LockUnlockScreen(
              type: type,
              store: store,
              title: 'Confirm chat lock',
              onUnlocked: () => Navigator.pop(routeContext, true),
              onExit: () => Navigator.pop(routeContext, false),
            ),
          ),
        );

        if (!mounted || authenticated != true) return;
      } else {
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => LockSetupScreen(type: LockType.pin, store: store),
          ),
        );

        if (!mounted || saved != true) return;
      }

      await ChatSettingsStore.setFlag(
        memberId: memberId,
        groupId: groupId,
        contactId: contact.id,
        setting: 'locked',
        value: value,
      );

      if (!mounted) return;

      _notify(value ? 'Chat locked' : 'Chat unlocked');
    } catch (_) {
      if (mounted) {
        _notify('Could not update chat lock');
      }
    } finally {
      if (mounted) {
        setState(() => _settingsSaving = false);
      }
    }
  }

  Widget _profileFlagTile(String flag, String label, IconData icon) {
    return FutureBuilder<bool>(
      future: _readProfileFlag(flag),
      builder: (context, snapshot) {
        final ready =
            snapshot.connectionState == ConnectionState.done &&
            snapshot.hasData &&
            !snapshot.hasError;

        return SwitchListTile(
          secondary: Icon(icon),
          title: Text(_tr(label)),
          value: snapshot.data ?? false,
          subtitle: snapshot.hasError
              ? Text(_tr('Could not load settings'))
              : null,
          onChanged: !ready || _settingsSaving
              ? null
              : (value) {
                  if (flag == 'locked') {
                    _changeProfileLock(value);
                  } else {
                    _changeProfileFlag(flag, value);
                  }
                },
        );
      },
    );
  }

  bool get _canLeaveGroup =>
      widget.ownerMemberId != null &&
      widget.classGroupId != null &&
      _group != null &&
      contact.id.startsWith('group:custom:${widget.ownerMemberId}:');

  bool get _canDeleteContact =>
      widget.ownerMemberId != null &&
      widget.classGroupId != null &&
      contact.id.startsWith('saved:');

  Future<void> _removeProfile() async {
    if (_saving || _settingsSaving) return;

    final leaving = _canLeaveGroup;

    if (!leaving && !_canDeleteContact) return;

    final memberId = widget.ownerMemberId!;
    final groupId = widget.classGroupId!;

    setState(() => _saving = true);

    try {
      final locked = await _readProfileFlag('locked');

      if (!mounted) return;

      if (locked) {
        final store = AppLockStore('chat_${memberId}_${groupId}_${contact.id}');

        final type = await store.loadType();

        if (!mounted) return;

        if (type == LockType.none) {
          _notify('Chat lock configuration unavailable');
          return;
        }

        final authenticated = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (ctx) => LockUnlockScreen(
              type: type,
              store: store,
              title: 'Confirm chat lock',
              onUnlocked: () => Navigator.pop(ctx, true),
              onExit: () => Navigator.pop(ctx, false),
            ),
          ),
        );

        if (!mounted || authenticated != true) return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_tr(leaving ? 'Leave group' : 'Delete contact')),
          content: Text(
            leaving
                ? '${_tr('Remove this local group')} - $_profileName?'
                : '${_tr('Delete saved contact')} - $_profileName?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_tr('Cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_tr(leaving ? 'Leave' : 'Delete')),
            ),
          ],
        ),
      );

      if (!mounted || confirmed != true) return;

      if (leaving) {
        await ChatGroupStore.leaveGroup(
          memberId: memberId,
          classGroupId: groupId,
          groupId: contact.id,
        );
      } else {
        await ChatContactStore.deleteContact(
          memberId: memberId,
          phone: contact.id.substring(6),
        );
      }

      if (!mounted) return;

      onAction('profile_removed');
    } catch (_) {
      if (mounted) {
        _notify('Could not remove profile');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  int _profileTab = 0;

  Widget _profileTabs(bool isGroup) {
    final labels = [isGroup ? 'Members' : 'Info', 'Media', 'Settings'];

    return Row(
      children: [
        for (int i = 0; i < labels.length; i++)
          Expanded(
            child: InkWell(
              onTap: () => setState(() => _profileTab = i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 15),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: _profileTab == i
                          ? const Color(0xFF1B9A85)
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
                child: Text(
                  _tr(labels[i]),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _profileTab == i
                        ? const Color(0xFF1B9A85)
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _memberSearch = '';

  Widget _membersPanel() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final group = _group;

    if (group == null) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        ListTile(
          leading: const Icon(
            Icons.person_add_outlined,
            color: Color(0xFF1B9A85),
          ),
          title: Text(_tr('Add members')),
          onTap: _saving ? null : _addMembers,
        ),
        ListTile(title: Text('${group.members.length} ${_tr('members')}')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: TextField(
            onChanged: (value) {
              setState(() => _memberSearch = value);
            },
            decoration: InputDecoration(
              hintText: _tr('Search members'),
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        if (!group.members.any(
          (person) =>
              person.name.toLowerCase().contains(
                _memberSearch.trim().toLowerCase(),
              ) ||
              person.phone.contains(_memberSearch.trim()),
        ))
          ListTile(title: Text(_tr('No members found'))),
        for (final person in group.members.where(
          (person) =>
              person.name.toLowerCase().contains(
                _memberSearch.trim().toLowerCase(),
              ) ||
              person.phone.contains(_memberSearch.trim()),
        ))
          ListTile(
            leading: ChatProfileAvatar(
              name: person.name,
              photoBase64: person.photoBase64,
              radius: 22,
            ),
            title: Text(person.name),
            subtitle: Text(person.phone),
            trailing: IconButton(
              tooltip: _tr('Remove member'),
              icon: const Icon(Icons.person_remove_outlined, color: Colors.red),
              onPressed: _saving ? null : () => _removeMember(person),
            ),
          ),
      ],
    );
  }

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
                photoBase64: _profilePhoto,
                isGroup: isGroup,
                radius: 58,
              ),
            ),
            if (_canEditPhoto)
              Center(
                child: TextButton.icon(
                  onPressed: _saving ? null : _editPhoto,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: Text(
                    _tr(
                      _profilePhoto == null
                          ? 'Add profile photo'
                          : 'Change profile photo',
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            Text(
              _profileName,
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
            if (!isGroup && _canEditContactName)
              Center(
                child: TextButton.icon(
                  onPressed: _saving ? null : _editContactName,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(_tr('Edit contact name')),
                ),
              ),
            _profileTabs(isGroup),
            const SizedBox(height: 12),

            if (_profileTab == 0) ...[
              if (isGroup) ...[
                if (_group != null)
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(_tr('Edit group name')),
                    onTap: _saving ? null : _editGroupName,
                  ),
                _membersPanel(),
                if (!_loading && _group == null)
                  ListTile(title: Text(_tr('Group details unavailable'))),
              ] else
                ListTile(
                  leading: const Icon(Icons.phone_outlined),
                  title: Text(_tr('Phone number')),
                  subtitle: Text(phone ?? _tr('Not available')),
                ),
            ],

            if (_profileTab == 1) ...[
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(_tr('Media, links and docs')),
                subtitle: Text('$mediaCount ${_tr('attachments')}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onAction('media'),
              ),
            ],

            if (_profileTab == 2) ...[
              if (_canLeaveGroup || _canDeleteContact)
                ListTile(
                  leading: Icon(
                    _canLeaveGroup
                        ? Icons.exit_to_app
                        : Icons.person_remove_outlined,
                    color: Colors.red,
                  ),
                  title: Text(
                    _tr(_canLeaveGroup ? 'Leave group' : 'Delete contact'),
                    style: const TextStyle(color: Colors.red),
                  ),
                  onTap: _saving || _settingsSaving ? null : _removeProfile,
                ),
              if (widget.ownerMemberId != null &&
                  widget.classGroupId != null) ...[
                _profileFlagTile(
                  'muted',
                  'Mute notifications',
                  Icons.notifications_off_outlined,
                ),
                _profileFlagTile(
                  'favorite',
                  'Add to favorites',
                  Icons.favorite_border,
                ),

                _profileFlagTile('locked', 'Chat lock', Icons.lock_outline),
                const Divider(),
              ],
              ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: Text(_tr('Chat theme')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onAction('theme'),
              ),
              ListTile(
                leading: const Icon(Icons.star_border),
                title: Text(_tr('Starred messages')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onAction('starred'),
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: Text(_tr('Export chat')),
                onTap: () => onAction('export'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(_tr('Clear chat')),
                onTap: () => onAction('clear'),
              ),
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
          ],
        ),
      ),
    );
  }
}
