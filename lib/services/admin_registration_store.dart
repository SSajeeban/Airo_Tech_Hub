import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/admin_registration.dart';
import 'demo_phone_auth_service.dart';

class AdminRegistrationStore extends ChangeNotifier {
  AdminRegistrationStore._();

  static final instance = AdminRegistrationStore._();

  static const _storageKey = 'airo_demo_admin_registrations_v1';

  List<AdminRegistration> _requests = [];
  bool _initialized = false;
  bool _saving = false;

  Future<void>? _initializing;

  bool get isInitialized => _initialized;
  bool get isSaving => _saving;

  List<AdminRegistration> get requests => List.unmodifiable(_requests);

  List<AdminRegistration> get pending =>
      List.unmodifiable(_requests.where((item) => item.isPending));

  List<AdminRegistration> get approved =>
      List.unmodifiable(_requests.where((item) => item.isApproved));

  List<AdminRegistration> get rejected =>
      List.unmodifiable(_requests.where((item) => item.isRejected));

  static String normalizeNic(String value) {
    return value.trim().toUpperCase();
  }

  static bool isValidNic(String value) {
    final nic = normalizeNic(value);

    return RegExp(r'^([0-9]{9}[VX]|[0-9]{12})$').hasMatch(nic);
  }

  static bool isValidEmail(String value) {
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());
  }

  Future<void> initialize() {
    if (!DemoPhoneAuthService.enabled) {
      return Future.error(StateError('Demo registration is disabled.'));
    }

    if (_initialized) return Future.value();

    return _initializing ??= _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);

      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;

        _requests = decoded
            .map(
              (item) => AdminRegistration.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
      }

      _requests.sort((a, b) => b.submittedAt.compareTo(a.submittedAt));

      _initialized = true;
      notifyListeners();
    } finally {
      _initializing = null;
    }
  }

  AdminRegistration? findByPhone(String phone) {
    final number = DemoPhoneAuthService.normalizePhone(phone);

    for (final item in _requests) {
      if (item.mobileNumber == number) {
        return item;
      }
    }

    return null;
  }

  AdminRegistration? findApprovedByPhone(String phone) {
    final item = findByPhone(phone);

    return item != null && item.isApproved ? item : null;
  }

  Future<void> _save(List<AdminRegistration> updated) async {
    final prefs = await SharedPreferences.getInstance();

    final success = await prefs.setString(
      _storageKey,
      jsonEncode(updated.map((item) => item.toJson()).toList()),
    );

    if (!success) {
      throw StateError('Unable to save registration details.');
    }

    _requests = updated;
    notifyListeners();
  }

  Future<AdminRegistration> submit({
    required String fullName,
    required String nicNumber,
    required String mobileNumber,
    required String email,
    required String organization,
    required String subject,
    required String qualification,
  }) async {
    await initialize();

    if (_saving) {
      throw StateError('Please wait.');
    }

    _saving = true;

    try {
      final name = fullName.trim();
      final nic = normalizeNic(nicNumber);
      final phone = DemoPhoneAuthService.normalizePhone(mobileNumber);
      final cleanEmail = email.trim().toLowerCase();

      if (name.isEmpty ||
          organization.trim().isEmpty ||
          subject.trim().isEmpty ||
          qualification.trim().isEmpty) {
        throw ArgumentError('All fields are required.');
      }

      if (!isValidNic(nic)) {
        throw ArgumentError('Invalid NIC number.');
      }

      if (!DemoPhoneAuthService.isValidPhone(phone)) {
        throw ArgumentError('Invalid mobile number.');
      }

      if (!isValidEmail(cleanEmail)) {
        throw ArgumentError('Invalid email address.');
      }

      if (phone == DemoPhoneAuthService.superAdminPhone ||
          phone == DemoPhoneAuthService.adminPhone ||
          DemoPhoneAuthService.findMember(phone) != null) {
        throw StateError('Mobile number is already registered.');
      }

      final previous = findByPhone(phone);

      if (previous != null && !previous.isRejected) {
        throw StateError(
          'A registration already exists for this mobile number.',
        );
      }

      for (final item in _requests) {
        if (item.id == previous?.id) continue;

        if (item.nicNumber == nic) {
          throw StateError('NIC number is already registered.');
        }

        if (item.email == cleanEmail) {
          throw StateError('Email address is already registered.');
        }
      }

      final now = DateTime.now();

      final registration = AdminRegistration(
        id: 'registration_${now.microsecondsSinceEpoch}',
        fullName: name,
        nicNumber: nic,
        mobileNumber: phone,
        email: cleanEmail,
        organization: organization.trim(),
        subject: subject.trim(),
        qualification: qualification.trim(),
        submittedAt: now,
      );

      final updated = [
        registration,
        ..._requests.where((item) => item.id != previous?.id),
      ];

      await _save(updated);

      return registration;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  void _requireSuperAdmin(String phone, String otp) {
    if (!DemoPhoneAuthService.enabled ||
        !DemoPhoneAuthService.verifyOtp(phone, otp) ||
        DemoPhoneAuthService.roleFor(phone) != DemoPhoneRole.superAdmin) {
      throw StateError('Super Admin access required.');
    }
  }

  Future<void> approve(
    String id, {
    required String phone,
    required String otp,
  }) {
    _requireSuperAdmin(phone, otp);

    return _review(id, AdminRegistrationStatus.approved);
  }

  Future<void> reject(
    String id,
    String reason, {
    required String phone,
    required String otp,
  }) {
    _requireSuperAdmin(phone, otp);

    return _review(id, AdminRegistrationStatus.rejected, reason: reason);
  }

  Future<void> _review(
    String id,
    AdminRegistrationStatus status, {
    String? reason,
  }) async {
    await initialize();

    if (_saving) {
      throw StateError('Please wait.');
    }

    _saving = true;

    try {
      final index = _requests.indexWhere((item) => item.id == id);

      if (index == -1) {
        throw StateError('Registration request not found.');
      }

      final reviewed = _requests[index].review(
        newStatus: status,
        reason: reason,
      );

      final updated = List<AdminRegistration>.of(_requests);
      updated[index] = reviewed;

      await _save(updated);
    } finally {
      _saving = false;
      notifyListeners();
    }
  }
}
