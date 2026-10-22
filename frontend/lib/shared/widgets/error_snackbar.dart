import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Shows [snackBar] and guarantees it disappears after its own duration.
///
/// The framework only schedules a SnackBar's auto-dismiss timer during a
/// build that happens after the entrance animation completes. When
/// animation frames are throttled (embedded previews, background tabs)
/// that build may never run, and the bar stays on screen forever. This
/// wrapper therefore schedules its own backstop close on top of the
/// framework's timer, so a notification can never get stuck.
void showTimedSnackBar(BuildContext context, SnackBar snackBar) {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final controller = messenger.showSnackBar(snackBar);
  var closed = false;
  controller.closed.then((_) => closed = true);
  Timer(snackBar.duration + const Duration(milliseconds: 600), () {
    if (closed) return;
    try {
      controller.close();
    } catch (_) {
      // Debug builds assert that only the *current* bar may close itself;
      // if this one is no longer current, clear whatever is lingering so
      // no notification can stay on screen.
      try {
        messenger.hideCurrentSnackBar();
      } catch (_) {
        // ScaffoldMessenger is gone — nothing left to hide.
      }
    }
  });
}

void showErrorSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  showTimedSnackBar(
    context,
    SnackBar(
      content: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(child: Text(message, style: const TextStyle(color: Colors.white))),
        ],
      ),
      backgroundColor: AppColors.error,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ),
  );
}

void showSuccessSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  showTimedSnackBar(
    context,
    SnackBar(
      content: Row(
        children: [
          const Icon(Icons.check_circle_outline, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(child: Text(message, style: const TextStyle(color: Colors.white))),
        ],
      ),
      backgroundColor: AppColors.success,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ),
  );
}
