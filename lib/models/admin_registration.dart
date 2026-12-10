enum AdminRegistrationStatus { pending, approved, rejected }

class AdminRegistration {
  final String id;
  final String fullName;
  final String nicNumber;
  final String mobileNumber;
  final String email;
  final String organization;
  final String subject;
  final String qualification;
  final AdminRegistrationStatus status;
  final String? rejectionReason;
  final DateTime submittedAt;
  final DateTime? reviewedAt;

  const AdminRegistration({
    required this.id,
    required this.fullName,
    required this.nicNumber,
    required this.mobileNumber,
    required this.email,
    required this.organization,
    required this.subject,
    required this.qualification,
    required this.submittedAt,
    this.status = AdminRegistrationStatus.pending,
    this.rejectionReason,
    this.reviewedAt,
  });

  bool get isPending => status == AdminRegistrationStatus.pending;

  bool get isApproved => status == AdminRegistrationStatus.approved;

  bool get isRejected => status == AdminRegistrationStatus.rejected;

  AdminRegistration review({
    required AdminRegistrationStatus newStatus,
    String? reason,
  }) {
    if (!isPending) {
      throw StateError('Request has already been reviewed.');
    }

    if (newStatus == AdminRegistrationStatus.pending) {
      throw ArgumentError('Invalid review status.');
    }

    final cleanReason = reason?.trim();

    if (newStatus == AdminRegistrationStatus.rejected &&
        (cleanReason == null || cleanReason.isEmpty)) {
      throw ArgumentError('Rejection reason is required.');
    }

    return AdminRegistration(
      id: id,
      fullName: fullName,
      nicNumber: nicNumber,
      mobileNumber: mobileNumber,
      email: email,
      organization: organization,
      subject: subject,
      qualification: qualification,
      submittedAt: submittedAt,
      status: newStatus,
      rejectionReason: newStatus == AdminRegistrationStatus.rejected
          ? cleanReason
          : null,
      reviewedAt: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fullName': fullName,
      'nicNumber': nicNumber,
      'mobileNumber': mobileNumber,
      'email': email,
      'organization': organization,
      'subject': subject,
      'qualification': qualification,
      'status': status.name,
      'rejectionReason': rejectionReason,
      'submittedAt': submittedAt.toUtc().toIso8601String(),
      'reviewedAt': reviewedAt?.toUtc().toIso8601String(),
    };
  }

  factory AdminRegistration.fromJson(Map<String, dynamic> json) {
    return AdminRegistration(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      nicNumber: json['nicNumber'] as String,
      mobileNumber: json['mobileNumber'] as String,
      email: json['email'] as String,
      organization: json['organization'] as String,
      subject: json['subject'] as String,
      qualification: json['qualification'] as String,
      status: AdminRegistrationStatus.values.byName(json['status'] as String),
      rejectionReason: json['rejectionReason'] as String?,
      submittedAt: DateTime.parse(json['submittedAt'] as String).toLocal(),
      reviewedAt: json['reviewedAt'] == null
          ? null
          : DateTime.parse(json['reviewedAt'] as String).toLocal(),
    );
  }
}
