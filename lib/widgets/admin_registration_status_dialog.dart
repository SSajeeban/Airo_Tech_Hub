import 'package:material_ui/material_ui.dart';

import '../models/admin_registration.dart';

Future<void> showAdminRegistrationStatus({
  required BuildContext context,
  required AdminRegistration registration,
  required String language,
}) async {
  String t(String en, String ta, String si) {
    if (language == 'ta') return ta;
    if (language == 'si') return si;
    return en;
  }

  late final String title;
  late final String message;
  late final IconData icon;
  late final Color color;

  switch (registration.status) {
    case AdminRegistrationStatus.pending:
      title = t(
        'Approval Pending',
        'அனுமதி நிலுவையில் உள்ளது',
        'අනුමැතිය අපේක්ෂාවෙන්',
      );

      message = t(
        'Your registration request has been submitted successfully. Please wait for Super Admin approval.',
        'உங்கள் பதிவுக் கோரிக்கை வெற்றிகரமாகச் சமர்ப்பிக்கப்பட்டுள்ளது. பிரதான நிர்வாகியின் அனுமதிக்காகக் காத்திருக்கவும்.',
        'ඔබගේ ලියාපදිංචි ඉල්ලීම සාර්ථකව ඉදිරිපත් කර ඇත. ප්‍රධාන පරිපාලකගේ අනුමැතිය සඳහා රැඳී සිටින්න.',
      );

      icon = Icons.schedule;
      color = const Color(0xFFD97706);
      break;

    case AdminRegistrationStatus.approved:
      title = t(
        'Registration Approved',
        'பதிவு அங்கீகரிக்கப்பட்டது',
        'ලියාපදිංචිය අනුමතයි',
      );

      message = t(
        'Congratulations! Your admin registration has been approved. You can now access your admin account.',
        'வாழ்த்துகள்! உங்கள் நிர்வாகிப் பதிவு அங்கீகரிக்கப்பட்டுள்ளது. இப்போது உங்கள் நிர்வாகிக் கணக்கைப் பயன்படுத்தலாம்.',
        'සුබ පැතුම්! ඔබගේ පරිපාලක ලියාපදිංචිය අනුමත කර ඇත. දැන් ඔබගේ පරිපාලක ගිණුමට පිවිසිය හැක.',
      );

      icon = Icons.check_circle_outline;
      color = const Color(0xFF14877C);
      break;

    case AdminRegistrationStatus.rejected:
      title = t(
        'Registration Rejected',
        'பதிவு நிராகரிக்கப்பட்டது',
        'ලියාපදිංචිය ප්‍රතික්ෂේපිතයි',
      );

      message = t(
        'Your admin registration request has been rejected. Please correct your details and submit your registration again.',
        'உங்கள் நிர்வாகிப் பதிவு நிராகரிக்கப்பட்டுள்ளது. உங்கள் தகவல்களைச் சரிசெய்து மீண்டும் பதிவைச் சமர்ப்பிக்கவும்.',
        'ඔබගේ පරිපාලක ලියාපදිංචි ඉල්ලීම ප්‍රතික්ෂේප කර ඇත. තොරතුරු නිවැරදි කර නැවත ඉල්ලීම ඉදිරිපත් කරන්න.',
      );

      icon = Icons.cancel_outlined;
      color = const Color(0xFFDC2626);
      break;
  }

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final colors = Theme.of(dialogContext).colorScheme;

      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        icon: Icon(icon, color: color, size: 58),
        title: Text(title, textAlign: TextAlign.center),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                registration.fullName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(height: 1.5),
              ),
              if (registration.isRejected) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t(
                          'Rejection Reason',
                          'நிராகரிப்புக்கான காரணம்',
                          'ප්‍රතික්ෂේප කිරීමට හේතුව',
                        ),
                        style: TextStyle(
                          color: colors.onErrorContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        registration.rejectionReason ?? '',
                        style: TextStyle(
                          color: colors.onErrorContainer,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (registration.reviewedAt != null) ...[
                const SizedBox(height: 14),
                Text(
                  MaterialLocalizations.of(dialogContext)
                      .formatMediumDate(registration.reviewedAt!),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              minimumSize: const Size(140, 44),
            ),
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              registration.isApproved
                  ? t('Continue', 'தொடரவும்', 'ඉදිරියට යන්න')
                  : t('OK', 'சரி', 'හරි'),
            ),
          ),
        ],
      );
    },
  );
}
