import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../quiz_model.dart';

class QuizService {
  QuizService._();

  static final instance = QuizService._();

  CollectionReference<Map<String, dynamic>> get _quizzes =>
      FirebaseFirestore.instance.collection('quizzes');

  String _requireTeacherEmail() {
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email?.trim().toLowerCase();

    if (user == null || !user.emailVerified || email == null || email.isEmpty) {
      throw StateError('Verified sign-in required.');
    }

    return email;
  }

  Future<QuizModel> publishQuiz({
    required String teacherName,
    required String subject,
    required String title,
    required String description,
    required DateTime startTime,
    required DateTime endTime,
    String quizType = 'scheduled',
    int? durationMinutes,
  }) async {
    final email = _requireTeacherEmail();

    if (teacherName.trim().isEmpty ||
        subject.trim().isEmpty ||
        title.trim().isEmpty) {
      throw ArgumentError('Teacher, subject and title are required.');
    }

    if (quizType != 'scheduled' && quizType != 'sudden') {
      throw ArgumentError('Invalid quiz type.');
    }

    final now = DateTime.now();

    var effectiveStart = startTime;
    var effectiveEnd = endTime;

    if (quizType == 'sudden') {
      if (durationMinutes == null ||
          durationMinutes < 1 ||
          durationMinutes > 180) {
        throw ArgumentError('Quiz duration must be between 1 and 180 minutes.');
      }

      effectiveStart = now;
      effectiveEnd = now.add(Duration(minutes: durationMinutes));
    } else {
      if (!effectiveStart.isAfter(now)) {
        throw ArgumentError('Quiz start time must be in the future.');
      }
    }

    if (!effectiveEnd.isAfter(effectiveStart)) {
      throw ArgumentError('End time must be after start time.');
    }

    final doc = _quizzes.doc();

    final quiz = QuizModel(
      id: doc.id,
      quizType: quizType,
      teacherEmail: email,
      teacherName: teacherName.trim(),
      subject: subject.trim(),
      title: title.trim(),
      description: description.trim(),
      startTime: effectiveStart,
      endTime: effectiveEnd,
      publishedAt: now,
    );

    await doc.set(quiz.toJson());

    return quiz;
  }

  Stream<List<QuizModel>> watchTeacherQuizzes(String teacherEmail) {
    final email = teacherEmail.trim().toLowerCase();

    if (email.isEmpty) {
      return Stream.value(<QuizModel>[]);
    }

    return _quizzes.where('teacherEmail', isEqualTo: email).snapshots().map((
      snapshot,
    ) {
      final quizzes = snapshot.docs
          .map((doc) => QuizModel.fromJson(doc.data()))
          .toList();

      quizzes.sort((a, b) => a.startTime.compareTo(b.startTime));

      return quizzes;
    });
  }

  Stream<List<QuizModel>> watchMyQuizzes() {
    return watchTeacherQuizzes(_requireTeacherEmail());
  }

  Future<void> deleteQuiz(QuizModel quiz) async {
    final email = _requireTeacherEmail();

    if (quiz.teacherEmail != email) {
      throw StateError('You cannot delete another teacher quiz.');
    }

    await _quizzes.doc(quiz.id).delete();
  }
}
