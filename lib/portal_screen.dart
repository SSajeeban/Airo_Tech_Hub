import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'services/auth_service.dart';
import 'admin/admin_entry.dart';

class PortalScreen extends StatefulWidget {
  final Widget memberPage;

  const PortalScreen({super.key, required this.memberPage});

  @override
  State<PortalScreen> createState() => _PortalScreenState();
}

class _PortalScreenState extends State<PortalScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _nameController = TextEditingController();
  final _nicController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _obscure = true;
  bool _createMode = false;
  bool _busy = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _nameController.dispose();
    _nicController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _message(String english) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr(english))));
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      _message('Enter a valid email');
      return;
    }
    if (password.length < 6) {
      _message('Password must be at least 6 characters');
      return;
    }
    if (_createMode && _confirmController.text != password) {
      _message('Passwords do not match');
      return;
    }
    if (_createMode) {
      final name = _nameController.text.trim();
      final nic = _nicController.text.trim().toUpperCase();
      final phone = _phoneController.text.trim();
      if (name.isEmpty) {
        _message('Enter your full name');
        return;
      }
      if (!RegExp(r'^(\d{9}[VX]|\d{12})$').hasMatch(nic)) {
        _message('Enter a valid NIC number');
        return;
      }
      if (!RegExp(r'^\+?\d{9,12}$').hasMatch(phone)) {
        _message('Enter a valid phone number');
        return;
      }
      if (_busy) return;
      setState(() => _busy = true);
      try {
        await AuthService.instance.createAccount(
          email,
          password,
          name: name,
          nic: nic,
          phone: phone,
        );
        if (!mounted) return;
        _message('Account created. Verify your email, then sign in.');
        _setMode(false);
      } on AuthFailure catch (e) {
        if (mounted) _message(e.message);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final role = await AuthService.instance.signIn(email, password);
      if (!mounted) return;
      if (role == UserRole.member) {
        Navigator.of(
          context,
        ).pushReplacement(MaterialPageRoute(builder: (_) => widget.memberPage));
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const AdminEntry()),
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) _message(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    if (_busy) return;
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _message('Enter a valid email');
      return;
    }
    setState(() => _busy = true);
    try {
      await AuthService.instance.resetPassword(email);
      if (mounted) {
        _message('If this email has an account, a reset link was sent.');
      }
    } on AuthFailure catch (e) {
      if (mounted) _message(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setMode(bool create) {
    setState(() {
      _createMode = create;
      _confirmController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        const teal = Color(0xFF1B9A85);

        return Scaffold(
          backgroundColor: scheme.brightness == Brightness.dark
              ? scheme.surface
              : Colors.white,
          bottomNavigationBar: SafeArea(
            top: false,
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Center(
                  child: Text(
                    '© ${DateTime.now().year} Airo Techhub',
                    key: const ValueKey('portal-footer'),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 40, 14, 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Image.asset(
                                  isDark
                                      ? 'assets/images/logo_dark.png'
                                      : 'assets/images/logo.png',
                                  width: 194,
                                  height: 42,
                                  fit: BoxFit.contain,
                                  alignment: Alignment.centerLeft,
                                ),
                              ),
                            ),
                            OutlinedButton(
                              onPressed: AppSettings.instance.toggleLanguage,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: scheme.onSurface,
                                minimumSize: const Size(52, 40),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                AppSettings.instance.languageLabel,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 32),
                        Text(
                          tr(_createMode ? 'Create account' : 'Welcome back'),
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 28,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr(
                            _createMode
                                ? 'Create your student account'
                                : 'Sign in to continue to your portal',
                          ),
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 17,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 26),
                        TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: tr('Email'),
                            prefixIcon: const Icon(Icons.email_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _passwordController,
                          obscureText: _obscure,
                          textInputAction: _createMode
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onSubmitted: (_) {
                            if (!_createMode) _submit();
                          },
                          decoration: InputDecoration(
                            labelText: tr('Password'),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        if (_createMode) ...[
                          const SizedBox(height: 14),
                          TextField(
                            controller: _confirmController,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: tr('Confirm password'),
                              prefixIcon: const Icon(Icons.lock_outline),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _nameController,
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.words,
                            decoration: InputDecoration(
                              labelText: tr('Full name'),
                              prefixIcon: const Icon(Icons.person_outline),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _nicController,
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              labelText: tr('NIC number'),
                              prefixIcon: const Icon(Icons.badge_outlined),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: tr('Phone number'),
                              prefixIcon: const Icon(Icons.phone_outlined),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ],
                        if (!_createMode)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _forgotPassword,
                              child: Text(tr('Forgot password?')),
                            ),
                          )
                        else
                          const SizedBox(height: 8),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 56,
                          child: FilledButton(
                            onPressed: _submit,
                            style: FilledButton.styleFrom(
                              backgroundColor: teal,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(
                              tr(_createMode ? 'CREATE ACCOUNT' : 'SIGN IN'),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              tr(
                                _createMode
                                    ? 'Already have an account?'
                                    : 'New here?',
                              ),
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                            TextButton(
                              onPressed: () => _setMode(!_createMode),
                              child: Text(
                                tr(
                                  _createMode
                                      ? 'Back to sign in'
                                      : 'Create account',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
