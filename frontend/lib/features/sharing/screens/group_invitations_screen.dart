import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/group_model.dart';
import '../../../shared/widgets/error_snackbar.dart';
import '../providers/groups_provider.dart';
import '../widgets/invitation_card.dart';

/// GroupInvitationsScreen (spec §10)
///
/// Lists invitations sent TO the authenticated user.
/// Pending invitations show Accept / Reject buttons; the backend
/// independently verifies the receiver + PENDING status on every action.
class GroupInvitationsScreen extends ConsumerStatefulWidget {
  const GroupInvitationsScreen({super.key});

  @override
  ConsumerState<GroupInvitationsScreen> createState() =>
      _GroupInvitationsScreenState();
}

class _GroupInvitationsScreenState
    extends ConsumerState<GroupInvitationsScreen> {
  String? _busyId;

  Future<void> _respond(GroupInvitation invitation, {required bool accept}) async {
    if (_busyId != null) return;
    setState(() => _busyId = invitation.invitationId);
    try {
      final notifier = ref.read(groupInvitationsProvider.notifier);
      if (accept) {
        await notifier.accept(invitation.invitationId);
        if (mounted) {
          showTimedSnackBar(
            context,
            SnackBar(
              content: Text("You joined '${invitation.groupName}'"),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } else {
        await notifier.reject(invitation.invitationId);
        if (mounted) {
          showTimedSnackBar(
            context,
            const SnackBar(
              content: Text('Group invitation rejected.'),
              backgroundColor: AppColors.success,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        showTimedSnackBar(
          context,
          SnackBar(
            content: Text(apiErrorMessage(e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invitationsAsync = ref.watch(groupInvitationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Group Invitations'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () =>
                ref.read(groupInvitationsProvider.notifier).load(),
          ),
        ],
      ),
      body: invitationsAsync.when(
        data: (invitations) {
          if (invitations.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.mail_outline,
                      size: 80, color: AppColors.textSecondary),
                  SizedBox(height: 16),
                  Text(
                    'No group invitations',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 16),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'When someone invites you to join their group,\nthe request will appear here.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          final pending =
              invitations.where((i) => i.isPending).toList();
          final responded =
              invitations.where((i) => !i.isPending).toList();

          return RefreshIndicator(
            onRefresh: () =>
                ref.read(groupInvitationsProvider.notifier).load(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (pending.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      'Pending',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  ...pending.map((inv) => InvitationCard(
                        invitation: inv,
                        busy: _busyId == inv.invitationId,
                        onAccept: () => _respond(inv, accept: true),
                        onReject: () => _respond(inv, accept: false),
                      )),
                ],
                if (responded.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.only(left: 4, top: 12, bottom: 8),
                    child: Text(
                      'Responded',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  ...responded.map((inv) => InvitationCard(
                        invitation: inv,
                        busy: false,
                        onAccept: () {},
                        onReject: () {},
                      )),
                ],
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Error: ${apiErrorMessage(e)}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.error),
            ),
          ),
        ),
      ),
    );
  }
}
