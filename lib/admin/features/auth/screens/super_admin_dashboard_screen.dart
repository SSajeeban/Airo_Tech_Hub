import 'package:material_ui/material_ui.dart';

import '../../../../models/admin_registration.dart';
import '../../../../services/admin_registration_store.dart';
import '../../../../services/demo_phone_auth_service.dart';

class SuperAdminDashboardScreen extends StatefulWidget {
  const SuperAdminDashboardScreen({
    super.key,
    required this.language,
    required this.phone,
    required this.otp,
  });

  final String language;
  final String phone;
  final String otp;

  @override
  State<SuperAdminDashboardScreen> createState() =>
      _SuperAdminDashboardScreenState();
}

class _SuperAdminDashboardScreenState extends State<SuperAdminDashboardScreen> {
  static const _teal = Color(0xFF14877C);

  final _store = AdminRegistrationStore.instance;

  AdminRegistrationStatus? _filter = AdminRegistrationStatus.pending;

  bool _loading = true;
  String? _error;

  bool get _authorized =>
      DemoPhoneAuthService.enabled &&
      DemoPhoneAuthService.verifyOtp(widget.phone, widget.otp) &&
      DemoPhoneAuthService.roleFor(widget.phone) == DemoPhoneRole.superAdmin;

  String _t(String en, String ta, String si) {
    if (widget.language == 'ta') return ta;
    if (widget.language == 'si') return si;
    return en;
  }

  @override
  void initState() {
    super.initState();

    if (_authorized) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      await _store.initialize();

      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = _t(
          'Unable to load requests.',
          'கோரிக்கைகளைப் பெற முடியவில்லை.',
          'ඉල්ලීම් ලබාගත නොහැක.',
        );
      });
    }
  }

  String _statusText(AdminRegistrationStatus status) {
    switch (status) {
      case AdminRegistrationStatus.pending:
        return _t('Pending', 'நிலுவையில்', 'පොරොත්තුවෙන්');
      case AdminRegistrationStatus.approved:
        return _t('Approved', 'அங்கீகரிக்கப்பட்டது', 'අනුමතයි');
      case AdminRegistrationStatus.rejected:
        return _t('Rejected', 'நிராகரிக்கப்பட்டது', 'ප්‍රතික්ෂේපිතයි');
    }
  }

  Color _statusColor(AdminRegistrationStatus status) {
    switch (status) {
      case AdminRegistrationStatus.pending:
        return const Color(0xFFD97706);
      case AdminRegistrationStatus.approved:
        return _teal;
      case AdminRegistrationStatus.rejected:
        return const Color(0xFFDC2626);
    }
  }

  String _maskNic(String value) {
    if (value.length <= 4) return '****';

    return '${List.filled(value.length - 4, '*').join()}'
        '${value.substring(value.length - 4)}';
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _approve(AdminRegistration item) async {
    if (!_authorized || _store.isSaving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _t(
            'Approve Registration',
            'பதிவை அங்கீகரிக்கவும்',
            'ලියාපදිංචිය අනුමත කරන්න',
          ),
        ),
        content: Text(
          _t(
            'Approve the registration of ${item.fullName}?',
            '${item.fullName} அவர்களின் பதிவை அங்கீகரிக்கவா?',
            '${item.fullName} ගේ ලියාපදිංචිය අනුමත කරන්නද?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_t('Cancel', 'ரத்து', 'අවලංගු')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_t('Approve', 'அங்கீகரி', 'අනුමත කරන්න')),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true || !_authorized) return;

    try {
      await _store.approve(item.id, phone: widget.phone, otp: widget.otp);

      _message(
        _t(
          'Registration approved successfully.',
          'பதிவு வெற்றிகரமாக அங்கீகரிக்கப்பட்டது.',
          'ලියාපදිංචිය සාර්ථකව අනුමත කරන ලදී.',
        ),
      );
    } catch (_) {
      _message(
        _t(
          'Unable to approve registration.',
          'பதிவை அங்கீகரிக்க முடியவில்லை.',
          'ලියාපදිංචිය අනුමත කළ නොහැක.',
        ),
      );
    }
  }

  Future<void> _reject(AdminRegistration item) async {
    if (!_authorized || _store.isSaving) return;

    final formKey = GlobalKey<FormState>();
    String reason = '';

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _t(
            'Reject Registration',
            'பதிவை நிராகரிக்கவும்',
            'ලියාපදිංචිය ප්‍රතික්ෂේප කරන්න',
          ),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            maxLines: 4,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: _t(
                'Rejection Reason',
                'நிராகரிப்புக்கான காரணம்',
                'ප්‍රතික්ෂේප කිරීමට හේතුව',
              ),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => reason = value.trim(),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return _t(
                  'Reason is required.',
                  'காரணம் அவசியம்.',
                  'හේතුව අවශ්‍යයි.',
                );
              }

              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_t('Cancel', 'ரத்து', 'අවලංගු')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, reason);
              }
            },
            child: Text(_t('Reject', 'நிராகரி', 'ප්‍රතික්ෂේප කරන්න')),
          ),
        ],
      ),
    );

    if (!mounted || result == null || result.isEmpty || !_authorized) {
      return;
    }

    try {
      await _store.reject(
        item.id,
        result,
        phone: widget.phone,
        otp: widget.otp,
      );

      _message(
        _t(
          'Registration rejected.',
          'பதிவு நிராகரிக்கப்பட்டது.',
          'ලියාපදිංචිය ප්‍රතික්ෂේප කරන ලදී.',
        ),
      );
    } catch (_) {
      _message(
        _t(
          'Unable to reject registration.',
          'பதிவை நிராகரிக்க முடியவில்லை.',
          'ලියාපදිංචිය ප්‍රතික්ෂේප කළ නොහැක.',
        ),
      );
    }
  }

  Widget _summary(AdminRegistrationStatus status, int count, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    final color = _statusColor(status);

    return Expanded(
      child: Card(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: _filter == status ? color : colors.outlineVariant,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _filter = status),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
            child: Column(
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(height: 8),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _statusText(status),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _detail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: value),
          ],
        ),
        style: const TextStyle(fontSize: 13),
      ),
    );
  }

  Widget _requestCard(AdminRegistration item) {
    final colors = Theme.of(context).colorScheme;
    final statusColor = _statusColor(item.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 23,
                  backgroundColor: _teal.withValues(alpha: 0.12),
                  child: const Icon(Icons.person_outline, color: _teal),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.fullName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        item.subject,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _statusText(item.status),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 28),

            _detail(_t('Mobile', 'தொலைபேசி', 'දුරකථනය'), item.mobileNumber),
            _detail('NIC', _maskNic(item.nicNumber)),
            _detail(_t('Email', 'மின்னஞ்சல்', 'විද්‍යුත් තැපෑල'), item.email),
            _detail(_t('Institute', 'நிறுவனம்', 'ආයතනය'), item.organization),
            _detail(
              _t('Qualification', 'தகைமை', 'සුදුසුකම්'),
              item.qualification,
            ),
            _detail(
              _t('Submitted', 'சமர்ப்பித்த நாள்', 'ඉදිරිපත් කළ දිනය'),
              MaterialLocalizations.of(context)
                  .formatMediumDate(item.submittedAt),
            ),

            if (item.reviewedAt != null)
              _detail(
                _t('Reviewed', 'பரிசீலித்த நாள்', 'සමාලෝචිත දිනය'),
                MaterialLocalizations.of(context)
                    .formatMediumDate(item.reviewedAt!),
              ),

            if (item.isRejected) ...[
              const SizedBox(height: 8),
              Text(
                _t(
                  'Rejection Reason',
                  'நிராகரிப்புக்கான காரணம்',
                  'ප්‍රතික්ෂේප කිරීමට හේතුව',
                ),
                style: TextStyle(
                  color: colors.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              Text(item.rejectionReason ?? ''),
            ],

            if (item.isPending) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _store.isSaving ? null : () => _approve(item),
                      style: FilledButton.styleFrom(
                        backgroundColor: _teal,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        _t('Approve', 'அங்கீகரி', 'අනුමත කරන්න'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _store.isSaving ? null : () => _reject(item),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.error,
                        side: BorderSide(color: colors.error),
                      ),
                      child: Text(
                        _t('Reject', 'நிராகரி', 'ප්‍රතික්ෂේප කරන්න'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_authorized) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Access denied.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _teal,
        foregroundColor: Colors.white,
        title: Text(_t('Super Admin', 'பிரதான நிர்வாகி', 'ප්‍රධාන පරිපාලක')),
        actions: [
          IconButton(
            tooltip: _t('Logout', 'வெளியேறு', 'පිටවන්න'),
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _store,
          builder: (context, _) {
            if (_loading) {
              return const Center(child: CircularProgressIndicator());
            }

            if (_error != null) {
              return Center(child: Text(_error!));
            }

            final items = _store.requests
                .where((item) => _filter == null || item.status == _filter)
                .toList();

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 850),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      _t(
                        'Registration Management',
                        'பதிவு முகாமைத்துவம்',
                        'ලියාපදිංචි කළමනාකරණය',
                      ),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Local demo workspace',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _summary(
                          AdminRegistrationStatus.pending,
                          _store.pending.length,
                          Icons.schedule,
                        ),
                        _summary(
                          AdminRegistrationStatus.approved,
                          _store.approved.length,
                          Icons.check_circle_outline,
                        ),
                        _summary(
                          AdminRegistrationStatus.rejected,
                          _store.rejected.length,
                          Icons.cancel_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(_t('All', 'அனைத்தும்', 'සියල්ල')),
                          selected: _filter == null,
                          onSelected: (_) => setState(() => _filter = null),
                        ),
                        for (final status in AdminRegistrationStatus.values)
                          ChoiceChip(
                            label: Text(_statusText(status)),
                            selected: _filter == status,
                            onSelected: (_) => setState(() => _filter = status),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.inbox_outlined,
                              size: 52,
                              color: _teal,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _t(
                                'No registration requests.',
                                'பதிவுக் கோரிக்கைகள் இல்லை.',
                                'ලියාපදිංචි ඉල්ලීම් නොමැත.',
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else
                      for (final item in items) _requestCard(item),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
