"""
Notification Service
Creates notifications for sharing-related events.
"""
from app.database import supabase


async def _create_notification(user_id: str, message: str, notif_type: str, file_id: str = None):
    """Create a notification record."""
    try:
        data = {
            'user_id': user_id,
            'message': message,
            'type': notif_type,
        }
        if file_id:
            data['related_file_id'] = file_id
        supabase.table('notifications').insert(data).execute()
    except Exception:
        pass  # Don't let notification failures break the main flow


async def notify_file_shared(target_user_id: str, file_name: str, sharer_name: str):
    await _create_notification(
        target_user_id,
        f"{sharer_name} shared '{file_name}' with you",
        'file_shared',
    )


async def notify_permission_changed(target_user_id: str, file_name: str, new_role: str):
    await _create_notification(
        target_user_id,
        f"Your access to '{file_name}' was changed to {new_role}",
        'permission_changed',
    )


async def notify_access_revoked(target_user_id: str, file_name: str):
    await _create_notification(
        target_user_id,
        f"Your access to '{file_name}' has been removed",
        'access_revoked',
    )


async def notify_group_invited(receiver_id: str, group_name: str, sender_name: str):
    """A group invitation was created for this user (PENDING)."""
    await _create_notification(
        receiver_id,
        f"{sender_name} has invited you to join the '{group_name}' group",
        'group_invited',
    )


async def notify_group_responded(sender_id: str, group_name: str, receiver_name: str, accepted: bool):
    """The receiver accepted or rejected one of the sender's invitations."""
    action = 'accepted' if accepted else 'rejected'
    await _create_notification(
        sender_id,
        f"{receiver_name} {action} your invitation to join the '{group_name}' group",
        'group_response',
    )
