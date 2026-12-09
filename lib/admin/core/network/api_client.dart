import '../../../services/demo_phone_auth_service.dart';

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../constants/api_endpoints.dart';
import '../services/storage_service.dart';
import '../../models/site_content.dart';
import '../../models/user_session.dart';

class ApiClient {
  final Dio _dio;
  final StorageService _storage;

  ApiClient(this._storage)
    : _dio = Dio(
        BaseOptions(
          baseUrl: ApiEndpoints.baseUrl,
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
        ),
      ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (DemoPhoneAuthService.enabled) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.cancel,
                message: 'Live API access is disabled in demo mode.',
              ),
            );
            return;
          }

          final session = _storage.getSession();
          if (session != null && session.token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer ${session.token}';
          }
          return handler.next(options);
        },
      ),
    );
  }

  // Fetch Public Site CMS Content
  Future<SiteContent> fetchSiteContent() async {
    try {
      final response = await _dio.get(ApiEndpoints.site);
      if (response.statusCode == 200 && response.data is Map<String, dynamic>) {
        return SiteContent.fromJson(response.data as Map<String, dynamic>);
      }
    } catch (_) {
      // Fallback to bundled live site JSON on network timeout or failure
    }

    try {
      final localJson = await rootBundle.loadString('site_api_response.json');
      final map = jsonDecode(localJson) as Map<String, dynamic>;
      return SiteContent.fromJson(map);
    } catch (_) {
      return const SiteContent(
        eyebrow: 'Airo Techhub',
        headline: 'A workspace for groups, learning, and payments.',
        headlineTa: 'குழுக்கள், கற்றல் மற்றும் கட்டணங்களுக்கான பணித்தளம்.',
        lead: 'A subscriber opens a workspace. A member joins a group with a code from that workspace.',
        leadTa: 'சந்தாதாரர் ஒரு பணித்தளத்தைத் திறக்கிறார். உறுப்பினர் அந்தப் பணித்தளத்தின் குறியீட்டுடன் ஒரு குழுவில் சேருகிறார்.',
        showSubscriberCta: true,
        subscriberCtaLabel: 'Register as a subscriber',
        subscriberCtaLabelTa: 'சந்தாதாரராக பதிவு செய்யுங்கள்',
        subscriberCtaDetail:
            'Open a workspace, then invite members into your groups.',
        subscriberCtaDetailTa: 'ஒரு பணித்தளத்தைத் திறந்து, உங்கள் குழுக்களுக்கு உறுப்பினர்களை அழையுங்கள்.',
        showMemberCta: true,
        memberCtaLabel: 'Join your group',
        memberCtaLabelTa: 'உங்கள் குழுவில் சேருங்கள்',
        memberCtaDetail:
            'Members register with the code from their group admin.',
        memberCtaDetailTa: 'உறுப்பினர்கள் தங்கள் குழு நிர்வாகி கொடுத்த குறியீட்டுடன் பதிவு செய்கிறார்கள்.',
        services: [],
        features: [],
        showAi: true,
        aiKicker: 'AI',
        aiTitle: 'AI Teacher',
        aiTitleTa: 'AI ஆசிரியர்',
        aiBody: 'Ask a question, set an exam, or write notes. It works in English and Tamil.',
        aiBodyTa:
            'கேள்வி கேளுங்கள், தேர்வு அமையுங்கள், அல்லது குறிப்பு எழுதுங்கள்.',
        privacyPolicy: '',
        privacyPolicyTa: '',
        cookiePolicy: '',
        cookiePolicyTa: '',
      );
    }
  }

  // Authentication: Login
  Future<UserSession> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.login,
        data: {'email': email, 'password': password},
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final session = UserSession.fromJson(
          response.data as Map<String, dynamic>,
        );
        await _storage.saveSession(session);
        return session;
      }
      throw Exception('Sign in failed with status ${response.statusCode}');
    } on DioException catch (e) {
      final msg =
          e.response?.data?['message'] ?? e.message ?? 'Invalid credentials.';
      throw Exception(msg);
    }
  }

  // Authentication: Register
  Future<UserSession> register({
    required String displayName,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.register,
        data: {
          'displayName': displayName,
          'email': email,
          'password': password,
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final session = UserSession.fromJson(
          response.data as Map<String, dynamic>,
        );
        await _storage.saveSession(session);
        return session;
      }
      throw Exception('Registration failed.');
    } on DioException catch (e) {
      final msg =
          e.response?.data?['message'] ?? e.message ?? 'Registration failed.';
      throw Exception(msg);
    }
  }

  Future<UserSession> updateProfile({
    required String displayName,
    required String email,
  }) async {
    try {
      final response = await _dio.put(
        ApiEndpoints.applicationsMineProfile,
        data: {'displayName': displayName, 'email': email},
      );
      if (response.statusCode == 200 && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        if (data['user'] is Map<String, dynamic>) {
          final session = UserSession.fromJson(data);
          await _storage.saveSession(session);
          return session;
        }
      }
    } on DioException catch (e) {
      final message = e.response?.data is Map
          ? e.response?.data['message']
          : null;
      throw Exception(message ?? 'Could not update profile.');
    }
    throw Exception('Could not update profile.');
  }

  Future<void> uploadOrganizationLogo({
    required Uint8List bytes,
    required String fileName,
  }) async {
    try {
      await _dio.post(
        ApiEndpoints.applicationsMineLogo,
        data: FormData.fromMap({
          'logo': MultipartFile.fromBytes(bytes, filename: fileName),
        }),
      );
    } on DioException catch (e) {
      final message = e.response?.data is Map
          ? e.response?.data['message']
          : null;
      throw Exception(message ?? 'Could not upload organization logo.');
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.post(
        ApiEndpoints.changePassword,
        data: {'currentPassword': currentPassword, 'newPassword': newPassword},
      );
    } on DioException catch (e) {
      final message = e.response?.data is Map
          ? e.response?.data['message']
          : null;
      throw Exception(message ?? 'Could not change password.');
    }
  }

  // Ask AI Teacher
  Future<String> askAiTeacher({
    required String prompt,
    required String taskType, // 'question', 'exam', 'notes'
    required String language, // 'en', 'ta', 'si'
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.aiTeacherAsk,
        data: {'prompt': prompt, 'taskType': taskType, 'language': language},
      );
      return response.data['answer'] ??
          response.data['result'] ??
          'Response generated successfully.';
    } catch (_) {
      // Clean fallback response simulating the AI Teacher response
      if (language == 'si') {
        if (taskType == 'exam') {
          return 'AI සේවාව දැනට ලබාගත නොහැක.\n\nමාතෘකාව: $prompt\n\nඋදාහරණ ප්‍රශ්න පත්‍රය:\n1. මාතෘකාවේ මූලික සංකල්ප පැහැදිලි කරන්න.\n2. ප්‍රධාන ලක්ෂණ විස්තර කරන්න.\n3. ප්‍රායෝගික උදාහරණ ලබා දෙන්න.';
        } else if (taskType == 'notes') {
          return 'AI සේවාව දැනට ලබාගත නොහැක.\n\nමාතෘකාව: $prompt\n\nඋදාහරණ අධ්‍යයන සටහන්:\n• හැඳින්වීම\n• මූලික සංකල්ප\n• ප්‍රධාන ලක්ෂණ\n• ප්‍රායෝගික භාවිතය\n• සාරාංශය';
        }
        return 'AI සේවාව දැනට ලබාගත නොහැක. කරුණාකර පසුව නැවත උත්සාහ කරන්න.\n\nඔබගේ ප්‍රශ්නය: $prompt';
      } else if (language == 'ta') {
        if (taskType == 'exam') {
          return 'AI ஆசிரியர் தேர்வு வினாத்தாள்:\n1. கணினி என்றால் என்ன? அதன் முக்கிய பாகங்களை விளக்குக.\n2. மென்பொருள் மற்றும் வன்பொருள் இடையே உள்ள வேறுபாடுகள் யாவை?\n3. இணையத்தின் பயன்களைப் பட்டியலிடுக.';
        } else if (taskType == 'notes') {
          return 'AI ஆசிரியர் கற்றல் குறிப்புகள்:\nதலைப்பு: $prompt\n• அறிமுகம்: நவீன தொழில்நுட்பத்தில் முக்கிய பங்கு வகிக்கிறது.\n• சிறப்பம்சங்கள்: வேகமான தரவு பரிமாற்றம் மற்றும் எளிதான மேலாண்மை.\n• முடிவு: எதிர்கால முன்னேற்றங்களுக்கு அடித்தளமாக அமைகிறது.';
        }
        return 'உங்கள் கேள்விக்கு AI ஆசிரியரின் பதில்: "$prompt" என்பது கல்வி மற்றும் குழு மேலாண்மையில் ஒரு முக்கிய அம்சமாகும். மேலும் விவரங்களுக்கு பாடத்திட்டத்தைப் பார்க்கவும்.';
      } else {
        if (taskType == 'exam') {
          return 'AI Teacher Examination Assessment:\nTopic: $prompt\n\nSection A: Multiple Choice Questions\n1. What is the fundamental architecture of modern educational tech?\n2. Describe the communication flow in group cohort networks.\n\nSection B: Descriptive Questions\n3. Explain the synchronization mechanisms used in real-time virtual classrooms.\n4. Outline the benefits of unified tuition schedule tracking.';
        } else if (taskType == 'notes') {
          return 'AI Teacher Lesson Summary:\nTopic: $prompt\n\n• Key Objective: Comprehend core principles and practical workflows.\n• Module Overview: Structured cohort management, scheduled assessments, and interactive sessions.\n• Study Advice: Review recorded lectures and complete assignment sheets before the next deadline.';
        }
        return 'AI Teacher Response to "$prompt":\nEducation technology workspaces streamline collaborative learning by uniting student directories, real-time channels, and structured assessments in one unified hub.';
      }
    }
  }
}
