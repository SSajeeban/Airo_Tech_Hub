import 'package:material_ui/material_ui.dart';

import '../../../../services/admin_registration_store.dart';
import '../../../../services/demo_phone_auth_service.dart';

class DemoAdminRegistrationScreen extends StatefulWidget {
  const DemoAdminRegistrationScreen({super.key, required this.language});

  final String language;

  @override
  State<DemoAdminRegistrationScreen> createState() =>
      _DemoAdminRegistrationScreenState();
}

class _DemoAdminRegistrationScreenState
    extends State<DemoAdminRegistrationScreen> {
  static const _teal = Color(0xFF14877C);

  final _formKey = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _nic = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _organization = TextEditingController();
  final _subject = TextEditingController();
  final _qualification = TextEditingController();

  bool _busy = false;
  String? _error;

  String _t(String en, String ta, String si) {
    if (widget.language == 'ta') return ta;
    if (widget.language == 'si') return si;
    return en;
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _nic,
      _phone,
      _email,
      _organization,
      _subject,
      _qualification,
    ]) {
      controller.dispose();
    }

    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await AdminRegistrationStore.instance.submit(
        fullName: _name.text,
        nicNumber: _nic.text,
        mobileNumber: _phone.text,
        email: _email.text,
        organization: _organization.text,
        subject: _subject.text,
        qualification: _qualification.text,
      );

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.check_circle_outline, color: _teal, size: 52),
          title: Text(
            _t(
              'Registration Submitted',
              'பதிவு சமர்ப்பிக்கப்பட்டது',
              'ලියාපදිංචිය ඉදිරිපත් කරන ලදී',
            ),
            textAlign: TextAlign.center,
          ),
          content: Text(
            _t(
              'Your registration request has been submitted successfully. Please wait for Super Admin approval. You will be notified once your request has been reviewed.',
              'உங்கள் பதிவுக் கோரிக்கை வெற்றிகரமாகச் சமர்ப்பிக்கப்பட்டுள்ளது. பிரதான நிர்வாகியின் அனுமதிக்காகக் காத்திருக்கவும். உங்கள் கோரிக்கை பரிசீலிக்கப்பட்டதும் அறிவிக்கப்படும்.',
              'ඔබගේ ලියාපදිංචි ඉල්ලීම සාර්ථකව ඉදිරිපත් කර ඇත. ප්‍රධාන පරිපාලකගේ අනුමැතිය සඳහා රැඳී සිටින්න. ඉල්ලීම සමාලෝචනය කළ පසු ඔබට දැනුම් දෙනු ලැබේ.',
            ),
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_t('OK', 'சரி', 'හරි')),
            ),
          ],
        ),
      );

      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error is StateError
            ? error.message.toString()
            : _t(
                'Unable to submit registration. Please try again.',
                'பதிவைச் சமர்ப்பிக்க முடியவில்லை. மீண்டும் முயற்சிக்கவும்.',
                'ලියාපදිංචිය ඉදිරිපත් කළ නොහැක. නැවත උත්සාහ කරන්න.',
              );
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboard = TextInputType.text,
    String? Function(String)? validate,
    int? maxLength,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        enabled: !_busy,
        keyboardType: keyboard,
        textInputAction: TextInputAction.next,
        maxLength: maxLength,
        decoration: InputDecoration(
          labelText: '$label *',
          prefixIcon: Icon(icon, color: _teal, size: 21),
          counterText: '',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        validator: (value) {
          final text = value?.trim() ?? '';

          if (text.isEmpty) {
            return _t(
              'This field is required',
              'இந்தத் தகவல் அவசியம்',
              'මෙම තොරතුර අවශ්‍යයි',
            );
          }

          return validate?.call(text);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!DemoPhoneAuthService.enabled) {
      return const Scaffold(
        body: Center(child: Text('Demo registration is disabled.')),
      );
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _t('Admin Registration', 'நிர்வாகி பதிவு', 'පරිපාලක ලියාපදිංචිය'),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Image.asset(
                        theme.brightness == Brightness.dark
                            ? 'assets/images/logo_dark.png'
                            : 'assets/images/logo.png',
                        height: 75,
                      ),

                      const SizedBox(height: 20),

                      Text(
                        _t(
                          'Create your admin account',
                          'உங்கள் நிர்வாகிக் கணக்கை உருவாக்கவும்',
                          'ඔබගේ පරිපාලක ගිණුම සාදන්න',
                        ),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        _t(
                          'Super Admin approval is required.',
                          'பிரதான நிர்வாகியின் அனுமதி அவசியம்.',
                          'ප්‍රධාන පරිපාලකගේ අනුමැතිය අවශ්‍යයි.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        _t(
                          'Demo only. Use sample personal details.',
                          'சோதனைக்காக மாதிரித் தகவல்களை மட்டும் பயன்படுத்தவும்.',
                          'පරීක්ෂණ සඳහා ආදර්ශ තොරතුරු පමණක් භාවිතා කරන්න.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 24),

                      _field(
                        controller: _name,
                        label: _t('Full Name', 'முழுப் பெயர்', 'සම්පූර්ණ නම'),
                        icon: Icons.person_outline,
                        maxLength: 100,
                      ),

                      _field(
                        controller: _nic,
                        label: _t(
                          'NIC Number',
                          'தேசிய அடையாள அட்டை எண்',
                          'ජාතික හැඳුනුම්පත් අංකය',
                        ),
                        icon: Icons.badge_outlined,
                        maxLength: 12,
                        validate: (value) =>
                            AdminRegistrationStore.isValidNic(value)
                            ? null
                            : _t(
                                'Enter a valid NIC number',
                                'சரியான அடையாள அட்டை எண்ணை உள்ளிடவும்',
                                'වලංගු හැඳුනුම්පත් අංකයක් ඇතුළත් කරන්න',
                              ),
                      ),

                      _field(
                        controller: _phone,
                        label: _t(
                          'Mobile Number',
                          'தொலைபேசி எண்',
                          'ජංගම දුරකථන අංකය',
                        ),
                        icon: Icons.phone_outlined,
                        keyboard: TextInputType.phone,
                        maxLength: 13,
                        validate: (value) =>
                            DemoPhoneAuthService.isValidPhone(value)
                            ? null
                            : _t(
                                'Enter a valid mobile number',
                                'சரியான தொலைபேசி எண்ணை உள்ளிடவும்',
                                'වලංගු දුරකථන අංකයක් ඇතුළත් කරන්න',
                              ),
                      ),

                      _field(
                        controller: _email,
                        label: _t(
                          'Email Address',
                          'மின்னஞ்சல் முகவரி',
                          'විද්‍යුත් තැපැල් ලිපිනය',
                        ),
                        icon: Icons.email_outlined,
                        keyboard: TextInputType.emailAddress,
                        maxLength: 150,
                        validate: (value) =>
                            AdminRegistrationStore.isValidEmail(value)
                            ? null
                            : _t(
                                'Enter a valid email address',
                                'சரியான மின்னஞ்சலை உள்ளிடவும்',
                                'වලංගු විද්‍යුත් තැපැල් ලිපිනයක් ඇතුළත් කරන්න',
                              ),
                      ),

                      _field(
                        controller: _organization,
                        label: _t(
                          'Organization / Institute',
                          'நிறுவனம் / கல்வி நிலையம்',
                          'ආයතනය',
                        ),
                        icon: Icons.business_outlined,
                        maxLength: 150,
                      ),

                      _field(
                        controller: _subject,
                        label: _t('Subject', 'பாடம்', 'විෂය'),
                        icon: Icons.menu_book_outlined,
                        maxLength: 100,
                      ),

                      _field(
                        controller: _qualification,
                        label: _t(
                          'Qualification',
                          'கல்வித் தகைமை',
                          'සුදුසුකම්',
                        ),
                        icon: Icons.school_outlined,
                        maxLength: 200,
                      ),

                      if (_error != null) ...[
                        Text(_error!, style: TextStyle(color: colors.error)),
                        const SizedBox(height: 12),
                      ],

                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: _teal,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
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
                                _t(
                                  'Submit Registration Request',
                                  'பதிவுக் கோரிக்கையைச் சமர்ப்பிக்கவும்',
                                  'ලියාපදිංචි ඉල්ලීම ඉදිරිපත් කරන්න',
                                ),
                                textAlign: TextAlign.center,
                              ),
                      ),

                      const SizedBox(height: 12),

                      TextButton(
                        onPressed: _busy ? null : () => Navigator.pop(context),
                        child: Text(
                          _t(
                            'Already have an account? Login',
                            'ஏற்கனவே கணக்கு உள்ளதா? உள்நுழையவும்',
                            'දැනටමත් ගිණුමක් තිබේද? පිවිසෙන්න',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),

                      const SizedBox(height: 16),

                      Text(
                        'AIRO TECH HUB',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 11,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
