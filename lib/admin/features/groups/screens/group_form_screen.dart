import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/app_models.dart';
import '../../../../services/demo_phone_auth_service.dart';

class GroupFormScreen extends ConsumerStatefulWidget {
  const GroupFormScreen({super.key, this.group});

  final GroupModel? group;

  @override
  ConsumerState<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends ConsumerState<GroupFormScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late List<_CustomFieldControllers> _customFields;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.group?.name ?? '');
    _descriptionController = TextEditingController(
      text: widget.group?.description ?? '',
    );
    _customFields =
        widget.group?.customFields.entries
            .map(
              (entry) =>
                  _CustomFieldControllers(field: entry.key, value: entry.value),
            )
            .toList() ??
        [_CustomFieldControllers()];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    for (final field in _customFields) {
      field.dispose();
    }
    super.dispose();
  }

  void _addField() {
    setState(() => _customFields.add(_CustomFieldControllers()));
  }

  void _removeField(int index) {
    setState(() {
      _customFields.removeAt(index).dispose();
    });
  }

  Future<void> _saveGroup(String language) async {
    final name = _nameController.text.trim();
    if (name.length < 2 || name.length > 120) {
      setState(() {
        _nameError = adminUiText(
          language,
          english: 'Enter a group name between 2 and 120 characters.',
          tamil: 'குழு பெயர் 2 முதல் 120 எழுத்துகளுக்குள் இருக்க வேண்டும்.',
          sinhala: 'අක්ෂර 2ත් 120ත් අතර කණ්ඩායම් නමක් ඇතුළත් කරන්න.',
        );
      });
      return;
    }

    final customFields = <String, String>{};
    for (final field in _customFields) {
      final key = field.fieldController.text.trim();
      final value = field.valueController.text.trim();
      if (key.isNotEmpty) customFields[key] = value;
    }

    final existing = widget.group;
    final generatedCode = name
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
        .toUpperCase();
    final updatedGroup = GroupModel(
      id: existing?.id ?? 'grp_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      code:
          existing?.code ??
          (generatedCode.isEmpty
              ? 'AIR01'
              : generatedCode.substring(0, generatedCode.length.clamp(0, 6))),
      description: _descriptionController.text.trim(),
      memberCount: existing?.memberCount ?? 0,
      schedule: existing?.schedule ?? 'Flexible',
      createdAt: existing?.createdAt ?? DateTime.now(),
      customFields: customFields,
    );

    try {
      if (!DemoPhoneAuthService.enabled) {
        await ref.read(saveGroupProvider)(updatedGroup);
      }
    } catch (e) {
      debugPrint("Save group: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not save the group. Try again.")),
        );
      }
      return;
    }
    if (!mounted) return;
    ref.read(groupsProvider.notifier).update((groups) {
      if (existing == null) return [updatedGroup, ...groups];
      return [
        for (final group in groups)
          if (group.id == existing.id) updatedGroup else group,
      ];
    });
    context.go('/app/groups');
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final colors = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final formWidth = availableWidth.clamp(0.0, 1050.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: SizedBox(
              width: formWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => context.go('/app/groups'),
                        tooltip: adminUiText(
                          language,
                          english: 'Back to groups',
                          tamil: 'குழுக்களுக்குத் திரும்பு',
                          sinhala: 'කණ්ඩායම් වෙත ආපසු',
                        ),
                        icon: const Icon(AppIcons.back),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        adminUiText(
                          language,
                          english: widget.group == null
                              ? 'Groups / Create'
                              : 'Groups / Edit',
                          tamil: widget.group == null
                              ? 'குழுக்கள் / உருவாக்கு'
                              : 'குழுக்கள் / திருத்து',
                          sinhala: widget.group == null
                              ? 'කණ්ඩායම් / සාදන්න'
                              : 'කණ්ඩායම් / සංස්කරණය',
                        ),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_nameError != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.dangerBg,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        _nameError!,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final nameField = _textField(
                                label: adminUiText(
                                  language,
                                  english: 'Name',
                                  tamil: 'பெயர்',
                                  sinhala: 'නම',
                                ),
                                controller: _nameController,
                                errorText: _nameError,
                                onChanged: (_) {
                                  if (_nameError != null) {
                                    setState(() => _nameError = null);
                                  }
                                },
                              );
                              final descriptionField = _textField(
                                label: adminUiText(
                                  language,
                                  english: 'Description',
                                  tamil: 'விளக்கம்',
                                  sinhala: 'විස්තරය',
                                ),
                                controller: _descriptionController,
                              );
                              if (!constraints.maxWidth.isFinite ||
                                  constraints.maxWidth < 620) {
                                return Column(
                                  children: [
                                    nameField,
                                    const SizedBox(height: 12),
                                    descriptionField,
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: nameField),
                                  const SizedBox(width: 12),
                                  Expanded(child: descriptionField),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  adminUiText(
                                    language,
                                    english: 'Custom fields',
                                    tamil: 'தனிப்பயன் புலங்கள்',
                                    sinhala: 'අභිරුචි ක්ෂේත්‍ර',
                                  ),
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: colors.onSurface,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ),
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: _addField,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: colors.outlineVariant,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.add_rounded, size: 18),
                                        const SizedBox(width: 6),
                                        Text(
                                          adminUiText(
                                            language,
                                            english: 'Add field',
                                            tamil: 'புலம் சேர்க்க',
                                            sinhala: 'ක්ෂේත්‍රය එක් කරන්න',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ...List.generate(_customFields.length, (index) {
                            final field = _customFields[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final keyField = _textField(
                                    label: adminUiText(
                                      language,
                                      english: 'Field',
                                      tamil: 'புலம்',
                                      sinhala: 'ක්ෂේත්‍රය',
                                    ),
                                    controller: field.fieldController,
                                  );
                                  final valueField = _textField(
                                    label: adminUiText(
                                      language,
                                      english: 'Value',
                                      tamil: 'மதிப்பு',
                                      sinhala: 'අගය',
                                    ),
                                    controller: field.valueController,
                                  );
                                  final removeButton = IconButton(
                                    tooltip: adminUiText(
                                      language,
                                      english: 'Remove',
                                      tamil: 'நீக்கு',
                                      sinhala: 'ඉවත් කරන්න',
                                    ),
                                    color: AppColors.danger,
                                    onPressed: () => _removeField(index),
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                  );
                                  if (!constraints.maxWidth.isFinite ||
                                      constraints.maxWidth < 520) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        keyField,
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Expanded(child: valueField),
                                            removeButton,
                                          ],
                                        ),
                                      ],
                                    );
                                  }
                                  return Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Expanded(child: keyField),
                                      const SizedBox(width: 8),
                                      Expanded(child: valueField),
                                      removeButton,
                                    ],
                                  );
                                },
                              ),
                            );
                          }),
                          const SizedBox(height: 4),
                          FilledButton(
                            onPressed: () => _saveGroup(language),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.accent,
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(
                              widget.group == null
                                  ? adminUiText(
                                      language,
                                      english: 'Create',
                                      tamil: 'உருவாக்கு',
                                      sinhala: 'සාදන්න',
                                    )
                                  : adminUiText(
                                      language,
                                      english: 'Save',
                                      tamil: 'சேமி',
                                      sinhala: 'සුරකින්න',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _textField({
    required String label,
    required TextEditingController controller,
    String? errorText,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          onChanged: onChanged,
          maxLines:
              label == 'Description' ||
                  label == 'விளக்கம்' ||
                  label == 'විස්තරය'
              ? 2
              : 1,
          decoration: InputDecoration(
            isDense: true,
            errorText: errorText,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(7)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 10,
            ),
          ),
        ),
      ],
    );
  }
}

class _CustomFieldControllers {
  _CustomFieldControllers({String field = '', String value = ''})
    : fieldController = TextEditingController(text: field),
      valueController = TextEditingController(text: value);

  final TextEditingController fieldController;
  final TextEditingController valueController;

  void dispose() {
    fieldController.dispose();
    valueController.dispose();
  }
}
