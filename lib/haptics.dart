import 'package:vibration/vibration.dart';

class AppHaptics {
  static int level = 0;

  static void tap() {
    if (level == 1) Vibration.vibrate(duration: 20, amplitude: 60);
    if (level == 2) Vibration.vibrate(duration: 50, amplitude: 150);
    if (level == 3) Vibration.vibrate(duration: 100, amplitude: 255);
  }
}
