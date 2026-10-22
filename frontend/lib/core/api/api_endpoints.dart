class ApiEndpoints {
  // Auth
  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String verifyOtp = '/auth/verify-otp';
  static const String resendOtp = '/auth/resend-otp';

  // Documents
  static const String documents = '/documents/';
  static const String documentUpload = '/documents/upload';

  // Folders
  static const String folders = '/folders/';

  // Sharing (legacy)
  static const String sharing = '/sharing/';
  static const String sharedByMe = '/sharing/by-me';
  static const String sharedWithMe = '/sharing/with-me';

  // File Sharing (new role-based system)
  static const String fileSharing = '/files';
  static const String fileSharedByMe = '/files/shared-by-me';
  static const String fileSharedWithMe = '/files/shared-with-me';
  static const String fileUsersSearch = '/files/users/search';

  // Roles
  static const String roles = '/roles/';
  static const String documentRoles = '/roles/document/';

  // Notifications
  static const String notifications = '/notifications/';

  // Logs
  static const String logs = '/logs/';

  // Helper: get share URL for a file
  static String fileShare(String fileId) => '/files/$fileId/share';
  static String fileShares(String fileId) => '/files/$fileId/shares';
  static String fileShareUpdate(String fileId, String shareId) =>
      '/files/$fileId/shares/$shareId';
  static String fileView(String fileId) => '/files/$fileId/view';
  static String fileDownload(String fileId) => '/files/$fileId/download';
  static String filePermissions(String fileId) => '/files/$fileId/permissions';
}
