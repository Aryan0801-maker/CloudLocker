class ActivityLogModel {
  final String logId;
  final String userId;
  final String action;
  final String? documentId;
  final String? documentName;
  final String? details;
  final DateTime timestamp;

  ActivityLogModel({
    required this.logId,
    required this.userId,
    required this.action,
    this.documentId,
    this.documentName,
    this.details,
    required this.timestamp,
  });

  factory ActivityLogModel.fromJson(Map<String, dynamic> json) {
    return ActivityLogModel(
      logId: (json['log_id'] ?? json['logId'] ?? json['id'] ?? '').toString(),
      userId: (json['user_id'] ?? json['userId'] ?? '').toString(),
      action: (json['action'] ?? 'Unknown Action').toString(),
      documentId: json['document_id']?.toString() ?? json['documentId']?.toString(),
      documentName: json['document_name']?.toString() ?? json['documentName']?.toString(),
      details: json['details']?.toString(),
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'log_id': logId,
      'user_id': userId,
      'action': action,
      'document_id': documentId,
      'document_name': documentName,
      'details': details,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}
