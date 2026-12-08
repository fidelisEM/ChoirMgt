import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import '../utils/constants.dart';

/// The password rules, each ticked once it is met.
class PasswordChecklist extends StatelessWidget {
  const PasswordChecklist({super.key, required this.checks});

  /// Translation key to whether that rule is met.
  final Map<String, bool> checks;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final check in checks.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Icon(
                    check.value
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    key: ValueKey(check.value),
                    size: 18,
                    color: check.value ? AppColors.success : AppColors.gray400,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context
                        .tr(check.key)
                        .replaceAll('{n}', '${AppConstants.minPasswordLength}'),
                    style: TextStyle(
                      fontSize: 13,
                      color: check.value
                          ? AppColors.gray800
                          : AppColors.gray500,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
