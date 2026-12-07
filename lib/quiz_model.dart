class QuizModel {
  final String id;
  final String quizType;

  bool get isSudden => quizType == 'sudden';
  final String teacherEmail;
  final String teacherName;
  final String subject;
  final String title;
  final String description;
  final DateTime startTime;
  final DateTime endTime;
  final DateTime publishedAt;

  const QuizModel({
    required this.id,
    this.quizType = 'scheduled',
    required this.teacherEmail,
    required this.teacherName,
    required this.subject,
    required this.title,
    required this.description,
    required this.startTime,
    required this.endTime,
    required this.publishedAt,
  });

  factory QuizModel.fromJson(Map<String, dynamic> json) {
    return QuizModel(
      id: json['id'] as String,
      quizType: json['quizType'] as String? ?? 'scheduled',
      teacherEmail: json['teacherEmail'] as String,
      teacherName: json['teacherName'] as String,
      subject: json['subject'] as String,
      title: json['title'] as String,
      description: json['description'] as String? ?? '',
      startTime: DateTime.parse(json['startTime'] as String).toLocal(),
      endTime: DateTime.parse(json['endTime'] as String).toLocal(),
      publishedAt: DateTime.parse(json['publishedAt'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'quizType': quizType,
      'teacherEmail': teacherEmail,
      'teacherName': teacherName,
      'subject': subject,
      'title': title,
      'description': description,
      'startTime': startTime.toUtc().toIso8601String(),
      'endTime': endTime.toUtc().toIso8601String(),
      'publishedAt': publishedAt.toUtc().toIso8601String(),
    };
  }

  bool get isUpcoming => DateTime.now().isBefore(startTime);

  bool get isCompleted => !DateTime.now().isBefore(endTime);

  bool get isActive => !isUpcoming && !isCompleted;
}
