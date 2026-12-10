class GroupQuizQuestion {
  final String id;
  final String prompt;
  final List<String> options;
  final int correctOptionIndex;

  const GroupQuizQuestion({
    required this.id,
    required this.prompt,
    required this.options,
    required this.correctOptionIndex,
  });

  factory GroupQuizQuestion.fromJson(Map<String, dynamic> json) {
    return GroupQuizQuestion(
      id: json['id'] as String? ?? '',
      prompt: json['prompt'] as String? ?? '',
      options: (json['options'] as List<dynamic>? ?? [])
          .map((value) => value.toString())
          .toList(),
      correctOptionIndex: json['correctOptionIndex'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'prompt': prompt,
    'options': options,
    'correctOptionIndex': correctOptionIndex,
  };
}

class GroupQuiz {
  final String id;
  final String groupId;
  final String title;
  final String description;
  final List<GroupQuizQuestion> questions;
  final DateTime createdAt;
  final DateTime updatedAt;

  const GroupQuiz({
    required this.id,
    required this.groupId,
    required this.title,
    required this.description,
    required this.questions,
    required this.createdAt,
    required this.updatedAt,
  });

  factory GroupQuiz.fromJson(Map<String, dynamic> json) {
    return GroupQuiz(
      id: json['id'] as String? ?? '',
      groupId: json['groupId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      questions: (json['questions'] as List<dynamic>? ?? [])
          .map(
            (question) =>
                GroupQuizQuestion.fromJson(question as Map<String, dynamic>),
          )
          .toList(),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'groupId': groupId,
    'title': title,
    'description': description,
    'questions': questions.map((question) => question.toJson()).toList(),
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };
}

class GroupScheduledMeeting {
  final String id;
  final String groupId;
  final String title;
  final String description;
  final DateTime scheduledAt;
  final List<String> participantEmails;
  final String meetingLink;

  const GroupScheduledMeeting({
    required this.id,
    required this.groupId,
    required this.title,
    required this.description,
    required this.scheduledAt,
    required this.participantEmails,
    required this.meetingLink,
  });

  factory GroupScheduledMeeting.fromJson(Map<String, dynamic> json) {
    return GroupScheduledMeeting(
      id: json['id'] as String? ?? '',
      groupId: json['groupId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      scheduledAt:
          DateTime.tryParse(json['scheduledAt'] as String? ?? '') ??
          DateTime.now(),
      participantEmails: (json['participantEmails'] as List<dynamic>? ?? [])
          .map((email) => email.toString())
          .toList(),
      meetingLink: json['meetingLink'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'groupId': groupId,
    'title': title,
    'description': description,
    'scheduledAt': scheduledAt.toIso8601String(),
    'participantEmails': participantEmails,
    'meetingLink': meetingLink,
  };
}

class GroupScheduledClass {
  final String id;
  final String groupId;
  final String title;
  final DateTime scheduledAt;

  const GroupScheduledClass({
    required this.id,
    required this.groupId,
    required this.title,
    required this.scheduledAt,
  });

  factory GroupScheduledClass.fromJson(Map<String, dynamic> json) {
    return GroupScheduledClass(
      id: json['id'] as String? ?? '',
      groupId: json['groupId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      scheduledAt:
          DateTime.tryParse(json['scheduledAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'groupId': groupId,
    'title': title,
    'scheduledAt': scheduledAt.toIso8601String(),
  };
}
