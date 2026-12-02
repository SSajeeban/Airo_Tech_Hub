class ChatTransliterationService {
  ChatTransliterationService._();

  static const _tamil = <String, String>{
    'vanakkam': 'வணக்கம்',
    'nan': 'நான்',
    'naan': 'நான்',
    'nee': 'நீ',
    'neenga': 'நீங்கள்',
    'eppadi': 'எப்படி',
    'irukka': 'இருக்கிறாய்',
    'irukkinga': 'இருக்கிறீர்கள்',
    'nalla': 'நல்ல',
    'nallam': 'நலம்',
    'amma': 'அம்மா',
    'appa': 'அப்பா',
    'anna': 'அண்ணா',
    'akka': 'அக்கா',
    'thambi': 'தம்பி',
    'thangachi': 'தங்கச்சி',
    'enna': 'என்ன',
    'enakku': 'எனக்கு',
    'ungalukku': 'உங்களுக்கு',
    'nandri': 'நன்றி',
    'seri': 'சரி',
    'sari': 'சரி',
    'om': 'ஓம்',
    'illai': 'இல்லை',
    'venum': 'வேணும்',
    'vendum': 'வேண்டும்',
    'vaa': 'வா',
    'po': 'போ',
    'saptiya': 'சாப்பிட்டாயா',
    'sapadu': 'சாப்பாடு',
    'nalai': 'நாளை',
    'indru': 'இன்று',
    'neram': 'நேரம்',
    'kadhal': 'காதல்',
    'anbu': 'அன்பு',
    'nanban': 'நண்பன்',
    'tamil': 'தமிழ்',
    'palli': 'பள்ளி',
    'padippu': 'படிப்பு',
    'mudiyum': 'முடியும்',
    'theriyum': 'தெரியும்',
    'puriyuthu': 'புரியுது',
    'irukku': 'இருக்கு',
    'romba': 'ரொம்ப',
    'sandhosam': 'சந்தோஷம்',
  };

  static const _sinhala = <String, String>{
    'ayubowan': 'ආයුබෝවන්',
    'kohomada': 'කොහොමද',
    'mama': 'මම',
    'oya': 'ඔයා',
    'api': 'අපි',
    'obata': 'ඔබට',
    'mata': 'මට',
    'amma': 'අම්මා',
    'thaththa': 'තාත්තා',
    'akka': 'අක්කා',
    'aiya': 'අයියා',
    'nangi': 'නංගි',
    'malli': 'මල්ලි',
    'hari': 'හරි',
    'ow': 'ඔව්',
    'naha': 'නැහැ',
    'epa': 'එපා',
    'one': 'ඕනේ',
    'hondai': 'හොඳයි',
    'bohoma': 'බොහොම',
    'sthuthi': 'ස්තුතියි',
    'istuti': 'ස්තුතියි',
    'suba': 'සුබ',
    'udasanak': 'උදෑසනක්',
    'ratriyak': 'රාත්‍රියක්',
    'ada': 'අද',
    'heta': 'හෙට',
    'yanna': 'යන්න',
    'enna': 'එන්න',
    'adarai': 'ආදරෙයි',
    'yaluwa': 'යාලුවා',
    'mokada': 'මොකද',
    'sinhalen': 'සිංහලෙන්',
    'sinhala': 'සිංහල',
  };

  static String convert(String text, String language) {
    final dictionary = switch (language) {
      'Tamil' => _tamil,
      'Sinhala' => _sinhala,
      _ => null,
    };

    if (dictionary == null) return text;

    return text.replaceAllMapped(RegExp(r'\b[A-Za-z]+\b'), (match) {
      final word = match.group(0)!;
      return dictionary[word.toLowerCase()] ?? word;
    });
  }
}
