import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';

class GroupActionPanel extends StatelessWidget {
  const GroupActionPanel({
    super.key,
    required this.label,
    required this.closeTooltip,
    required this.onClose,
    required this.child,
  });

  final String label;
  final String closeTooltip;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          key: ValueKey('group-action-panel-surface-$label'),
          color: isDark ? AppColors.surfaceDark : const Color(0xFFE7E7E7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(
              color: isDark ? AppColors.lineDark : Colors.transparent,
            ),
          ),
          elevation: isDark ? 0 : 2,
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: 8),
                IconButton(
                  key: ValueKey('group-action-panel-close-$label'),
                  tooltip: closeTooltip,
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onClose,
                  icon: CircleAvatar(
                    radius: 12,
                    backgroundColor: isDark
                        ? AppColors.cardDark
                        : const Color(0xFFD8EAF1),
                    child: Icon(
                      Icons.expand_less_rounded,
                      size: 20,
                      color: AppColors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isDark
                          ? AppColors.inkDark
                          : const Color(0xFF1E293B),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}
