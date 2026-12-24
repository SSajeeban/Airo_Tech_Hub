import '../../../core/localization/admin_localizations.dart';

String reminderUiText(String language, String key) {
  final labels = <String, List<String>>{
    'To': ['To', 'பெறுநர்', 'ලබන්නා'],
    'Reminder type': ['Reminder type', 'நினைவூட்டல் வகை', 'සිහිකැඳවීමේ වර්ගය'],
    'Reminder duration': [
      'Reminder duration',
      'நினைவூட்டல் கால அளவு',
      'සිහිකැඳවීමේ කාල සීමාව',
    ],
    'Enter a valid message.': [
      'Enter a valid message.',
      'சரியான செய்தியை உள்ளிடவும்.',
      'වලංගු පණිවිඩයක් ඇතුළත් කරන්න.',
    ],
    'Could not send reminder. Try again.': [
      'Could not send reminder. Try again.',
      'நினைவூட்டலை அனுப்ப முடியவில்லை. மீண்டும் முயற்சிக்கவும்.',
      'සිහිකැඳවීම යැවිය නොහැක. නැවත උත්සාහ කරන්න.',
    ],
    'Send Reminder': [
      'Send Reminder',
      'நினைவூட்டல் அனுப்புக',
      'සිහිකැඳවීම යවන්න',
    ],
    'Manage Reminders': [
      'Manage Reminders',
      'நினைவூட்டல்களை நிர்வகிக்க',
      'සිහිකැඳවීම් කළමනාකරණය',
    ],
    'New Reminder': ['New Reminder', 'புதிய நினைவூட்டல்', 'නව සිහිකැඳවීම'],
    'Edit Reminder': [
      'Edit Reminder',
      'நினைவூட்டலைத் திருத்துக',
      'සිහිකැඳවීම සංස්කරණය',
    ],
    'Remove Reminder?': [
      'Remove Reminder?',
      'நினைவூட்டலை நீக்கவா?',
      'සිහිකැඳවීම ඉවත් කරන්නද?',
    ],
    'Payment': ['Payment', 'கட்டணம்', 'ගෙවීම්'],
    'Class': ['Class', 'வகுப்பு', 'පන්ති'],
    'Other': ['Other', 'பிற', 'වෙනත්'],
    'Payment Reminder': [
      'Payment Reminder',
      'கட்டண நினைவூட்டல்',
      'ගෙවීම් සිහිකැඳවීම',
    ],
    'Class Reminder': [
      'Class Reminder',
      'வகுப்பு நினைவூட்டல்',
      'පන්ති සිහිකැඳවීම',
    ],
    'Other Reminder': ['Other Reminder', 'பிற நினைவூட்டல்', 'වෙනත් සිහිකැඳවීම'],
    'Message': ['Message', 'செய்தி', 'පණිවිඩය'],
    'Duration': ['Duration', 'கால அளவு', 'කාල සීමාව'],
    '24 Hours': ['24 Hours', '24 மணிநேரம்', 'පැය 24'],
    'Until Admin removes it': [
      'Until Admin removes it',
      'நிர்வாகி நீக்கும் வரை',
      'පරිපාලක ඉවත් කරන තෙක්',
    ],
    'Until removed': ['Until removed', 'நீக்கும் வரை', 'ඉවත් කරන තෙක්'],
    'Expired': ['Expired', 'காலாவதியானது', 'කල් ඉකුත් වී ඇත'],
    'No reminders yet.': [
      'No reminders yet.',
      'நினைவூட்டல்கள் இல்லை.',
      'සිහිකැඳවීම් නොමැත.',
    ],
    'Cancel': ['Cancel', 'ரத்து', 'අවලංගු කරන්න'],
    'Send': ['Send', 'அனுப்புக', 'යවන්න'],
    'Save': ['Save', 'சேமிக்க', 'සුරකින්න'],
    'Edit': ['Edit', 'திருத்துக', 'සංස්කරණය'],
    'Remove': ['Remove', 'நீக்குக', 'ඉවත් කරන්න'],
    'Close': ['Close', 'மூடுக', 'වසන්න'],
    'Could not load reminders.': [
      'Could not load reminders.',
      'நினைவூட்டல்களைப் பெற முடியவில்லை.',
      'සිහිකැඳවීම් ලබාගත නොහැක.',
    ],
    'Could not remove reminder.': [
      'Could not remove reminder.',
      'நினைவூட்டலை நீக்க முடியவில்லை.',
      'සිහිකැඳවීම ඉවත් කළ නොහැක.',
    ],
    'Could not update reminder.': [
      'Could not update reminder.',
      'நினைவூட்டலைப் புதுப்பிக்க முடியவில்லை.',
      'සිහිකැඳවීම යාවත්කාලීන කළ නොහැක.',
    ],
    'This reminder will no longer appear on the member home page.': [
      'This reminder will no longer appear on the member home page.',
      'இந்த நினைவூட்டல் உறுப்பினரின் முகப்புப் பக்கத்தில் இனி தோன்றாது.',
      'මෙම සිහිකැඳවීම සාමාජිකයාගේ මුල් පිටුවේ තවදුරටත් නොපෙන්වයි.',
    ],
  };

  final values = labels[key];

  if (values == null) return key;

  return adminUiText(
    language,
    english: values[0],
    tamil: values[1],
    sinhala: values[2],
  );
}
