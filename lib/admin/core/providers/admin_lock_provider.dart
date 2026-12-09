import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app_lock.dart';
import 'app_providers.dart';

class AdminLockState {
  const AdminLockState({
    this.loaded = false,
    this.type = LockType.none,
    this.fingerprint = false,
    this.locked = false,
  });

  final bool loaded;
  final LockType type;
  final bool fingerprint;
  final bool locked;

  AdminLockState copyWith({
    bool? loaded,
    LockType? type,
    bool? fingerprint,
    bool? locked,
  }) {
    return AdminLockState(
      loaded: loaded ?? this.loaded,
      type: type ?? this.type,
      fingerprint: fingerprint ?? this.fingerprint,
      locked: locked ?? this.locked,
    );
  }
}

class AdminLockNotifier extends StateNotifier<AdminLockState> {
  AdminLockNotifier(this._email) : super(const AdminLockState()) {
    _init();
  }

  final String _email;
  final LocalAuthentication _auth = LocalAuthentication();

  AppLockStore get store => AppLockStore('admin_$_email');
  String get _fingerprintKey => 'admin_${_email}_fingerprint';

  Future<AdminLockState> _read() async {
    var type = LockType.none;
    var fingerprint = false;
    try {
      final p = await SharedPreferences.getInstance();
      fingerprint = p.getBool(_fingerprintKey) ?? false;
      type = await store.loadType();
      if (type == LockType.none && fingerprint) {
        await p.setBool(_fingerprintKey, false);
        fingerprint = false;
      }
    } catch (_) {}
    return AdminLockState(loaded: true, type: type, fingerprint: fingerprint);
  }

  Future<void> _init() async {
    final s = await _read();
    if (!mounted) return;
    state = s.copyWith(locked: s.type != LockType.none);
    if (state.locked && state.fingerprint) await unlockWithFingerprint();
  }

  Future<void> reload() async {
    final s = await _read();
    if (!mounted) return;
    state = s.copyWith(locked: false);
  }

  void unlock() {
    state = state.copyWith(locked: false);
  }

  Future<bool> _authenticate(String reason) async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return false;
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> unlockWithFingerprint() async {
    final ok = await _authenticate('Unlock Airo Tech Hub');
    if (!mounted) return;
    if (ok) state = state.copyWith(locked: false);
  }

  Future<void> toggleFingerprint(bool value) async {
    final ok = await _authenticate(
      value ? 'Turn on fingerprint lock' : 'Turn off fingerprint lock',
    );
    if (!ok || !mounted) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_fingerprintKey, value);
    } catch (_) {
      return;
    }
    if (mounted) state = state.copyWith(fingerprint: value);
  }
}

final adminLockProvider =
    StateNotifierProvider<AdminLockNotifier, AdminLockState>((ref) {
  final email = ref.watch(sessionProvider.select((s) => s?.user.email)) ?? '';
  return AdminLockNotifier(email);
});
