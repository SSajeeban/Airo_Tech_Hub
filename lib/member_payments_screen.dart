import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'app_settings.dart';
import 'models/member_payment.dart';
import 'services/member_payment_service.dart';

class MemberPaymentsScreen extends StatefulWidget {
  final int memberId;

  const MemberPaymentsScreen({super.key, required this.memberId});

  @override
  State<MemberPaymentsScreen> createState() => _MemberPaymentsScreenState();
}

class _MemberPaymentsScreenState extends State<MemberPaymentsScreen> {
  late Future<List<MemberPayment>> _payments;

  String _t(String en, String ta, String si) {
    if (AppSettings.instance.isTamil) return ta;
    if (AppSettings.instance.isSinhala) return si;
    return en;
  }

  @override
  void initState() {
    super.initState();
    _payments = _load();
  }

  Future<List<MemberPayment>> _load() {
    return LocalMemberPaymentService.instance.loadPayments(
      memberId: widget.memberId,
    );
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() {
      _payments = future;
    });
    await future;
  }

  String _money(double amount) {
    return 'LKR ${NumberFormat('#,##0.00').format(amount)}';
  }

  Future<void> _confirmPayment(MemberPayment payment) async {
    if (payment.isPaid ||
        !payment.hasValidAmount ||
        payment.currency != 'LKR') {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _t(
            'Confirm Payment',
            'கட்டணத்தை உறுதிப்படுத்தவும்',
            'ගෙවීම තහවුරු කරන්න',
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(payment.title),
            Text(payment.groupName),
            const SizedBox(height: 16),
            Text(
              _money(payment.amount),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(
              _t(
                'Online payment is not connected yet.',
                'Online கட்டணம் இன்னும் இணைக்கப்படவில்லை.',
                'මාර්ගගත ගෙවීම් තවම සම්බන්ධ කර නැත.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_t('Cancel', 'ரத்து செய்', 'අවලංගු කරන්න')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_t('Continue', 'தொடரவும்', 'ඉදිරියට යන්න')),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t(
            'Payment gateway is not available yet.',
            'Payment gateway இன்னும் கிடைக்கவில்லை.',
            'ගෙවීම් සේවාව තවම ලබා ගත නොහැක.',
          ),
        ),
      ),
    );
  }

  Widget _paymentCard(MemberPayment payment) {
    final colors = Theme.of(context).colorScheme;

    final statusColor = payment.isPaid
        ? Colors.green
        : payment.isOverdue
        ? colors.error
        : Colors.orange;

    final status = payment.isPaid
        ? _t('Paid', 'செலுத்தப்பட்டது', 'ගෙවා ඇත')
        : payment.isOverdue
        ? _t('Overdue', 'காலாவதியானது', 'කල් ඉකුත් වී ඇත')
        : _t('Pending', 'நிலுவையில்', 'ගෙවීමට ඇත');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.school_outlined, color: colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        payment.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(payment.groupName),
                    ],
                  ),
                ),
                Text(
                  status,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            Text(_t('Payment Amount', 'கட்டணத் தொகை', 'ගෙවීම් මුදල')),
            const SizedBox(height: 6),
            Text(
              _money(payment.amount),
              style: TextStyle(
                color: colors.primary,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.calendar_today_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_t('Due date', 'இறுதித் தேதி', 'නියමිත දිනය')}: '
                    '${DateFormat('dd MMM yyyy').format(payment.dueDate)}',
                  ),
                ),
              ],
            ),
            if (payment.note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(payment.note),
            ],
            if (!payment.isPaid) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: payment.hasValidAmount
                      ? () => _confirmPayment(payment)
                      : null,
                  icon: const Icon(Icons.payment),
                  label: Text(
                    _t('Pay Now', 'இப்போது செலுத்தவும்', 'දැන් ගෙවන්න'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Payments', 'கட்டணங்கள்', 'ගෙවීම්')),
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: FutureBuilder<List<MemberPayment>>(
        future: _payments,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                _t(
                  'Unable to load payments',
                  'கட்டணங்களைப் பெற முடியவில்லை',
                  'ගෙවීම් ලබා ගත නොහැක',
                ),
              ),
            );
          }

          final payments = (snapshot.data ?? [])
              .where((p) => p.currency == 'LKR')
              .toList();

          final pending = payments.where((p) => !p.isPaid).toList();

          final paid = payments.where((p) => p.isPaid).toList();

          final total = pending.fold<double>(
            0,
            (sum, payment) => sum + payment.amount,
          );

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _t(
                          'Total Outstanding Amount',
                          'மொத்த நிலுவைத் தொகை',
                          'මුළු හිඟ මුදල',
                        ),
                        style: TextStyle(color: colors.onPrimary),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _money(total),
                        style: TextStyle(
                          color: colors.onPrimary,
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${pending.length} ${_t('pending payments', 'நிலுவைக் கட்டணங்கள்', 'හිඟ ගෙවීම්')}',
                        style: TextStyle(color: colors.onPrimary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  _t('Pending Payments', 'நிலுவைக் கட்டணங்கள்', 'හිඟ ගෙවීම්'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                if (pending.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          _t(
                            'No pending payments available',
                            'நிலுவைக் கட்டணங்கள் இல்லை',
                            'හිඟ ගෙවීම් නොමැත',
                          ),
                        ),
                      ),
                    ),
                  ),
                ...pending.map(_paymentCard),
                const SizedBox(height: 24),
                Text(
                  _t('Payment History', 'கட்டண வரலாறு', 'ගෙවීම් ඉතිහාසය'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                if (paid.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          _t(
                            'No completed payments',
                            'செலுத்தப்பட்ட கட்டணங்கள் இல்லை',
                            'සම්පූර්ණ කළ ගෙවීම් නොමැත',
                          ),
                        ),
                      ),
                    ),
                  ),
                ...paid.map(_paymentCard),
              ],
            ),
          );
        },
      ),
    );
  }
}
