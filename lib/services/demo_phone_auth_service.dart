import 'package:flutter/foundation.dart';

import '../mock_data.dart';

enum DemoPhoneRole { superAdmin, admin, member, none }

class DemoPhoneAuthService {
  DemoPhoneAuthService._();

  static const bool enabled =
      kDebugMode && bool.fromEnvironment('AIRO_DEMO_LOGIN', defaultValue: true);

  static const String adminPhone = '0771111111';
  static const String superAdminPhone = '0772222222';
  static const String demoOtp = '123456';

  static String normalizePhone(String phone) {
    var value = phone.replaceAll(RegExp(r'[\s()-]'), '');

    if (value.startsWith('+94')) {
      value = '0${value.substring(3)}';
    } else if (value.startsWith('94') && value.length == 11) {
      value = '0${value.substring(2)}';
    } else if (value.length == 9 && value.startsWith('7')) {
      value = '0$value';
    }

    return value;
  }

  static bool isValidPhone(String phone) {
    return RegExp(r'^07[0-9]{8}$').hasMatch(normalizePhone(phone));
  }

  static Member? findMember(String phone) {
    if (!enabled) return null;

    return MockDb.findMemberByPhone(normalizePhone(phone));
  }

  static DemoPhoneRole roleFor(String phone) {
    if (!enabled || !isValidPhone(phone)) {
      return DemoPhoneRole.none;
    }

    final number = normalizePhone(phone);

    if (number == superAdminPhone) {
      return DemoPhoneRole.superAdmin;
    }

    if (number == adminPhone) {
      return DemoPhoneRole.admin;
    }

    if (findMember(number) != null) {
      return DemoPhoneRole.member;
    }

    return DemoPhoneRole.none;
  }

  static bool verifyOtp(String phone, String otp) {
    return enabled &&
        roleFor(phone) != DemoPhoneRole.none &&
        otp.trim() == demoOtp;
  }
}
