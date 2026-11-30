import 'package:flutter/material.dart';

import '../../models/user_profile.dart';
import '../../theme/app_theme.dart';

/// Circle with the user's initial; opens the account sheet.
class AccountAvatar extends StatelessWidget {
  final UserProfile profile;
  final VoidCallback onTap;
  const AccountAvatar({super.key, required this.profile, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final initial = profile.firstName.isNotEmpty ? profile.firstName[0].toUpperCase() : '?';
    return Tooltip(
      message: 'Account',
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.primary,
          child: Text(initial,
              style: const TextStyle(color: AppColors.onPrimary, fontWeight: FontWeight.w600, fontSize: 15)),
        ),
      ),
    );
  }
}

/// Profile details, the AI connection test, and Log out.
Future<void> showAccountSheet(
  BuildContext context, {
  required UserProfile profile,
  required String location,
  required VoidCallback onOpenAiTest,
  required VoidCallback onLogout,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${profile.firstName} ${profile.lastName}', style: theme.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(profile.email, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 2),
              Text(location, style: theme.textTheme.bodySmall),
              const SizedBox(height: 12),
              const Divider(color: AppColors.border),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.smart_toy_outlined, color: AppColors.textSecondary),
                title: const Text('AI connection test'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  onOpenAiTest();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.logout, color: AppColors.textSecondary),
                title: const Text('Log out'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  onLogout();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
