import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/accepted_service.dart';
import 'services/chat_service.dart';

class UnreadChat {
  final String email;
  final String name;
  final String text;
  final DateTime sentAt;

  final String? messageId;

  const UnreadChat(
    this.email,
    this.name,
    this.text,
    this.sentAt, {
    this.messageId,
  });
}

/// Shared chat state for the bells and the chat lists.
class ChatHub extends ChangeNotifier {
  ChatHub._();
  static final ChatHub instance = ChatHub._();

  final Map<String, String> _names = {};
  final Map<String, List<FbChatMessage>> _chats = {};
  final Map<String, StreamSubscription<List<FbChatMessage>>> _subs = {};
  SharedPreferences? _prefs;
  String _user = '';
  int _users = 0;
  String? _open;

  /// Chat the user picked in the bell and that still has to be opened.
  String? pending;

  String get _me {
    if (Firebase.apps.isEmpty) return '';
    return FirebaseAuth.instance.currentUser?.email?.toLowerCase() ?? '';
  }

  String _key(String other) => 'chat_read_${_me}_$other';

  Future<void> attach(bool teacher) async {
    _users++;
    if (_user != _me) {
      _reset();
      _user = _me;
    }

    try {
      _prefs = await SharedPreferences.getInstance();
      if (_user.isEmpty) {
        notifyListeners();
        return;
      }
      final people = <String, String>{};
      if (teacher) {
        for (final s in await loadMyStudents()) {
          people[s.email.toLowerCase()] = s.name;
        }
      } else {
        for (final g in await loadAcceptedTeachers()) {
          people[g.teacherEmail.toLowerCase()] = g.teacher;
        }
      }
      if (_users == 0) return;
      _names.addAll(people);
      for (final email in people.keys) {
        _subs.putIfAbsent(
          email,
          () => watchChat(email).listen((list) {
            _chats[email] = list;
            if (_open == email) _markRead(email);
            notifyListeners();
          }, onError: (Object e) => debugPrint('Chat bell: $e')),
        );
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Chat bell: $e');
    }
  }

  void detach() {
    _users--;
    if (_users <= 0) {
      _users = 0;
      _reset();
    }
  }

  void _reset() {
    for (final s in _subs.values) {
      s.cancel();
    }
    _subs.clear();
    _chats.clear();
    _names.clear();
    _user = '';
    _open = null;
    pending = null;
  }

  List<UnreadChat> unreadFor(String email) {
    final other = email.toLowerCase();
    final read = DateTime.tryParse(_prefs?.getString(_key(other)) ?? '');
    return [
      for (final m in _chats[other] ?? const <FbChatMessage>[])
        if (m.senderEmail != _me && (read == null || m.sentAt.isAfter(read)))
          UnreadChat(
            other,
            _names[other] ?? other,
            m.text,
            m.sentAt,
            messageId: m.id,
          ),
    ];
  }

  /// All unread messages, newest first.
  List<UnreadChat> get unread {
    final out = [for (final email in _chats.keys) ...unreadFor(email)];
    out.sort((a, b) => b.sentAt.compareTo(a.sentAt));
    return out;
  }

  bool isIncomingMessageRead({
    required String recipientId,
    required String senderEmail,
    required String messageId,
  }) {
    if (Firebase.apps.isEmpty) return false;

    final user = FirebaseAuth.instance.currentUser;

    if (user == null ||
        !user.emailVerified ||
        user.uid != recipientId ||
        _user != _me ||
        _prefs == null) {
      return false;
    }

    final other = senderEmail.trim().toLowerCase();

    final readValue = _prefs?.getString(_key(other));

    if (readValue == null) return false;

    final readAt = DateTime.tryParse(readValue);

    if (readAt == null) return false;

    for (final message in _chats[other] ?? const <FbChatMessage>[]) {
      if (message.id == messageId && message.senderEmail == other) {
        return !message.sentAt.isAfter(readAt);
      }
    }

    return false;
  }

  DateTime? lastAt(String email) {
    final list = _chats[email.toLowerCase()];
    return (list == null || list.isEmpty) ? null : list.last.sentAt;
  }

  /// The people with the most recent message first.
  List<ChatPerson> sorted(List<ChatPerson> people) {
    final zero = DateTime.fromMillisecondsSinceEpoch(0);
    return [...people]..sort(
      (a, b) => (lastAt(b.email) ?? zero).compareTo(lastAt(a.email) ?? zero),
    );
  }

  Future<void> _markRead(String email) async {
    final list = _chats[email];
    if (list == null) return;
    DateTime? latest;
    for (final m in list) {
      if (m.senderEmail == _me) continue;
      if (latest == null || m.sentAt.isAfter(latest)) latest = m.sentAt;
    }
    if (latest == null) return;
    final value = latest.toUtc().toIso8601String();
    if (_prefs?.getString(_key(email)) == value) return;
    await _prefs?.setString(_key(email), value);
    notifyListeners();
  }

  String get _clearedKey => 'cleared_notifications_$_me';

  /// Whether the user already removed this item from the bell.
  bool isCleared(String id) =>
      _prefs?.getStringList(_clearedKey)?.contains(id) ?? false;

  /// Empties the bell. Notices and messages themselves are not deleted.
  Future<void> clearAll(Iterable<String> ids) async {
    final added = ids.toList();
    _prefs ??= await SharedPreferences.getInstance();
    for (final email in _chats.keys.toList()) {
      await _markRead(email);
    }
    await _prefs?.setStringList(_clearedKey, {
      ...?_prefs?.getStringList(_clearedKey),
      ...added,
    }.toList());
    notifyListeners();
  }

  /// A chat is on screen: its messages count as read.
  void open(String email) {
    final other = email.toLowerCase();
    _open = other;
    scheduleMicrotask(() => _markRead(other));
  }

  void close() => _open = null;

  void requestOpen(String email) {
    pending = email.toLowerCase();
    notifyListeners();
  }
}

class ChatUnreadBuilder extends StatefulWidget {
  final bool teacher;
  final Widget Function(
    BuildContext context,
    List<UnreadChat> unread,
    Future<void> Function() markRead,
  )
  builder;

  const ChatUnreadBuilder({
    super.key,
    required this.teacher,
    required this.builder,
  });

  @override
  State<ChatUnreadBuilder> createState() => _ChatUnreadBuilderState();
}

class _ChatUnreadBuilderState extends State<ChatUnreadBuilder> {
  @override
  void initState() {
    super.initState();
    ChatHub.instance.attach(widget.teacher);
  }

  @override
  void dispose() {
    ChatHub.instance.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ChatHub.instance,
      builder: (context, _) =>
          widget.builder(context, ChatHub.instance.unread, () async {}),
    );
  }
}

/// Unread count above the time (or the date after 24 hours).
class ChatTrailing extends StatelessWidget {
  final String? email;
  final DateTime? time;

  const ChatTrailing({super.key, this.email, this.time});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ChatHub.instance,
      builder: (context, _) {
        final count = email == null
            ? 0
            : ChatHub.instance.unreadFor(email!).length;
        final t = time;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (count > 0) Badge.count(count: count),
            if (count > 0 && t != null) const SizedBox(height: 4),
            if (t != null)
              Text(
                DateTime.now().difference(t) < const Duration(hours: 24)
                    ? DateFormat('h:mm a').format(t)
                    : DateFormat('dd/MM/yyyy').format(t),
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Unread messages grouped by sender. Returns the tapped sender's email,
/// or '*' for the other notifications.
Future<String?> showUnreadChats(
  BuildContext context,
  List<UnreadChat> unread,
  String title,
  String closeLabel, {
  String? otherLabel,
  String? clearLabel,
}) {
  final groups = <String, List<UnreadChat>>{};
  for (final u in unread) {
    groups.putIfAbsent(u.email, () => []).add(u);
  }
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final g in groups.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.chat_bubble_outline),
                title: Text(
                  g.first.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final u in g.reversed)
                      Text(
                        u.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
                trailing: Badge.count(count: g.length),
                onTap: () => Navigator.pop(dialogContext, g.first.email),
              ),
          ],
        ),
      ),
      actions: [
        if (otherLabel != null)
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, '*'),
            child: Text(otherLabel),
          ),
        if (clearLabel != null)
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, '!'),
            child: Text(clearLabel),
          ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(closeLabel),
        ),
      ],
    ),
  );
}
