class MemberPayment {
  final String id;
  final int memberId;
  final String title;
  final String groupName;
  final double amount;
  final String currency;
  final DateTime dueDate;
  final bool isPaid;
  final DateTime? paidAt;
  final String note;

  const MemberPayment({
    required this.id,
    required this.memberId,
    required this.title,
    required this.groupName,
    required this.amount,
    required this.dueDate,
    this.currency = 'LKR',
    this.isPaid = false,
    this.paidAt,
    this.note = '',
  });

  bool get hasValidAmount => amount.isFinite && amount > 0;

  bool get isOverdue {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return !isPaid && due.isBefore(today);
  }

  String get status {
    if (isPaid) return 'Paid';
    if (isOverdue) return 'Overdue';
    return 'Pending';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'memberId': memberId,
    'title': title,
    'groupName': groupName,
    'amount': amount,
    'currency': currency,
    'dueDate': dueDate.toIso8601String(),
    'isPaid': isPaid,
    'paidAt': paidAt?.toIso8601String(),
    'note': note,
  };

  factory MemberPayment.fromJson(Map<String, dynamic> json) {
    final payment = MemberPayment(
      id: json['id'] as String,
      memberId: json['memberId'] as int,
      title: json['title'] as String,
      groupName: json['groupName'] as String,
      amount: (json['amount'] as num).toDouble(),
      currency: json['currency'] as String,
      dueDate: DateTime.parse(json['dueDate'] as String),
      isPaid: json['isPaid'] as bool,
      paidAt: json['paidAt'] == null
          ? null
          : DateTime.parse(json['paidAt'] as String),
      note: json['note'] as String? ?? '',
    );

    if (payment.id.isEmpty ||
        payment.memberId <= 0 ||
        !payment.hasValidAmount ||
        payment.currency != 'LKR') {
      throw const FormatException('Invalid payment data');
    }

    return payment;
  }
}
