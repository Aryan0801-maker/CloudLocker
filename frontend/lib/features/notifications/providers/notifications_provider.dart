import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../shared/models/notification_model.dart';

class NotificationsNotifier extends StateNotifier<AsyncValue<List<NotificationModel>>> {
  final ApiClient _api = ApiClient();

  NotificationsNotifier() : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/notifications/');
      final rawNotifs = (response.data as List? ?? []);
      final notifs = rawNotifs
          .map((e) => NotificationModel.fromJson(e as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(notifs);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> markRead(String id) async {
    try {
      await _api.put('/notifications/$id/read');
      if (state.hasValue) {
        state = AsyncValue.data(
          state.value!.map((n) => n.id == id
              ? NotificationModel(
                  id: n.id,
                  userId: n.userId,
                  title: n.title,
                  message: n.message,
                  type: n.type,
                  isRead: true,
                  createdAt: n.createdAt,
                )
              : n).toList(),
        );
      }
    } catch (_) {
      // Optimistic update even if API fails
      if (state.hasValue) {
        state = AsyncValue.data(
          state.value!.map((n) => n.id == id
              ? NotificationModel(
                  id: n.id,
                  userId: n.userId,
                  title: n.title,
                  message: n.message,
                  type: n.type,
                  isRead: true,
                  createdAt: n.createdAt,
                )
              : n).toList(),
        );
      }
    }
  }

  Future<void> markAllRead() async {
    try {
      await _api.put('/notifications/read-all');
      if (state.hasValue) {
        state = AsyncValue.data(
          state.value!
              .map((n) => NotificationModel(
                    id: n.id,
                    userId: n.userId,
                    title: n.title,
                    message: n.message,
                    type: n.type,
                    isRead: true,
                    createdAt: n.createdAt,
                  ))
              .toList(),
        );
      }
    } catch (_) {
      if (state.hasValue) {
        state = AsyncValue.data(
          state.value!
              .map((n) => NotificationModel(
                    id: n.id,
                    userId: n.userId,
                    title: n.title,
                    message: n.message,
                    type: n.type,
                    isRead: true,
                    createdAt: n.createdAt,
                  ))
              .toList(),
        );
      }
    }
  }

  Future<void> delete(String id) async {
    try {
      await _api.delete('/notifications/$id');
    } catch (_) {
      // Continue with local removal
    }
    if (state.hasValue) {
      state = AsyncValue.data(
          state.value!.where((n) => n.id != id).toList());
    }
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, AsyncValue<List<NotificationModel>>>(
        (ref) => NotificationsNotifier());

final unreadCountProvider = Provider<int>((ref) {
  final state = ref.watch(notificationsProvider);
  return state.maybeWhen(
    data: (notifs) => notifs.where((n) => !n.isRead).length,
    orElse: () => 0,
  );
});
