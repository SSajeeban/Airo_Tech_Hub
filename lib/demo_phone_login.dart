import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/auth_service.dart';
import 'services/demo_phone_auth_service.dart';
import 'services/admin_registration_store.dart';
import 'admin/features/auth/screens/demo_admin_registration_screen.dart';

class DemoPhoneLogin extends StatefulWidget {
  final String language;
  final Future<void> Function(String phone, String otp) onVerified;

  const DemoPhoneLogin({
    super.key,
    required this.language,
    required this.onVerified,
  });

  @override
  State<DemoPhoneLogin> createState() => _DemoPhoneLoginState();
}

class _DemoPhoneLoginState extends State<DemoPhoneLogin> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();

  Timer? _timer;
  String? _verifiedPhone;
  String? _error;
  int _remaining = 0;
  bool _busy = false;
  String? _verificationId;

  bool _isFirebasePhone(String raw) {
    final d = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return d.startsWith('077100') || d.startsWith('077300');
  }

  bool get _codeSent => _verifiedPhone != null;

  String _t(String en, String ta, String si) {
    if (widget.language == 'ta') return ta;
    if (widget.language == 'si') return si;
    return en;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (!DemoPhoneAuthService.enabled || _busy) return;

    final phone = DemoPhoneAuthService.normalizePhone(_phoneController.text);

    if (!DemoPhoneAuthService.isValidPhone(phone)) {
      setState(() => _error = 'invalid_phone');
      return;
    }

    if (_isFirebasePhone(phone)) {
      setState(() => _busy = true);
      try {
        const id = 'test';
        if (!mounted) return;
        _timer?.cancel();
        setState(() {
          _verificationId = id;
          _verifiedPhone = phone;
          _remaining = 60;
          _error = null;
          _otpController.clear();
        });
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (!mounted) {
            timer.cancel();
            return;
          }
          setState(() {
            if (_remaining > 0) _remaining--;
          });
          if (_remaining == 0) timer.cancel();
        });
      } catch (e) {
        if (mounted) setState(() => _error = 'login_failed');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    final store = AdminRegistrationStore.instance;

    setState(() => _busy = true);

    try {
      await store.initialize();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'login_failed';
        });
      }
      return;
    }

    if (!mounted) return;

    setState(() => _busy = false);

    if (DemoPhoneAuthService.roleFor(phone) == DemoPhoneRole.none &&
        store.findByPhone(phone) == null) {
      setState(() => _error = 'not_registered');
      return;
    }

    _timer?.cancel();

    setState(() {
      _verifiedPhone = phone;
      _remaining = 60;
      _error = null;
      _otpController.clear();
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      setState(() {
        if (_remaining > 0) _remaining--;
      });

      if (_remaining == 0) timer.cancel();
    });
  }

  Future<void> _verifyOtp() async {
    if (_busy || _verifiedPhone == null) return;

    final phone = _verifiedPhone!;
    final otp = _otpController.text.trim();

    final fbId = _verificationId;
    if (fbId != null) {
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        await AuthService.instance.signInWithTestPhone(phone, otp);
        await widget.onVerified(phone, otp);
      } on AuthFailure catch (e) {
        if (mounted) {
          setState(() => _error = e.message.contains('Incorrect code') ? 'invalid_otp' : 'login_failed');
        }
      } catch (e) {
        if (mounted) setState(() => _error = 'login_failed');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    final registration = AdminRegistrationStore.instance.findByPhone(phone);

    final validRegistrationOtp =
        DemoPhoneAuthService.enabled &&
        registration != null &&
        otp == DemoPhoneAuthService.demoOtp;

    if (!DemoPhoneAuthService.verifyOtp(phone, otp) && !validRegistrationOtp) {
      setState(() => _error = 'invalid_otp');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await widget.onVerified(phone, otp);

      if (mounted &&
          DemoPhoneAuthService.roleFor(phone) != DemoPhoneRole.member) {
        _changeNumber();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'login_failed');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _changeNumber() {
    _timer?.cancel();

    setState(() {
      _verifiedPhone = null;
      _verificationId = null;
      _remaining = 0;
      _error = null;
      _otpController.clear();
    });
  }

  String _errorText() {
    switch (_error) {
      case 'invalid_phone':
        return _t(
          'Enter a valid mobile number',
          'சரியான தொலைபேசி எண்ணை உள்ளிடவும்',
          'වලංගු දුරකථන අංකයක් ඇතුළත් කරන්න',
        );
      case 'not_registered':
        return _t(
          'This number is not registered',
          'இந்த எண் பதிவு செய்யப்படவில்லை',
          'මෙම අංකය ලියාපදිංචි කර නොමැත',
        );
      case 'invalid_otp':
        return _t(
          'Incorrect OTP. Try again.',
          'தவறான OTP. மீண்டும் முயற்சிக்கவும்.',
          'වැරදි OTP අංකයකි. නැවත උත්සාහ කරන්න.',
        );
      default:
        return _t(
          'Login failed. Try again.',
          'உள்நுழைய முடியவில்லை. மீண்டும் முயற்சிக்கவும்.',
          'පිවිසීම අසාර්ථකයි. නැවත උත්සාහ කරන්න.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!DemoPhoneAuthService.enabled) {
      return const SizedBox.shrink();
    }

    const teal = Color(0xFF14877C);
    final colors = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_codeSent && !_busy,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _codeSent && !_busy) {
          _changeNumber();
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_codeSent)
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: _t(
                  'Back',
                  '\u0BAA\u0BBF\u0BA9\u0BCD',
                  '\u0D86\u0DB4\u0DC3\u0DD4',
                ),
                onPressed: _busy ? null : _changeNumber,
                icon: const Icon(Icons.arrow_back_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: teal.withValues(alpha: 0.12),
                  foregroundColor: teal,
                ),
              ),
            ),

          Text(
            _codeSent
                ? _t(
                    'Verify OTP',
                    '\u0B93\u0B9F\u0BBF\u0BAA\u0BBF \u0B9A\u0BB0\u0BBF\u0BAA\u0BBE\u0BB0\u0BCD\u0BAA\u0BCD\u0BAA\u0BC1',
                    'OTP \u0DAD\u0DC4\u0DC0\u0DD4\u0DBB\u0DD4 \u0D9A\u0DD2\u0DBB\u0DD3\u0DB8',
                  )
                : _t(
                    'Welcome Back',
                    '\u0BA8\u0BB2\u0BCD\u0BB5\u0BB0\u0BB5\u0BC1',
                    '\u0DC3\u0DCF\u0DAF\u0DBB\u0DBA\u0DD9\u0DB1\u0DCA \u0DB4\u0DD2\u0DC5\u0DD2\u0D9C\u0DB1\u0DD2\u0DB8\u0DD4',
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 8),

          if (_codeSent)
            Text(
              _verifiedPhone ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),

          const SizedBox(height: 14),

          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: _codeSent
                  ? 4
                  : ((MediaQuery.sizeOf(context).width - 348) / 2)
                        .clamp(4.0, 36.0)
                        .toDouble(),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_codeSent) ...[
                  Text(
                    _t(
                      'Mobile number',
                      '\u0BA4\u0BCA\u0BB2\u0BC8\u0BAA\u0BC7\u0B9A\u0BBF \u0B8E\u0BA3\u0BCD',
                      '\u0DAF\u0DD4\u0DBB\u0D9A\u0DAE\u0DB1 \u0D85\u0D82\u0D9A\u0DBA',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _phoneController,
                    enabled: !_busy,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _sendOtp(),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    style: const TextStyle(fontSize: 16),
                    decoration: InputDecoration(
                      hintText: '07XXXXXXXX',
                      prefixIcon: const Icon(Icons.phone_outlined, color: teal),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ] else ...[
                  Text(
                    _t(
                      'Verification code',
                      '\u0B9A\u0BB0\u0BBF\u0BAA\u0BBE\u0BB0\u0BCD\u0BAA\u0BCD\u0BAA\u0BC1\u0B95\u0BCD \u0B95\u0BC1\u0BB1\u0BBF\u0BAF\u0BC0\u0B9F\u0BC1',
                      '\u0DC3\u0DAD\u0DCA\u0DBA\u0DCF\u0DB4\u0DB1 \u0D9A\u0DDA\u0DAD\u0DBA',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),

                  Stack(
                    alignment: Alignment.center,
                    children: [
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _otpController,
                        builder: (context, value, child) {
                          return Row(
                            children: [
                              for (int i = 0; i < 6; i++) ...[
                                if (i > 0) const SizedBox(width: 5),
                                Expanded(
                                  child: Container(
                                    height: 42,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: colors.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(
                                        color: i == value.text.length
                                            ? teal
                                            : teal.withValues(alpha: 0.25),
                                      ),
                                    ),
                                    child: Text(
                                      i < value.text.length
                                          ? value.text[i]
                                          : '-',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      Positioned.fill(
                        child: Opacity(
                          opacity: 0,
                          child: TextField(
                            controller: _otpController,
                            autofocus: true,
                            enabled: !_busy,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _verifyOtp(),
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              counterText: '',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Text(
                    _t(
                      'Demo OTP: 123456 (No SMS sent)',
                      '\u0B9A\u0BCB\u0BA4\u0BA9\u0BC8 OTP: 123456 (SMS \u0B87\u0BB2\u0BCD\u0BB2\u0BC8)',
                      '\u0DB4\u0DBB\u0DD3\u0D9A\u0DCA\u0DC2\u0DAB OTP: 123456 (SMS \u0DB1\u0DD0\u0DAD)',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],

                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorText(),
                    style: TextStyle(
                      color: colors.error,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                FilledButton(
                  onPressed: _busy ? null : (_codeSent ? _verifyOtp : _sendOtp),
                  style: FilledButton.styleFrom(
                    backgroundColor: teal,
                    foregroundColor: Colors.white,
                    minimumSize: Size(0, _codeSent ? 44 : 40),
                    padding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: _codeSent ? 14 : 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _codeSent
                              ? _t(
                                  'Verify & Login',
                                  '\u0B9A\u0BB0\u0BBF\u0BAA\u0BBE\u0BB0\u0BCD\u0BA4\u0BCD\u0BA4\u0BC1 \u0B89\u0BB3\u0BCD\u0BA8\u0BC1\u0BB4\u0BC8\u0B95',
                                  '\u0DAD\u0DC4\u0DC0\u0DD4\u0DBB\u0DD4 \u0D9A\u0DBB \u0DB4\u0DD2\u0DC0\u0DD2\u0DC3\u0DD9\u0DB1\u0DCA\u0DB1',
                                )
                              : _t(
                                  'Send OTP',
                                  'OTP \u0B85\u0BA9\u0BC1\u0BAA\u0BCD\u0BAA\u0BC1\u0B95',
                                  'OTP \u0DBA\u0DC0\u0DB1\u0DCA\u0DB1',
                                ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),

                if (!_codeSent) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _t(
                          "Don't have an account?",
                          'கணக்கு இல்லையா?',
                          'ගිණුමක් නැද්ද?',
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () {
                                FocusScope.of(context).unfocus();

                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DemoAdminRegistrationScreen(
                                      language: widget.language,
                                    ),
                                  ),
                                );
                              },
                        style: TextButton.styleFrom(
                          foregroundColor: teal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 4,
                          ),
                        ),
                        child: Text(
                          _t(
                            'Register as Admin',
                            'நிர்வாகியாகப் பதிவு செய்யவும்',
                            'පරිපාලකයෙකු ලෙස ලියාපදිංචි වන්න',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                if (_codeSent) ...[
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _remaining == 0 && !_busy ? _sendOtp : null,
                    child: Text(
                      _remaining > 0
                          ? '${_t('Resend OTP in', '\u0BAE\u0BC0\u0BA3\u0BCD\u0B9F\u0BC1\u0BAE\u0BCD \u0B85\u0BA9\u0BC1\u0BAA\u0BCD\u0BAA', '\u0DB1\u0DD0\u0DC0\u0DAD \u0DBA\u0DD0\u0DC0\u0DD3\u0DB8\u0DA7')} 00:${_remaining.toString().padLeft(2, '0')}'
                          : _t(
                              'Resend OTP',
                              'OTP \u0BAE\u0BC0\u0BA3\u0BCD\u0B9F\u0BC1\u0BAE\u0BCD \u0B85\u0BA9\u0BC1\u0BAA\u0BCD\u0BAA\u0BC1\u0B95',
                              'OTP \u0DB1\u0DD0\u0DC0\u0DAD \u0DBA\u0DC0\u0DB1\u0DCA\u0DB1',
                            ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, height: 1.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
