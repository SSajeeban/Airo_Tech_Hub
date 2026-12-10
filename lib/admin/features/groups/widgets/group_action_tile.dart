import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';

class GroupActionTile extends StatelessWidget {
  const GroupActionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      key: ValueKey('group-action-tile-$label'),
      color: isDark ? AppColors.surfaceDark : const Color(0xFFF1F5F9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: isDark ? AppColors.lineDark : const Color(0xFFE2E8F0),
        ),
      ),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: 50,
          child: Row(
            children: [
              const SizedBox(width: 14),
              Icon(icon, size: 22, color: AppColors.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: isDark
                        ? AppColors.inkDark
                        : const Color(0xFF1E293B),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: AppColors.accent,
              ),
              const SizedBox(width: 14),
            ],
          ),
        ),
      ),
    );
  }
}
