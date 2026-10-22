import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/notifications_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () => ref.read(notificationsProvider.notifier).markAllRead(),
            child: const Text('Mark all read', style: TextStyle(color: AppColors.primary)),
          ),
        ],
      ),
      body: state.when(
        data: (notifs) {
          if (notifs.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none, size: 80, color: AppColors.textSecondary),
                  SizedBox(height: 16),
                  Text('No notifications', style: TextStyle(color: AppColors.textSecondary)),
                ],
              ),
            );
          }
          return ListView.builder(
            itemCount: notifs.length,
            itemBuilder: (context, index) {
              final notif = notifs[index];
              return Dismissible(
                key: Key(notif.id),
                onDismissed: (_) => ref.read(notificationsProvider.notifier).delete(notif.id),
                background: Container(color: Colors.red),
                child: ListTile(
                  tileColor: notif.isRead ? Colors.transparent : AppColors.primary.withOpacity(0.1),
                  leading: Icon(
                    notif.type == 'group_invited' ? Icons.group_add : Icons.info,
                    color: AppColors.primary,
                  ),
                  title: Text(notif.title, style: TextStyle(fontWeight: notif.isRead ? FontWeight.normal : FontWeight.bold)),
                  subtitle: Text(notif.message),
                  onTap: () {
                    ref.read(notificationsProvider.notifier).markRead(notif.id);
                    // Group invitation -> open the Accept/Reject screen
                    if (notif.type == 'group_invited' && context.mounted) {
                      context.go('/groups/invitations');
                    }
                  },
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}
