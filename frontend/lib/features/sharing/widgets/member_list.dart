import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/group_model.dart';

/// List of group members with role chips (Owner / Member).
/// When [onRemove] is provided (group owner only), each non-owner member
/// row gets a remove button.
class MemberList extends StatelessWidget {
  final List<GroupMember> members;
  final String? currentUserId;
  final bool canRemove;
  final void Function(GroupMember member)? onRemove;

  const MemberList({
    super.key,
    required this.members,
    this.currentUserId,
    this.canRemove = false,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(
          child: Text(
            'No members yet.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 320),
      child: ListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: members.length,
        itemBuilder: (context, index) {
          final member = members[index];
          final isMe = member.userId == currentUserId;
          final isOwnerMember = member.isOwner;
          // Never show remove on the owner's row, nor on your own row
          // (leaving the group is handled by the Leave Group button).
          final showRemove =
              canRemove && !isOwnerMember && !isMe && onRemove != null;

          return ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.primary.withValues(alpha: 0.2),
              child: Text(
                member.name.isNotEmpty
                    ? member.name[0].toUpperCase()
                    : (member.email.isNotEmpty
                        ? member.email[0].toUpperCase()
                        : '?'),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    member.name.isNotEmpty ? member.name : member.email,
                    style: const TextStyle(fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isMe) ...[
                  const SizedBox(width: 6),
                  const Text(
                    '(you)',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Text(
              member.email,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isOwnerMember
                        ? AppColors.primary.withValues(alpha: 0.15)
                        : Colors.white10,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isOwnerMember ? 'Owner' : 'Member',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isOwnerMember
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
                if (showRemove)
                  IconButton(
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      color: AppColors.error,
                      size: 20,
                    ),
                    onPressed: () => onRemove!(member),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
