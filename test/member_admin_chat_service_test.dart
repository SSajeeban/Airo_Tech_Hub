import 'package:flutter_test/flutter_test.dart';
import 'package:invetory_system/services/accepted_service.dart';
import 'package:invetory_system/services/chat_service.dart';

void main() {
  test('chat services remain safe before Firebase initialization', () async {
    expect(await loadAcceptedTeachers(), isEmpty);
    expect(await loadMyStudents(), isEmpty);
    expect(await watchChat('teacher@example.com').first, isEmpty);
  });
}