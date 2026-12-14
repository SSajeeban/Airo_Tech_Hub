import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';

class GroupActionPanel extends StatefulWidget {
  const GroupActionPanel({
    super.key,
    required this.label,
    required this.icon,
    required this.toggleTooltip,
    required this.child,
  });

  final String label;
  final IconData icon;
  final String toggleTooltip;
  final Widget child;

  @override
  State<GroupActionPanel> createState() => _GroupActionPanelState();
}

class _GroupActionPanelState extends State<GroupActionPanel> {
  bool _isExpanded = true;

  void _toggleDetails() {
    setState(() => _isExpanded = !_isExpanded);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          key: ValueKey('group-action-panel-surface-${widget.label}'),
          color: isDark ? AppColors.surfaceDark : const Color(0xFFF1F5F9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: isDark ? AppColors.lineDark : const Color(0xFFE2E8F0),
            ),
          ),
          elevation: 0,
          child: InkWell(
            onTap: _toggleDetails,
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 50,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  IconButton(
                    key: ValueKey('group-action-panel-toggle-${widget.label}'),
                    tooltip: widget.toggleTooltip,
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: _toggleDetails,
                    icon: Icon(
                      widget.icon,
                      size: 22,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        color: isDark
                            ? AppColors.inkDark
                            : const Color(0xFF1E293B),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
        if (_isExpanded) const SizedBox(height: 12),
        Visibility(
          visible: _isExpanded,
          maintainState: true,
          child: widget.child,
        ),
      ],
    );
  }
}
