import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../admin/core/services/storage_service.dart';
import '../models/member_payment.dart';
import 'demo_phone_auth_service.dart';

abstract class MemberPaymentService {
  Future<List<MemberPayment>> loadPayments({required int memberId});
}

class LocalMemberPaymentService implements MemberPaymentService {
  LocalMemberPaymentService._();

  static final instance = LocalMemberPaymentService._();

  @override
  Future<List<MemberPayment>> loadPayments({required int memberId}) async {
    if (!DemoPhoneAuthService.enabled ||
        memberId <= 0 ||
        FirebaseAuth.instance.currentUser != null) {
      return [];
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final phone = prefs.getString('signed_in_phone');

    if (phone == null) return [];

    final member = DemoPhoneAuthService.findMember(phone);

    if (member == null || member.id != memberId) {
      return [];
    }

    final storage = await StorageService.init();

    final payments = storage
        .getDemoPayments()
        .where(
          (payment) =>
              payment.memberId == 'demo_member_$memberId' &&
              payment.amount.isFinite &&
              payment.amount > 0 &&
              payment.currency == 'LKR',
        )
        .map(
          (payment) => MemberPayment(
            id: payment.id,
            memberId: memberId,
            title: payment.title.isEmpty ? 'Class Fee' : payment.title,
            groupName: payment.groupName,
            amount: payment.amount,
            currency: payment.currency,
            dueDate: payment.dueDate,
            isPaid: payment.isPaid,
            paidAt: payment.paidAt,
            note: payment.note,
          ),
        )
        .toList();

    payments.sort((a, b) => a.dueDate.compareTo(b.dueDate));

    return List.unmodifiable(payments);
  }
}
