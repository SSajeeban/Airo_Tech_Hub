import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/app_providers.dart';

class GroupActionsScreen extends ConsumerWidget {
  const GroupActionsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupExists = ref
        .watch(groupsProvider)
        .any((group) => group.id == groupId);

    if (!groupExists) {
      return Center(
        child: TextButton(
          onPressed: () => context.go('/app/groups'),
          child: const Text('Group not found. Back to groups'),
        ),
      );
    }

    return ColoredBox(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _GroupActionTile(
                    label: 'Upload file',
                    onTap: () => context.push('/app/library'),
                  ),
                  const SizedBox(height: 12),
                  _GroupActionTile(
                    label: 'Add members',
                    onTap: () => context.push('/app/groups/$groupId/manage'),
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

class _GroupActionTile extends StatelessWidget {
  const _GroupActionTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFE7E7E7),
      borderRadius: BorderRadius.circular(22),
      elevation: 2,
      shadowColor: const Color(0x33000000),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              const SizedBox(width: 8),
              Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Color(0xFFD8EAF1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: Color(0xFF148F77),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF1E293B),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}
