import '../../../services/admin_registration_store.dart';
import '../../../services/demo_phone_auth_service.dart';

import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;

import '../providers/app_providers.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/auth/screens/group_join_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/dashboard/screens/dashboard_screen.dart';
import '../../features/groups/screens/groups_screen.dart';
import '../../features/groups/screens/group_form_screen.dart';
import '../../features/groups/screens/group_actions_screen.dart';
import '../../features/groups/screens/group_detail_screen.dart';
import '../../features/groups/screens/group_class_schedule_screen.dart';
import '../../features/groups/screens/group_quiz_screen.dart';
import '../../features/groups/screens/group_meetings_screen.dart';
import '../../features/chat/screens/chat_screen.dart';
import '../../features/meetings/screens/meetings_screen.dart';
import '../../features/quiz/screens/quiz_screen.dart';
import '../../features/library/screens/library_screen.dart';
import '../../features/recording/screens/recording_screen.dart';
import '../../features/members/screens/members_screen.dart';
import '../../features/members/screens/member_form_screen.dart';
import '../../features/members/screens/member_detail_screen.dart';
import '../../features/notices/screens/notices_screen.dart';
import '../../features/requests/screens/requests_screen.dart';
import '../../features/payments/screens/payments_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/legal/screens/legal_screens.dart';
import '../../models/app_models.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/app',
    redirect: (context, state) {
      if (!state.uri.path.startsWith('/app')) return null;
      final signedIn = FirebaseAuth.instance.currentUser != null;
      final session = ref.read(sessionProvider);
      if (DemoPhoneAuthService.enabled) {
        final isDemoAdmin =
            !signedIn &&
            session?.token == 'demo_phone_session' &&
            (session?.user.id == 'demo_admin' ||
                AdminRegistrationStore.instance.approved.any(
                  (item) =>
                      item.id == session?.user.id &&
                      item.email == session?.user.email,
                ));

        if (signedIn && session?.token == 'firebase_session') return null;
        return isDemoAdmin ? null : '/';
      }

      return signedIn && session?.token == 'firebase_session' ? null : '/';
    },
    routes: [
      // Auth Routes - Login is the initial main page
      GoRoute(path: '/', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/group-join',
        builder: (context, state) => const GroupJoinScreen(),
      ),

      // Legal Routes
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
      GoRoute(
        path: '/cookies',
        builder: (context, state) => const CookiePolicyScreen(),
      ),

      // Authenticated Workspace Shell
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: '/app',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/app/members',
            builder: (context, state) => const MembersScreen(),
          ),
          GoRoute(
            path: '/app/members/new',
            builder: (context, state) => const MemberFormScreen(),
          ),
          GoRoute(
            path: '/app/members/:memberId',
            builder: (context, state) =>
                MemberDetailScreen(memberId: state.pathParameters['memberId']!),
          ),
          GoRoute(
            path: '/app/groups',
            builder: (context, state) => const GroupsScreen(),
          ),
          GoRoute(
            path: '/app/groups/new',
            builder: (context, state) => const GroupFormScreen(),
          ),
          GoRoute(
            path: '/app/groups/edit',
            builder: (context, state) {
              final extra = state.extra;
              return GroupFormScreen(group: extra is GroupModel ? extra : null);
            },
          ),
          GoRoute(
            path: '/app/groups/:groupId',
            builder: (context, state) =>
                GroupActionsScreen(groupId: state.pathParameters['groupId']!),
            routes: [
              GoRoute(
                path: 'manage',
                builder: (context, state) => GroupDetailScreen(
                  groupId: state.pathParameters['groupId']!,
                ),
              ),
              GoRoute(
                path: 'quizzes',
                builder: (context, state) =>
                    GroupQuizScreen(groupId: state.pathParameters['groupId']!),
              ),
              GoRoute(
                path: 'meetings',
                builder: (context, state) => GroupMeetingsScreen(
                  groupId: state.pathParameters['groupId']!,
                ),
              ),
              GoRoute(
                path: 'schedule',
                builder: (context, state) => GroupClassScheduleScreen(
                  groupId: state.pathParameters['groupId']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/app/chat',
            builder: (context, state) => const ChatScreen(),
          ),
          GoRoute(
            path: '/app/meetings',
            builder: (context, state) => const MeetingsScreen(),
          ),
          GoRoute(
            path: '/app/quiz',
            builder: (context, state) => const QuizScreen(),
          ),
          GoRoute(
            path: '/app/library',
            builder: (context, state) => LibraryScreen(
              returnToGroupActionsOnClose:
                  state.extra == LibraryScreen.groupActionsSource,
              groupId: state.uri.queryParameters['groupId'],
            ),
          ),
          GoRoute(
            path: '/app/recording',
            builder: (context, state) => const RecordingScreen(),
          ),
          GoRoute(
            path: '/app/notices',
            builder: (context, state) => const NoticesScreen(),
          ),
          GoRoute(
            path: '/app/payments',
            builder: (context, state) => const PaymentsScreen(),
          ),
        ],
      ),

      // Standalone Workspace Detail Routes
      GoRoute(
        path: '/app/requests',
        builder: (context, state) => const RequestsScreen(),
      ),

      GoRoute(
        path: '/app/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
    ],
  );
});
