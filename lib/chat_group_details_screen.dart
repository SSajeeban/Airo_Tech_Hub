import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'app_settings.dart';
import 'chat_contact_store.dart';
import 'chat_group_store.dart';

class ChatGroupDetailsScreen extends StatefulWidget {
  final int memberId;
  final int classGroupId;
  final List<SavedChatContact> members;

  const ChatGroupDetailsScreen({
    super.key,
    required this.memberId,
    required this.classGroupId,
    required this.members,
  });

  @override
  State<ChatGroupDetailsScreen> createState() => _ChatGroupDetailsScreenState();
}

class _ChatGroupDetailsScreenState extends State<ChatGroupDetailsScreen> {
  static const teal = Color(0xFF1B9A85);

  final _nameController = TextEditingController();

  Uint8List? _photo;
  bool _saving = false;
  bool _pickingPhoto = false;

  String _tr(String value) => AppSettings.instance.tr(value);

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr(message))));
  }

  Future<void> _pickPhoto() async {
    if (_pickingPhoto || _saving) return;

    setState(() => _pickingPhoto = true);

    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );

      if (!mounted || image == null) return;

      final length = await image.length();

      if (!mounted) return;

      if (length > 1024 * 1024) {
        _showError('Group photo must be under 1 MB');
        return;
      }

      final bytes = await image.readAsBytes();

      if (!mounted) return;

      setState(() => _photo = bytes);
    } catch (_) {
      if (mounted) {
        _showError('Could not select photo');
      }
    } finally {
      if (mounted) {
        setState(() => _pickingPhoto = false);
      }
    }
  }

  Future<void> _createGroup() async {
    if (_saving || _pickingPhoto) return;

    final name = _nameController.text.trim();

    if (name.isEmpty || name.length > 100) {
      _showError('Enter a valid group name');
      return;
    }

    setState(() => _saving = true);

    try {
      final group = await ChatGroupStore.create(
        memberId: widget.memberId,
        classGroupId: widget.classGroupId,
        name: name,
        members: widget.members,
        photoBase64: _photo == null ? null : base64Encode(_photo!),
      );

      if (!mounted) return;

      Navigator.pop(context, group);
    } catch (_) {
      if (mounted) {
        _showError('Could not create group');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_tr('New group'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: _pickPhoto,
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 52,
                            backgroundColor: teal.withValues(alpha: 0.15),
                            foregroundImage: _photo == null
                                ? null
                                : MemoryImage(_photo!),
                            onForegroundImageError: _photo == null
                                ? null
                                : (_, _) {},
                            child: _pickingPhoto
                                ? const CircularProgressIndicator()
                                : const Icon(
                                    Icons.groups,
                                    size: 48,
                                    color: teal,
                                  ),
                          ),
                          const Positioned(
                            right: 0,
                            bottom: 0,
                            child: CircleAvatar(
                              radius: 18,
                              backgroundColor: teal,
                              child: Icon(
                                Icons.camera_alt,
                                color: Colors.white,
                                size: 19,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(child: Text(_tr('Add group photo'))),
                  if (_photo != null)
                    TextButton(
                      onPressed: _saving || _pickingPhoto
                          ? null
                          : () {
                              setState(() => _photo = null);
                            },
                      child: Text(_tr('Remove photo')),
                    ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _nameController,
                    enabled: !_saving,
                    maxLength: 100,
                    decoration: InputDecoration(
                      labelText: _tr('Group name'),
                      hintText: _tr('Enter group name'),
                      prefixIcon: const Icon(Icons.edit),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    '${_tr('Members')}: ${widget.members.length}',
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
                      return SizedBox(
                        width: 75,
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 25,
                              backgroundColor: teal.withValues(alpha: 0.15),
                              child: Text(
                                member.name.isEmpty
                                    ? '?'
                                    : member.name.characters.first
                                          .toUpperCase(),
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
                    onPressed: _saving || _pickingPhoto ? null : _createGroup,
                    style: FilledButton.styleFrom(
                      backgroundColor: teal,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 50),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check),
                    label: Text(
                      _tr(_saving ? 'Creating group...' : 'Create group'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
