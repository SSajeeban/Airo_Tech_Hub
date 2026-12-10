enum NotificationCategory { chat, notice, meeting, quiz }

enum NotificationEvent {
  chatMessage,
  noticePublished,
  meetingScheduled,
  meetingUpdated,
  meetingCancelled,
  meetingReminder,
  quizPublished,
  quizReminder,
}

enum NotificationPriority { normal, important, urgent }

class AppNotification {
  final String id;
  final String recipientId;
  final String sourceId;
  final NotificationCategory category;
  final NotificationEvent event;
  final NotificationPriority priority;

  final String title;
  final String message;
  final String? senderName;
  final String? senderImageUrl;
  final String? targetId;

  final DateTime createdAt;
  final DateTime? readAt;

  const AppNotification({
    required this.id,
    required this.recipientId,
    required this.sourceId,
    required this.category,
    required this.event,
    required this.title,
    required this.message,
    required this.createdAt,
    this.priority = NotificationPriority.normal,
    this.senderName,
    this.senderImageUrl,
    this.targetId,
    this.readAt,
  });

  bool get isRead => readAt != null;

  bool get isUnread => readAt == null;

  bool get isImportant =>
      priority == NotificationPriority.important ||
      priority == NotificationPriority.urgent;

  AppNotification markAsRead(DateTime time) {
    if (isRead) return this;

    return AppNotification(
      id: id,
      recipientId: recipientId,
      sourceId: sourceId,
      category: category,
      event: event,
      priority: priority,
      title: title,
      message: message,
      senderName: senderName,
      senderImageUrl: senderImageUrl,
      targetId: targetId,
      createdAt: createdAt,
      readAt: time,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'recipientId': recipientId,
    'sourceId': sourceId,
    'category': category.name,
    'event': event.name,
    'priority': priority.name,
    'title': title,
    'message': message,
    'senderName': senderName,
    'senderImageUrl': senderImageUrl,
    'targetId': targetId,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'readAt': readAt?.toUtc().toIso8601String(),
  };

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      recipientId: json['recipientId'] as String,
      sourceId: json['sourceId'] as String,
      category: NotificationCategory.values.byName(json['category'] as String),
      event: NotificationEvent.values.byName(json['event'] as String),
      priority: NotificationPriority.values.byName(
        json['priority'] as String? ?? 'normal',
      ),
      title: json['title'] as String,
      message: json['message'] as String,
      senderName: json['senderName'] as String?,
      senderImageUrl: json['senderImageUrl'] as String?,
      targetId: json['targetId'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      readAt: json['readAt'] == null
          ? null
          : DateTime.parse(json['readAt'] as String).toLocal(),
    );
  }
}
