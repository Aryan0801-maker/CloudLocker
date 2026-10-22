import 'package:flutter/material.dart';
import '../../../core/api/api_error.dart';
import '../../../shared/widgets/error_snackbar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/api/api_client.dart';
import '../../../core/crypto/encryption_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/document_model.dart';
import '../../../shared/models/group_model.dart';
import '../providers/sharing_provider.dart';
import '../providers/groups_provider.dart';

/// User-facing share setup failure (e.g. recipient has no encryption keys).
class ShareSetupException implements Exception {
  final String message;
  const ShareSetupException(this.message);
  @override
  String toString() => message;
}

class ShareDocumentSheet extends ConsumerStatefulWidget {
  final String documentId;
  final String? documentName;

  const ShareDocumentSheet({super.key, required this.documentId, this.documentName});

  static void show(BuildContext context, DocumentModel document) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ShareDocumentSheet(
        documentId: document.documentId,
        documentName: document.fileName,
      ),
    );
  }

  @override
  ConsumerState<ShareDocumentSheet> createState() => _ShareDocumentSheetState();
}

class _ShareDocumentSheetState extends ConsumerState<ShareDocumentSheet> {
  // Share mode: 'individual' or 'group'
  String _shareMode = 'individual';

  // Individual sharing
  final _emailController = TextEditingController();
  String? _emailError;

  // Role & permissions
  String _selectedRole = 'viewer';
  bool _allowDownload = true;

  // Time-based expiry
  String _expiryOption = 'never'; // 'never', '1hour', '1day', '7days', '30days', 'custom'
  DateTime? _customExpiryDate;

  // Group sharing
  String? _selectedGroupId;

  // UI state
  bool _isSharing = false;
  bool _showSuccess = false;
  String? _sharedEmail;
  int _sharedCount = 0;

  // Owner document (encryption state for this file)
  DocumentModel? _ownerDoc;

  // Sharing status: who the file is ALREADY shared with + watermark trail
  List<Map<String, dynamic>> _existingShares = [];
  List<Map<String, dynamic>> _accessEvents = [];
  bool _statusLoaded = false;
  bool _statusFailed = false;

  @override
  void initState() {
    super.initState();
    _loadOwnerDoc().then((_) {
      if (mounted) setState(() {}); // refresh the encrypted-share hint
    });
    _loadShareStatus();
  }

  /// Load existing recipients + the watermark/access trail so the owner can
  /// see who already has this file (including users they may not remember)
  /// before granting new access. Failures hide the panel, never break sharing.
  Future<void> _loadShareStatus() async {
    try {
      final api = ApiClient();
      final sharesRes = await api.get('/files/${widget.documentId}/shares');
      final trailRes = await api.get('/files/${widget.documentId}/access-trail');

      final sharesRaw = sharesRes.data is Map
          ? (sharesRes.data['shared_users'] as List?)
          : null;
      final eventsRaw = trailRes.data is Map
          ? (trailRes.data['events'] as List?)
          : null;

      if (!mounted) return;
      setState(() {
        _existingShares = (sharesRaw ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _accessEvents = (eventsRaw ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _statusLoaded = true;
        _statusFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusLoaded = true;
        _statusFailed = true;
      });
    }
  }

  /// Fetch the owner's view of this document (has is_encrypted + wrappedKey).
  /// Cached for the lifetime of the sheet; failures fall back to "not encrypted"
  /// so sharing a regular file can never break.
  Future<DocumentModel> _loadOwnerDoc() async {
    final cached = _ownerDoc;
    if (cached != null) return cached;
    try {
      final api = ApiClient();
      final res = await api.get('/documents/${widget.documentId}');
      final doc = DocumentModel.fromJson(res.data as Map<String, dynamic>);
      _ownerDoc = doc;
      return doc;
    } catch (_) {
      return DocumentModel(
        documentId: widget.documentId,
        userId: '',
        fileName: widget.documentName ?? 'Document',
        fileType: '',
        fileSize: 0,
        uploadDate: DateTime.now(),
      );
    }
  }

  /// For an encrypted file: look up [email]'s public key and wrap this
  /// file's encryption key to it. Throws [ShareSetupException] with a
  /// user-readable explanation when that is impossible.
  Future<String> _wrapKeyForEmail(DocumentModel doc, String email) async {
    final api = ApiClient();
    final resp = await api.get(
      '/files/users/encryption-key',
      queryParameters: {'email': email},
    );
    final pubkey = resp.data['encryption_public_key'] as String?;
    if (pubkey == null || pubkey.isEmpty) {
      throw ShareSetupException(
        '$email has not set up encryption keys yet. Ask them to sign in to this app once, then share again.',
      );
    }
    final wrapped = doc.wrappedKey;
    if (wrapped == null || wrapped.isEmpty) {
      throw const ShareSetupException('Missing file key — sign out and sign in again, then retry.');
    }
    if (!EncryptionService.isReady) {
      throw const ShareSetupException('Encryption keys not ready — sign out and sign in again.');
    }
    return EncryptionService.wrapKeyForRecipient(
      ownerWrappedKeyB64: wrapped,
      fileId: doc.documentId,
      recipientPublicKeyB64: pubkey,
    );
  }

  /// For an encrypted file: wrap the file key for every group member that
  /// has encryption keys. Returns email -> wrapped key. Members without
  /// keys are left out (the server reports them as failed shares).
  Future<Map<String, String>> _wrapKeysForGroup(DocumentModel doc, String groupId) async {
    final api = ApiClient();
    final res = await api.get('/groups/$groupId');
    final detail = ShareGroupDetail.fromJson(res.data as Map<String, dynamic>);
    final wrapped = doc.wrappedKey;
    if (wrapped == null || wrapped.isEmpty) {
      throw const ShareSetupException('Missing file key — sign out and sign in again, then retry.');
    }
    if (!EncryptionService.isReady) {
      throw const ShareSetupException('Encryption keys not ready — sign out and sign in again.');
    }

    final keys = <String, String>{};
    for (final member in detail.members) {
      if (!member.hasEncryptionKey) continue;
      keys[member.email] = await EncryptionService.wrapKeyForRecipient(
        ownerWrappedKeyB64: wrapped,
        fileId: doc.documentId,
        recipientPublicKeyB64: member.encryptionPublicKey!,
      );
    }
    if (keys.isEmpty) {
      throw const ShareSetupException(
        'No group member has encryption keys yet. Ask them to sign in to this app once, then share again.',
      );
    }
    return keys;
  }

  void _showSetupError(Object e) {
    if (!mounted) return;
    showTimedSnackBar(context, 
      SnackBar(
        content: Text(e is ShareSetupException ? e.message : 'Failed to share file'),
        backgroundColor: AppColors.error,
      ),
    );
  }

  // ============================================================
  // SHARING STATUS PANEL (existing recipients + watermark trail)
  // ============================================================

  Widget _buildSharingStatus() {
    if (_statusFailed) return const SizedBox.shrink();

    final hasShares = _existingShares.isNotEmpty;
    final hasEvents = _accessEvents.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: !_statusLoaded
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Current recipients ──
                Row(
                  children: [
                    const Icon(Icons.people, size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hasShares
                            ? 'Already shared with ${_existingShares.length} ${_existingShares.length == 1 ? 'user' : 'users'}'
                            : 'Not shared with anyone yet',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                if (hasShares) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _existingShares.map((share) {
                      final name = (share['name'] as String? ?? '').trim();
                      final email = share['email'] as String? ?? '';
                      final isEditor = share['role'] == 'editor';
                      final accent =
                          isEditor ? AppColors.warning : AppColors.primary;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceDark,
                          borderRadius: BorderRadius.circular(8),
                          border:
                              Border.all(color: accent.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.person, size: 13, color: accent),
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 150),
                              child: Text(
                                name.isNotEmpty ? name : email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.white),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isEditor ? 'Editor' : 'Viewer',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
                if (hasShares && hasEvents)
                  const Divider(height: 22, color: Colors.white10),
                // ── Watermark & access trail ──
                if (hasEvents) ...[
                  Row(
                    children: [
                      const Icon(Icons.branding_watermark,
                          size: 16, color: AppColors.secondary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Watermark & access trail',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._accessEvents
                      .take(6)
                      .map((event) => _buildTrailRow(event)),
                ],
                const SizedBox(height: 8),
                // ── Watermark note (always visible) ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.shield_outlined,
                        size: 13, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Every download is invisibly watermarked with the recipient\u2019s email & timestamp — if a copy leaks, it can be traced back from this trail.',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildTrailRow(Map<String, dynamic> event) {
    final action = (event['action'] ?? '').toString();
    final actor = event['actor'] is Map
        ? Map<String, dynamic>.from(event['actor'] as Map)
        : <String, dynamic>{};
    final affected = event['affected'] is Map
        ? Map<String, dynamic>.from(event['affected'] as Map)
        : null;
    final actorName = _personLabel(actor);
    final affectedName =
        affected == null ? null : _personLabel(affected);

    String text;
    IconData icon;
    Color color;
    switch (action) {
      case 'FILE_SHARED':
        icon = Icons.share;
        color = AppColors.primary;
        text = affectedName == null
            ? '$actorName shared this file'
            : '$actorName shared this file with $affectedName';
        break;
      case 'FILE_VIEWED':
        icon = Icons.visibility;
        color = AppColors.secondary;
        text = '$actorName viewed this file';
        break;
      case 'FILE_DOWNLOADED':
        icon = Icons.branding_watermark;
        color = AppColors.primary;
        text = '$actorName downloaded a watermarked copy';
        break;
      case 'ACCESS_REVOKED':
        icon = Icons.block;
        color = AppColors.error;
        text = affectedName == null
            ? '$actorName lost access'
            : '$actorName revoked $affectedName\u2019s access';
        break;
      case 'ROLE_CHANGED':
        icon = Icons.admin_panel_settings;
        color = AppColors.warning;
        text = affectedName == null
            ? '$actorName changed a role'
            : '$actorName changed $affectedName\u2019s role';
        break;
      default:
        icon = Icons.history;
        color = AppColors.textSecondary;
        text = '$actorName — ${action.replaceAll('_', ' ').toLowerCase()}';
    }

    var when = '';
    final createdAt = event['created_at']?.toString();
    if (createdAt != null && createdAt.isNotEmpty) {
      try {
        when = DateFormat('dd MMM, HH:mm')
            .format(DateTime.parse(createdAt).toLocal());
      } catch (_) {}
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ),
          if (when.isNotEmpty)
            Text(
              when,
              style: const TextStyle(
                  fontSize: 10, color: AppColors.textSecondary),
            ),
        ],
      ),
    );
  }

  String _personLabel(Map<String, dynamic> person) {
    final name = (person['name'] as String? ?? '').trim();
    if (name.isNotEmpty) return name;
    final email = person['email'] as String? ?? '';
    return email.isNotEmpty ? email : 'Someone';
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  static final _emailRegex = RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');

  String? _validateEmail(String email) {
    email = email.trim();
    if (email.isEmpty) return 'Email is required';
    if (email.length > 254) return 'Email is too long';
    if (email.contains('..')) return 'Email contains consecutive dots';
    if (!_emailRegex.hasMatch(email)) return 'Enter a valid email address';
    return null;
  }

  String? _computeExpiryIso() {
    switch (_expiryOption) {
      case '1hour':
        return DateTime.now().add(const Duration(hours: 1)).toUtc().toIso8601String();
      case '1day':
        return DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String();
      case '7days':
        return DateTime.now().add(const Duration(days: 7)).toUtc().toIso8601String();
      case '30days':
        return DateTime.now().add(const Duration(days: 30)).toUtc().toIso8601String();
      case 'custom':
        if (_customExpiryDate != null) {
          return _customExpiryDate!.toUtc().toIso8601String();
        }
        return null;
      default:
        return null;
    }
  }

  Future<void> _shareFile() async {
    if (_shareMode == 'individual') {
      await _shareWithIndividual();
    } else {
      await _shareWithGroup();
    }
  }

  Future<void> _shareWithIndividual() async {
    final email = _emailController.text.trim();
    final error = _validateEmail(email);
    if (error != null) {
      setState(() => _emailError = error);
      return;
    }
    setState(() {
      _emailError = null;
      _isSharing = true;
    });

    try {
      // End-to-end encryption: fetch this file's state and wrap its key
      // to the recipient before the share row is created.
      String? recipientKey;
      final doc = await _loadOwnerDoc();
      if (doc.isEncrypted) {
        recipientKey = await _wrapKeyForEmail(doc, email);
      }

      final result = await ref.read(sharedByMeProvider.notifier).shareFile(
        fileId: widget.documentId,
        email: email,
        role: _selectedRole,
        allowDownload: _allowDownload,
        expiresAt: _computeExpiryIso() != null ? DateTime.parse(_computeExpiryIso()!) : null,
        recipientKey: recipientKey,
      );

      if (result != null && mounted) {
        setState(() {
          _showSuccess = true;
          _sharedEmail = email;
          _sharedCount = 1;
        });
        _loadShareStatus(); // include the new recipient in the panel
      }
    } on ShareSetupException catch (e) {
      _showSetupError(e);
    } catch (e) {
      if (mounted) {
        String message = 'Failed to share file';
        if (e is DioException && e.response?.data is Map) {
          message = e.response?.data['detail'] ?? message;
        }
        showTimedSnackBar(context, 
          SnackBar(content: Text(message), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _shareWithGroup() async {
    if (_selectedGroupId == null) {
      showTimedSnackBar(context, 
        const SnackBar(content: Text('Please select a group'), backgroundColor: AppColors.error),
      );
      return;
    }
    setState(() => _isSharing = true);

    try {
      // End-to-end encryption: wrap the file key for every group member
      // that has encryption keys, then hand the map to the backend.
      Map<String, String>? recipientKeys;
      final doc = await _loadOwnerDoc();
      if (doc.isEncrypted) {
        recipientKeys = await _wrapKeysForGroup(doc, _selectedGroupId!);
      }

      final result = await ref.read(sharedByMeProvider.notifier).shareWithGroup(
        fileId: widget.documentId,
        groupId: _selectedGroupId!,
        role: _selectedRole,
        allowDownload: _allowDownload,
        expiresAt: _computeExpiryIso(),
        recipientKeys: recipientKeys,
      );

      if (result != null && mounted) {
        final sharedCount = result['shared_count'] ?? 0;
        final failedCount = result['failed_count'] ?? 0;
        setState(() {
          _showSuccess = true;
          _sharedEmail = null;
          _sharedCount = sharedCount;
        });
        _loadShareStatus(); // include the new recipients in the panel
        if (failedCount > 0) {
          final errors = (result['errors'] as List?) ?? [];
          final reason = errors.isNotEmpty && errors.first is Map
              ? (errors.first['error']?.toString() ?? '')
              : '';
          showTimedSnackBar(context, 
            SnackBar(
              content: Text(
                reason.isNotEmpty
                    ? '$failedCount member(s) skipped: $reason'
                    : '$failedCount members could not be shared with',
              ),
              backgroundColor: AppColors.warning,
            ),
          );
        }
      }
    } on ShareSetupException catch (e) {
      _showSetupError(e);
    } catch (e) {
      if (mounted) {
        String message = 'Failed to share with group';
        if (e is DioException && e.response?.data is Map) {
          message = e.response?.data['detail'] ?? message;
        }
        showTimedSnackBar(context, 
          SnackBar(content: Text(message), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 24,
        right: 24,
        top: 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.share, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Share "${widget.documentName ?? 'Document'}"',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (_ownerDoc?.isEncrypted ?? false)
                            ? '🔒 End-to-end encrypted • Grant access with role and expiry'
                            : 'Grant access with role and expiry',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            _buildSharingStatus(),

            const SizedBox(height: 16),

            if (_showSuccess)
              _buildSuccessState()
            else
              _buildFormState(),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessState() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          const Icon(Icons.check_circle, color: AppColors.success, size: 48),
          const SizedBox(height: 16),
          Text(
            _shareMode == 'group' ? 'Group Shared Successfully!' : 'File Shared Successfully!',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          if (_sharedEmail != null)
            Text(
              'Shared with $_sharedEmail',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          if (_sharedCount > 0 && _shareMode == 'group')
            Text(
              'Shared with $_sharedCount member${_sharedCount == 1 ? '' : 's'}',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _selectedRole == 'editor'
                  ? AppColors.warning.withValues(alpha: 0.15)
                  : AppColors.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Role: ${_selectedRole == 'editor' ? 'Editor' : 'Viewer'}${_expiryOption != 'never' ? ' • ${_expiryLabel}' : ''}',
              style: TextStyle(
                color: _selectedRole == 'editor' ? AppColors.warning : AppColors.primary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
              ),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }

  String get _expiryLabel {
    switch (_expiryOption) {
      case '1hour': return 'Expires in 1 hour';
      case '1day': return 'Expires in 1 day';
      case '7days': return 'Expires in 7 days';
      case '30days': return 'Expires in 30 days';
      case 'custom':
        if (_customExpiryDate != null) {
          return 'Expires ${_customExpiryDate!.day}/${_customExpiryDate!.month}/${_customExpiryDate!.year}';
        }
        return 'Custom expiry';
      default: return 'No expiry';
    }
  }

  Widget _buildFormState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Share Mode Toggle ──
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.cardDark,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: _ModeTab(
                  icon: Icons.person,
                  label: 'Individual',
                  isSelected: _shareMode == 'individual',
                  onTap: () => setState(() => _shareMode = 'individual'),
                ),
              ),
              Expanded(
                child: _ModeTab(
                  icon: Icons.group,
                  label: 'Group',
                  isSelected: _shareMode == 'group',
                  onTap: () => setState(() => _shareMode = 'group'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── Individual: Email Input ──
        if (_shareMode == 'individual') ...[
          TextField(
            controller: _emailController,
            decoration: InputDecoration(
              labelText: 'Share with (email)',
              hintText: 'colleague@example.com',
              prefixIcon: const Icon(Icons.email_outlined),
              errorText: _emailError,
              errorStyle: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            onChanged: (val) {
              if (_emailError != null) {
                final error = _validateEmail(val);
                if (error == null) setState(() => _emailError = null);
              }
            },
          ),
          const SizedBox(height: 16),
        ],

        // ── Group: Group Picker ──
        if (_shareMode == 'group') ...[
          _buildGroupPicker(),
          const SizedBox(height: 16),
        ],

        // ── Role Selector (integrated) ──
        const Text('Permission Level', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _RoleOptionCard(
                icon: Icons.visibility,
                title: 'Viewer',
                subtitle: 'Can view & preview',
                isSelected: _selectedRole == 'viewer',
                color: AppColors.primary,
                onTap: () => setState(() {
                  _selectedRole = 'viewer';
                  _allowDownload = false;
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _RoleOptionCard(
                icon: Icons.edit,
                title: 'Editor',
                subtitle: 'Can view, download & edit',
                isSelected: _selectedRole == 'editor',
                color: AppColors.warning,
                onTap: () => setState(() {
                  _selectedRole = 'editor';
                  _allowDownload = true;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── Allow Download Toggle ──
        if (_selectedRole == 'viewer') ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.cardDark,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _allowDownload ? Icons.download : Icons.block,
                  color: _allowDownload ? AppColors.success : AppColors.textSecondary,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Allow Download', style: TextStyle(fontWeight: FontWeight.w500, fontSize: 14)),
                      Text(
                        _allowDownload ? 'Viewer can download the file' : 'Viewer can only preview (no download)',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _allowDownload,
                  onChanged: (val) => setState(() => _allowDownload = val),
                  activeThumbColor: AppColors.success,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // ── Time-Based Expiry ──
        const Text('Access Expiry', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        _buildExpiryPicker(),
        const SizedBox(height: 20),

        // ── Share Button ──
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _isSharing ? null : _shareFile,
            icon: _isSharing
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Icon(_shareMode == 'group' ? Icons.group_add : Icons.share, size: 18),
            label: Text(_isSharing
                ? 'Sharing...'
                : _shareMode == 'group'
                    ? 'Share with Group'
                    : 'Share File'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildGroupPicker() {
    final groupsAsync = ref.watch(groupsProvider);
    return groupsAsync.when(
      data: (groups) {
        if (groups.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              children: [
                const Icon(Icons.group_off, color: AppColors.textSecondary, size: 32),
                const SizedBox(height: 8),
                const Text('No groups yet', style: TextStyle(color: AppColors.textSecondary)),
                const SizedBox(height: 4),
                const Text(
                  'Create a group first to share with multiple people at once.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pop(context);
                    context.go('/groups');
                  },
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Create Group'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.primary),
                ),
              ],
            ),
          );
        }
        return DropdownButtonFormField<String>(
          initialValue: _selectedGroupId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Select Group',
            prefixIcon: Icon(Icons.group),
          ),
          items: groups.map((g) {
            return DropdownMenuItem(
              value: g.id,
              child: Row(
                children: [
                  Expanded(child: Text(g.name, overflow: TextOverflow.ellipsis)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${g.memberCount}',
                      style: const TextStyle(fontSize: 11, color: AppColors.primary),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
          onChanged: (val) => setState(() => _selectedGroupId = val),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Text('Error loading groups: ${apiErrorMessage(e)}', style: const TextStyle(color: AppColors.error)),
    );
  }

  Widget _buildExpiryPicker() {
    final options = [
      ('never', 'No Expiry', Icons.all_inclusive),
      ('1hour', '1 Hour', Icons.timer),
      ('1day', '1 Day', Icons.today),
      ('7days', '7 Days', Icons.date_range),
      ('30days', '30 Days', Icons.calendar_month),
      ('custom', 'Custom Date', Icons.edit_calendar),
    ];

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.cardDark,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: options.map((opt) {
              final isSelected = _expiryOption == opt.$1;
              return GestureDetector(
                onTap: () async {
                  if (opt.$1 == 'custom') {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now().add(const Duration(days: 1)),
                      firstDate: DateTime.now().add(const Duration(hours: 1)),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      builder: (context, child) {
                        return Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme: const ColorScheme.dark(
                              primary: AppColors.primary,
                              surface: AppColors.surfaceDark,
                            ),
                          ),
                          child: child!,
                        );
                      },
                    );
                    if (picked != null) {
                      setState(() {
                        _expiryOption = 'custom';
                        _customExpiryDate = picked;
                      });
                    }
                  } else {
                    setState(() {
                      _expiryOption = opt.$1;
                      _customExpiryDate = null;
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary.withValues(alpha: 0.2)
                        : Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected ? AppColors.primary : Colors.white10,
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(opt.$3, size: 14, color: isSelected ? AppColors.primary : AppColors.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        opt.$2,
                        style: TextStyle(
                          fontSize: 12,
                          color: isSelected ? AppColors.primary : AppColors.textSecondary,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          if (_expiryOption == 'custom' && _customExpiryDate != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event, size: 14, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Expires: ${_customExpiryDate!.day}/${_customExpiryDate!.month}/${_customExpiryDate!.year}',
                    style: const TextStyle(fontSize: 12, color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// HELPER WIDGETS
// ============================================================

class _ModeTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: isSelected ? Colors.white : AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleOptionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  const _RoleOptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.15) : AppColors.cardDark,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : Colors.white10,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? color : AppColors.textSecondary, size: 24),
            const SizedBox(height: 8),
            Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: isSelected ? color : null)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 10, color: AppColors.textSecondary), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
