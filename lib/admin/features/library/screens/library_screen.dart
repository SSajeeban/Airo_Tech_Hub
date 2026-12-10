import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/app_models.dart';
import '../../groups/widgets/group_activity_navigation.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({
    super.key,
    this.returnToGroupActionsOnClose = false,
    this.groupId,
    this.embedded = false,
  });

  static const groupActionsSource = groupActivityLibrarySource;

  final bool returnToGroupActionsOnClose;
  final String? groupId;
  final bool embedded;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _text(String english, String tamil, String sinhala) {
    return adminUiText(
      ref.read(languageProvider),
      english: english,
      tamil: tamil,
      sinhala: sinhala,
    );
  }

  final _dateFormat = DateFormat('MMM d, yyyy, h:mm a');
  final _folders = <String>[
    'Combined Mathematics',
    'Python & AI',
    'Assignments',
  ];
  DateTime? _fromDate;
  DateTime? _toDate;
  String _uploadFolder = 'Combined Mathematics';
  String? _selectedItemId;
  String? _allocatingItemId;
  String _allocationType = 'Group';
  String? _selectedGroup;
  String? _selectedMember;
  String _permission = 'View only';
  bool _isGridView = false;
  bool _isUploadPanelExpanded = true;
  final Set<String> _allocatedItems = {};
  final _descriptionController = TextEditingController();
  final _uploadNameController = TextEditingController();

  @override
  void dispose() {
    _descriptionController.dispose();
    _uploadNameController.dispose();
    super.dispose();
  }

  void _onUploadPanelPressed() {
    setState(() => _isUploadPanelExpanded = !_isUploadPanelExpanded);
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(libraryItemsProvider);
    final groups = ref.watch(groupsProvider);
    final members = ref.watch(membersProvider);
    final isTamil = ref.watch(languageProvider) == 'ta';
    final colors = Theme.of(context).colorScheme;
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final filteredItems = items.where((item) {
      final date = item.uploadedAt;
      final afterStart =
          _fromDate == null || !date.isBefore(_startOfDay(_fromDate!));
      final beforeEnd = _toDate == null || !date.isAfter(_endOfDay(_toDate!));
      return afterStart && beforeEnd;
    }).toList();
    final selectedItem = items
        .where((item) => item.id == _selectedItemId)
        .firstOrNull;
    final allocatingItem = items
        .where((item) => item.id == _allocatingItemId)
        .firstOrNull;

    final content = ListView(
      padding: EdgeInsets.all(widget.embedded ? 0 : 16),
      shrinkWrap: widget.embedded,
      physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
      children: [
        if (isMobile)
          _buildMobileUploadPanel(context, isTamil)
        else
          _buildToolbar(context, isTamil),
        if (!isMobile || _isUploadPanelExpanded) ...[
          const SizedBox(height: 16),
          if (_isGridView)
            _buildGrid(filteredItems, isTamil, colors)
          else if (isMobile)
            _buildMobileFileList(filteredItems, colors)
          else
            _buildList(filteredItems, isTamil, colors),
          if (allocatingItem != null) ...[
            const SizedBox(height: 16),
            _buildAllocationPanel(
              context,
              allocatingItem,
              groups,
              members,
              isTamil,
            ),
          ],
          if (selectedItem != null) ...[
            const SizedBox(height: 16),
            _buildDetailsCard(selectedItem, isTamil),
          ],
          if (filteredItems.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  _text(
                    'No files found for this date range.',
                    'இந்தக் காலப்பகுதியில் கோப்புகள் இல்லை.',
                    'මෙම දින පරාසය සඳහා ගොනු හමු නොවීය.',
                  ),
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ),
            ),
        ],
        if (widget.returnToGroupActionsOnClose && widget.groupId != null) ...[
          const SizedBox(height: 20),
          GroupActivityNavigation(
            groupId: widget.groupId!,
            currentAction: GroupActivityAction.uploadFile,
          ),
        ],
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(body: content);
  }

  Widget _buildMobileUploadPanel(BuildContext context, bool isTamil) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          key: const ValueKey('library-upload-toolbar'),
          color: isDark ? AppColors.surfaceDark : const Color(0xFFF1F5F9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: isDark ? AppColors.lineDark : const Color(0xFFE2E8F0),
            ),
          ),
          elevation: 0,
          child: InkWell(
            onTap: _onUploadPanelPressed,
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 50,
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  IconButton(
                    key: const ValueKey('library-upload-panel-toggle'),
                    tooltip: _text(
                      _isUploadPanelExpanded
                          ? 'Hide upload details'
                          : 'Show upload details',
                      _isUploadPanelExpanded
                          ? 'பதிவேற்ற விவரங்களை மறை'
                          : 'பதிவேற்ற விவரங்களைக் காட்டு',
                      _isUploadPanelExpanded
                          ? 'උඩුගත විස්තර සඟවන්න'
                          : 'උඩුගත විස්තර පෙන්වන්න',
                    ),
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: _onUploadPanelPressed,
                    icon: const Icon(
                      Icons.folder_outlined,
                      size: 22,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _text(
                        'Upload file',
                        'கோப்பைப் பதிவேற்று',
                        'ගොනුව උඩුගත කරන්න',
                      ),
                      style: TextStyle(
                        color: isDark
                            ? AppColors.inkDark
                            : const Color(0xFF1E293B),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _text(
                      'New folder',
                      'புதிய கோப்புறை',
                      'නව ෆෝල්ඩරය',
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showNewFolderDialog(isTamil),
                    icon: Icon(
                      AppIcons.folderAdd,
                      size: 18,
                      color: colors.onSurface,
                    ),
                  ),
                  ToggleButtons(
                    isSelected: [_isGridView, !_isGridView],
                    onPressed: (index) =>
                        setState(() => _isGridView = index == 0),
                    borderRadius: BorderRadius.circular(16),
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    color: colors.onSurfaceVariant,
                    selectedColor: AppColors.accent,
                    fillColor: isDark ? AppColors.cardDark : null,
                    borderColor: isDark ? AppColors.lineDark : null,
                    selectedBorderColor: isDark ? AppColors.lineDark : null,
                    children: [
                      Icon(
                        AppIcons.grid,
                        size: 16,
                        color: _isGridView
                            ? AppColors.accent
                            : colors.onSurfaceVariant,
                      ),
                      Icon(
                        AppIcons.list,
                        size: 16,
                        color: !_isGridView
                            ? AppColors.accent
                            : colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
        if (_isUploadPanelExpanded) ...[
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('library-description'),
            controller: _descriptionController,
            minLines: 1,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: _text('Description', 'விளக்கம்', 'විස්තරය'),
              filled: true,
              fillColor: colors.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colors.primary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _dateButton(
                  context,
                  label: _text('From', 'இருந்து', 'සිට'),
                  date: _fromDate,
                  onSelected: (date) => setState(() => _fromDate = date),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dateButton(
                  context,
                  label: _text('To', 'வரை', 'දක්වා'),
                  date: _toDate,
                  onSelected: (date) => setState(() => _toDate = date),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('library-upload-file'),
            onPressed: _showUploadDialog,
            icon: const Icon(AppIcons.upload),
            label: Text(
              _text('Upload file', 'கோப்பைப் பதிவேற்று', 'ගොනුව උඩුගත කරන්න'),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: isDark ? Colors.white : const Color(0xFF1E293B),
              minimumSize: const Size.fromHeight(42),
              side: BorderSide(color: colors.outlineVariant),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMobileFileList(List<LibraryItem> items, ColorScheme colors) {
    if (items.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        for (final item in items)
          Card(
            key: ValueKey('library-item-${item.id}'),
            margin: const EdgeInsets.only(bottom: 10),
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: _selectedItemId == item.id
                    ? AppColors.accent
                    : colors.outlineVariant,
              ),
            ),
            child: InkWell(
              onTap: () => _setSelectedLibraryItem(item, true),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      _fileIcon(item.fileType),
                      color: AppColors.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.folder} · ${item.size}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: _text('Allocate', 'ஒதுக்கு', 'පවරන්න'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        _selectedItemId = item.id;
                        _allocatingItemId = item.id;
                        _selectedGroup = null;
                        _selectedMember = null;
                      }),
                      icon: Icon(
                        Icons.person_add_alt_1_outlined,
                        size: 19,
                        color: isDark ? Colors.white : colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  DateTime _startOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  DateTime _endOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day, 23, 59, 59, 999);

  Widget _buildToolbar(BuildContext context, bool isTamil) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 184,
              child: _dateButton(
                context,
                label: _text('From', 'இருந்து', 'සිට'),
                date: _fromDate,
                onSelected: (date) => setState(() => _fromDate = date),
              ),
            ),
            SizedBox(
              width: 184,
              child: _dateButton(
                context,
                label: _text('To', 'வரை', 'දක්වා'),
                date: _toDate,
                onSelected: (date) => setState(() => _toDate = date),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _showNewFolderDialog(isTamil),
              icon: const Icon(AppIcons.folderAdd),
              label: Text(_text('New folder', 'புதிய கோப்புறை', 'නව ෆෝල්ඩරය')),
            ),
            OutlinedButton.icon(
              onPressed: _showUploadDialog,
              icon: const Icon(AppIcons.upload),
              label: Text(
                _text('Upload file', 'கோப்பைப் பதிவேற்று', 'ගොනුව උඩුගත කරන්න'),
              ),
            ),
            ToggleButtons(
              isSelected: [_isGridView, !_isGridView],
              onPressed: (index) => setState(() => _isGridView = index == 0),
              borderRadius: BorderRadius.circular(8),
              selectedColor: AppColors.accent,
              children: const [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(AppIcons.grid),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(AppIcons.list),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateButton(
    BuildContext context, {
    required String label,
    required DateTime? date,
    required ValueChanged<DateTime?> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        OutlinedButton(
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) onSelected(picked);
          },
          style: OutlinedButton.styleFrom(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(0, 40),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  date == null
                      ? 'mm/dd/yyyy'
                      : DateFormat('MM/dd/yyyy').format(date),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(AppIcons.calendar, size: 16),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildList(List<LibraryItem> items, bool isTamil, ColorScheme colors) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return _buildCompactList(items, colors);
    }

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 920),
          child: DataTable(
            headingRowColor: WidgetStatePropertyAll(
              colors.surfaceContainerHighest,
            ),
            columns: [
              DataColumn(label: Text(_text('Name', 'பெயர்', 'නම'))),
              DataColumn(label: Text(_text('Owner', 'உரிமையாளர்', 'හිමිකරු'))),
              DataColumn(
                label: Text(
                  _text('Modified', 'மாற்றப்பட்டது', 'වෙනස් කළ දිනය'),
                ),
              ),
              DataColumn(label: Text(_text('Size', 'அளவு', 'ප්‍රමාණය'))),
              DataColumn(
                label: Text(_text('Allocated', 'ஒதுக்கப்பட்டது', 'පවරා ඇත')),
              ),
              const DataColumn(label: SizedBox.shrink()),
            ],
            rows: items.map((item) {
              final selected = _selectedItemId == item.id;
              return DataRow(
                selected: selected,
                onSelectChanged: (_) => setState(() {
                  _selectedItemId = selected ? null : item.id;
                  _allocatingItemId = null;
                }),
                cells: [
                  DataCell(
                    SizedBox(
                      width: 300,
                      child: Row(
                        children: [
                          Icon(
                            _fileIcon(item.fileType),
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const DataCell(Text('R M Safran')),
                  DataCell(Text(_dateFormat.format(item.uploadedAt))),
                  DataCell(Text(item.size)),
                  DataCell(
                    Text(
                      _allocatedItems.contains(item.id)
                          ? _text('Allocated', 'ஒதுக்கப்பட்டது', 'පවරා ඇත')
                          : _text(
                              'Not allocated',
                              'ஒதுக்கப்படவில்லை',
                              'පවරා නැත',
                            ),
                    ),
                  ),
                  DataCell(
                    TextButton(
                      onPressed: () => setState(() {
                        _selectedItemId = item.id;
                        _allocatingItemId = item.id;
                        _selectedGroup = null;
                        _selectedMember = null;
                      }),
                      child: Text(_text('Allocate', 'ஒதுக்கு', 'පවරන්න')),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactList(List<LibraryItem> items, ColorScheme colors) {
    final selectedColor = colors.surfaceContainerHighest;
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            color: selectedColor,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _text('Name', 'பெயர்', 'නම'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          for (final item in items)
            Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: _selectedItemId == item.id
                    ? selectedColor
                    : Colors.transparent,
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: _selectedItemId == item.id,
                    onChanged: (selected) =>
                        _setSelectedLibraryItem(item, selected == true),
                    visualDensity: VisualDensity.compact,
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => _setSelectedLibraryItem(item, true),
                      child: Row(
                        children: [
                          Icon(
                            _fileIcon(item.fileType),
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: colors.onSurface),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _setSelectedLibraryItem(LibraryItem item, bool selected) {
    setState(() {
      _selectedItemId = selected ? item.id : null;
      _allocatingItemId = null;
    });
  }

  Widget _buildGrid(List<LibraryItem> items, bool isTamil, ColorScheme colors) {
    if (items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth > 1000
            ? 3
            : constraints.maxWidth > 620
            ? 2
            : 1;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 2.8,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return Card(
              elevation: 0,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() {
                  _selectedItemId = item.id;
                  _allocatingItemId = null;
                }),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(
                        _fileIcon(item.fileType),
                        color: AppColors.accent,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${item.folder} • ${item.size}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: _text('Allocate', 'ஒதுக்கு', 'පවරන්න'),
                        onPressed: () => setState(() {
                          _selectedItemId = item.id;
                          _allocatingItemId = item.id;
                        }),
                        icon: Icon(
                          Icons.person_add_alt_1_outlined,
                          color: isDark
                              ? Colors.white
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAllocationPanel(
    BuildContext context,
    LibraryItem item,
    List<GroupModel> groups,
    List<MemberModel> members,
    bool isTamil,
  ) {
    final colors = Theme.of(context).colorScheme;
    final selectedGroup = groups
        .where((group) => group.name == _selectedGroup)
        .firstOrNull;
    final availableMembers = _selectedGroup == null
        ? members
        : members
              .where(
                (member) =>
                    (selectedGroup != null &&
                        (member.groupIds.contains(selectedGroup.id) ||
                            member.groupId == selectedGroup.id)) ||
                    member.groupName == _selectedGroup,
              )
              .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _text('Allocate file', 'கோப்பை ஒதுக்கு', 'ගොනුව පවරන්න'),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _allocatingItemId = null),
                  child: Text(_text('Close', 'மூடு', 'වසන්න')),
                ),
              ],
            ),
            Text(
              '${item.title}. ${_text('A shared file stays hidden as a folder. A shared folder is what the member can open.', 'பகிரப்பட்ட கோப்பு கோப்புறையாக மறைக்கப்படும். பகிரப்பட்ட கோப்புறையை உறுப்பினர் திறக்கலாம்.', 'බෙදාගත් ගොනුවක් ෆෝල්ඩරයක් ලෙස සඟවා පවතී. සාමාජිකයාට විවෘත කළ හැක්කේ බෙදාගත් ෆෝල්ඩරයකි.')}',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(_text('Group', 'குழு', 'කණ්ඩායම')),
                  selected: _allocationType == 'Group',
                  onSelected: (_) => setState(() {
                    _allocationType = 'Group';
                    _selectedMember = null;
                  }),
                ),
                ChoiceChip(
                  label: Text(_text('Individual', 'தனிநபர்', 'තනි පුද්ගල')),
                  selected: _allocationType == 'Individual',
                  onSelected: (_) => setState(() {
                    _allocationType = 'Individual';
                    _selectedGroup = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final target = _allocationType == 'Group'
                    ? (groups.isEmpty
                          ? null
                          : (groups.any((group) => group.name == _selectedGroup)
                                ? _selectedGroup
                                : null))
                    : (availableMembers.isEmpty
                          ? null
                          : (availableMembers.any(
                                  (member) => member.name == _selectedMember,
                                )
                                ? _selectedMember
                                : null));
                final targetOptions = _allocationType == 'Group'
                    ? groups.map((group) => group.name).toList()
                    : availableMembers.map((member) => member.name).toList();
                final targetDropdown = DropdownButtonFormField<String>(
                  initialValue: target,
                  isExpanded: true,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  hint: Text(
                    _allocationType == 'Group'
                        ? _text(
                            'Select group',
                            'குழுவைத் தேர்ந்தெடுக்கவும்',
                            'කණ්ඩායම තෝරන්න',
                          )
                        : _text(
                            'Select individual',
                            'உறுப்பினரைத் தேர்ந்தெடுக்கவும்',
                            'තනි පුද්ගලයෙකු තෝරන්න',
                          ),
                  ),
                  items: targetOptions
                      .map(
                        (option) => DropdownMenuItem(
                          value: option,
                          child: Text(option, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() {
                    if (_allocationType == 'Group') {
                      _selectedGroup = value;
                    } else {
                      _selectedMember = value;
                    }
                  }),
                );
                final permissionDropdown = DropdownButtonFormField<String>(
                  initialValue: _permission,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'View only',
                      child: Text(
                        _text('View only', 'பார்க்க மட்டும்', 'බැලීම පමණි'),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'Can download',
                      child: Text(
                        _text('Can download', 'பதிவிறக்கலாம்', 'බාගත කළ හැක'),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _permission = value);
                    }
                  },
                );
                final allocateButton = FilledButton(
                  onPressed: target == null
                      ? null
                      : () {
                          setState(() {
                            _allocatedItems.add(item.id);
                            _allocatingItemId = null;
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _text(
                                  'File allocated to $target ($_permission).',
                                  'கோப்பு $target-க்கு ஒதுக்கப்பட்டது.',
                                  'ගොනුව $target වෙත පවරන ලදී.',
                                ),
                              ),
                            ),
                          );
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                  ),
                  child: Text(_text('Allocate', 'ஒதுக்கு', 'පවරන්න')),
                );
                if (constraints.maxWidth < 620) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      targetDropdown,
                      const SizedBox(height: 8),
                      permissionDropdown,
                      const SizedBox(height: 8),
                      allocateButton,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 5, child: targetDropdown),
                    const SizedBox(width: 8),
                    Expanded(flex: 2, child: permissionDropdown),
                    const SizedBox(width: 8),
                    allocateButton,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsCard(LibraryItem item, bool isTamil) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                _roundAction(
                  icon: AppIcons.download,
                  tooltip: _text('Download', 'பதிவிறக்கு', 'බාගන්න'),
                  onPressed: () => _showMessage(
                    _text(
                      'File download is not connected yet.',
                      'கோப்பு பதிவிறக்கம் இன்னும் இணைக்கப்படவில்லை.',
                      'ගොනු බාගැනීම තවම සම්බන්ධ කර නැත.',
                    ),
                  ),
                ),
                _roundAction(
                  icon: AppIcons.copy,
                  tooltip: _text(
                    'Copy link',
                    'இணைப்பை நகலெடு',
                    'සබැඳිය පිටපත් කරන්න',
                  ),
                  onPressed: () => _showMessage(
                    _text(
                      'File link copied.',
                      'கோப்பு இணைப்பு நகலெடுக்கப்பட்டது.',
                      'ගොනු සබැඳිය පිටපත් කරන ලදී.',
                    ),
                  ),
                ),
                _roundAction(
                  icon: AppIcons.view,
                  tooltip: _text('Preview', 'முன்னோட்டம்', 'පෙරදසුන'),
                  onPressed: () => _showMessage(
                    _text(
                      'File preview is not available for this item.',
                      'இந்த உருப்படிக்கான முன்னோட்டம் கிடைக்கவில்லை.',
                      'මෙම අයිතමය සඳහා පෙරදසුනක් නොමැත.',
                    ),
                  ),
                ),
                _roundAction(
                  icon: AppIcons.delete,
                  tooltip: _text('Delete', 'நீக்கு', 'මකන්න'),
                  color: AppColors.warning,
                  onPressed: () => _confirmDelete(item, isTamil),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${item.fileType} · ${item.size} · ${_dateFormat.format(item.uploadedAt)}',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            if (item.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(item.description),
            ],
          ],
        ),
      ),
    );
  }

  Widget _roundAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color color = AppColors.mutedLight,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, color: isDark ? Colors.white : color),
      style: IconButton.styleFrom(
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        shape: const CircleBorder(),
      ),
    );
  }

  IconData _fileIcon(String fileType) {
    switch (fileType.toLowerCase()) {
      case 'pdf':
        return Icons.picture_as_pdf_outlined;
      case 'xlsx':
      case 'xls':
      case 'csv':
        return Icons.table_chart_outlined;
      case 'mp4':
      case 'mov':
        return Icons.video_file_outlined;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }

  Future<void> _showNewFolderDialog(bool isTamil) async {
    final controller = TextEditingController();
    final folderName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_text('New folder', 'புதிய கோப்புறை', 'නව ෆෝල්ඩරය')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: _text('Folder name', 'கோப்புறை பெயர்', 'ෆෝල්ඩරයේ නම'),
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_text('Cancel', 'ரத்து', 'අවලංගු කරන්න')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(_text('Create', 'உருவாக்கு', 'සාදන්න')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (folderName == null || folderName.isEmpty || !mounted) return;
    if (_folders.contains(folderName)) {
      _showMessage(
        _text(
          'That folder already exists.',
          'இந்தக் கோப்புறை ஏற்கனவே உள்ளது.',
          'එම ෆෝල්ඩරය දැනටමත් පවතී.',
        ),
      );
      return;
    }
    setState(() => _folders.add(folderName));
    _showMessage(
      _text(
        'Folder created.',
        'கோப்புறை உருவாக்கப்பட்டது.',
        'ෆෝල්ඩරය සාදන ලදී.',
      ),
    );
  }

  Future<void> _showUploadDialog() async {
    final PlatformFile? selectedFile;
    try {
      selectedFile = await FilePicker.pickFile(
        dialogTitle: _text(
          'Select a file to upload',
          'பதிவேற்ற கோப்பைத் தேர்ந்தெடுக்கவும்',
          'උඩුගත කිරීමට ගොනුවක් තෝරන්න',
        ),
        type: FileType.any,
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        _text(
          'Could not open the file picker: $error',
          'கோப்பு தேர்வியைத் திறக்க முடியவில்லை: $error',
          'ගොනු තේරීම විවෘත කළ නොහැක: $error',
        ),
      );
      return;
    }
    if (selectedFile == null || !mounted) return;
    _uploadNameController.text = selectedFile.name;

    final filename = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _text('Upload file', 'கோப்பைப் பதிவேற்று', 'ගොනුව උඩුගත කරන්න'),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('library-upload-filename'),
                controller: _uploadNameController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: _text('File name', 'கோப்பு பெயர்', 'ගොනුවේ නම'),
                  hintText: 'Study notes.pdf',
                ),
                onSubmitted: (value) =>
                    Navigator.pop(dialogContext, value.trim()),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _folders.contains(_uploadFolder)
                    ? _uploadFolder
                    : _folders.first,
                decoration: InputDecoration(
                  labelText: _text('Folder', 'கோப்புறை', 'ෆෝල්ඩරය'),
                  border: const OutlineInputBorder(),
                ),
                items: _folders
                    .map(
                      (folder) => DropdownMenuItem(
                        value: folder,
                        child: Text(folder, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (folder) {
                  if (folder != null) {
                    setState(() => _uploadFolder = folder);
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_text('Cancel', 'ரத்து', 'අවලංගු කරන්න')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _uploadNameController.text.trim()),
            child: Text(_text('Add', 'சேர்', 'එක් කරන්න')),
          ),
        ],
      ),
    );
    if (filename == null || filename.isEmpty || !mounted) return;

    final size = await selectedFile.length();
    if (!mounted) return;
    final extension = filename.contains('.')
        ? filename.split('.').last.toUpperCase()
        : 'FILE';
    final newItem = LibraryItem(
      id: 'lib_${DateTime.now().microsecondsSinceEpoch}',
      title: filename,
      folder: _uploadFolder,
      fileType: extension,
      size: _formatFileSize(size),
      uploadedAt: DateTime.now(),
      url: selectedFile.path,
      description: _descriptionController.text.trim(),
    );
    ref
        .read(libraryItemsProvider.notifier)
        .update((items) => [newItem, ...items]);
    setState(() {
      _selectedItemId = newItem.id;
      _allocatingItemId = null;
      _fromDate = null;
      _toDate = null;
    });
    _showMessage(
      _text(
        'Added to the library list. File storage upload is not connected yet.',
        'கோப்பு நூலகப் பட்டியலில் சேர்க்கப்பட்டது. கோப்பு சேமிப்பகப் பதிவேற்றம் இன்னும் இணைக்கப்படவில்லை.',
        'පුස්තකාල ලැයිස්තුවට එක් කරන ලදී. ගොනු ගබඩා උඩුගත කිරීම තවම සම්බන්ධ කර නැත.',
      ),
    );
  }

  String _formatFileSize(int? size) {
    if (size == null) return '—';
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    if (size < 1024 * 1024 * 1024) {
      return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Future<void> _confirmDelete(LibraryItem item, bool isTamil) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _text('Delete file?', 'கோப்பை நீக்கவா?', 'ගොනුව මකා දමන්නද?'),
        ),
        content: Text(item.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_text('Cancel', 'ரத்து', 'අවලංගු කරන්න')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_text('Delete', 'நீக்கு', 'මකන්න')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    ref
        .read(libraryItemsProvider.notifier)
        .update(
          (items) => items.where((existing) => existing.id != item.id).toList(),
        );
    setState(() {
      _selectedItemId = null;
      _allocatingItemId = null;
      _allocatedItems.remove(item.id);
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
