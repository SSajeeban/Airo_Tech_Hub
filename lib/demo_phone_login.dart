import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/demo_phone_auth_service.dart';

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

  void _sendOtp() {
    if (!DemoPhoneAuthService.enabled || _busy) return;

    final phone = DemoPhoneAuthService.normalizePhone(_phoneController.text);

    if (!DemoPhoneAuthService.isValidPhone(phone)) {
      setState(() => _error = 'invalid_phone');
      return;
    }

    if (DemoPhoneAuthService.roleFor(phone) == DemoPhoneRole.none) {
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

    if (!DemoPhoneAuthService.verifyOtp(phone, otp)) {
      setState(() => _error = 'invalid_otp');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await widget.onVerified(phone, otp);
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _t('Mobile number', 'தொலைபேசி எண்', 'දුරකථන අංකය'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phoneController,
          enabled: !_codeSent && !_busy,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          decoration: InputDecoration(
            hintText: '07XXXXXXXX',
            prefixIcon: const Icon(Icons.phone_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (_codeSent) ...[
          const SizedBox(height: 18),
          Text(
            _t('Verification code', 'சரிபார்ப்புக் குறியீடு', 'සත්‍යාපන කේතය'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _otpController,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              letterSpacing: 8,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: '------',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _t(
              'Demo OTP: 123456 (No SMS sent)',
              'சோதனை OTP: 123456 (SMS அனுப்பப்படவில்லை)',
              'පරීක්ෂණ OTP: 123456 (SMS යවා නැත)',
            ),
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_errorText(), style: TextStyle(color: colors.error)),
        ],
        const SizedBox(height: 24),
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: _busy ? null : (_codeSent ? _verifyOtp : _sendOtp),
            style: FilledButton.styleFrom(
              backgroundColor: teal,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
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
                            'VERIFY & LOGIN',
                            'சரிபார்த்து உள்நுழைக',
                            'තහවුරු කර පිවිසෙන්න',
                          )
                        : _t('SEND OTP', 'OTP அனுப்புக', 'OTP යවන්න'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ),
        if (_codeSent) ...[
          const SizedBox(height: 12),
          TextButton(
            onPressed: _remaining == 0 && !_busy ? _sendOtp : null,
            child: Text(
              _remaining > 0
                  ? '${_t('Resend OTP in', 'மீண்டும் அனுப்ப', 'නැවත යැවීමට')} '
                        '00:${_remaining.toString().padLeft(2, '0')}'
                  : _t('Resend OTP', 'OTP மீண்டும் அனுப்புக', 'OTP නැවත යවන්න'),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : _changeNumber,
            child: Text(
              _t(
                'Change phone number',
                'தொலைபேசி எண்ணை மாற்றுக',
                'දුරකථන අංකය වෙනස් කරන්න',
              ),
            ),
          ),
        ],
      ],
    );
  }
}
