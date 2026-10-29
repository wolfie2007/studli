import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';

class NativeAuthorization extends GoogleSignInPlatform {
  final requests = <AuthorizationRequestDetails>[];
  int authenticationCalls = 0, disconnectCalls = 0;
  bool consentRequired = false;
  bool distinctTokens = false;
  final clearedTokens = <String>[];
  @override
  Future<void> clearAuthorizationToken(
    ClearAuthorizationTokenParams params,
  ) async {
    clearedTokens.add(params.accessToken);
  }

  @override
  Future<void> init(InitParameters params) async {}
  @override
  Future<AuthenticationResults>? attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) {
    authenticationCalls++;
    throw StateError('A worker must not authenticate');
  }

  @override
  Future<AuthenticationResults> authenticate(
    AuthenticateParameters params,
  ) async {
    authenticationCalls++;
    throw StateError('A worker must not authenticate');
  }

  @override
  bool supportsAuthenticate() => true;
  @override
  bool authorizationRequiresUserInteraction() => false;
  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async {
    requests.add(params.request);
    if (consentRequired) {
      throw const GoogleSignInException(
        code: GoogleSignInExceptionCode.uiUnavailable,
      );
    }
    return ClientAuthorizationTokenData(
      accessToken: distinctTokens
          ? params.request.scopes.contains(
                  'https://www.googleapis.com/auth/drive',
                )
                ? 'conversion-token'
                : 'base-token'
          : 'fixture-token',
    );
  }

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async => null;
  @override
  Future<void> signOut(SignOutParams params) async {}
  @override
  Future<void> disconnect(DisconnectParams params) async {
    disconnectCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleSignInPlatform previous;
  late NativeAuthorization platform;
  setUp(() {
    previous = GoogleSignInPlatform.instance;
    platform = NativeAuthorization();
    GoogleSignInPlatform.instance = platform;
  });
  tearDown(() {
    GoogleSignInPlatform.instance = previous;
  });
  test(
    'headless authorization binds identity and email without any authentication UI',
    () async {
      final session = GoogleClassroomSession(
        accountId: 'owner',
        accountEmail: 'student@example.edu',
        transportFactory: () => MockClient((request) async {
          expect(request.url.path, endsWith('/userProfiles/me'));
          return http.Response(
            '{"id":"owner"}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final client = await session.silentClient();
      expect(client, isNotNull);
      expect(platform.authenticationCalls, 0);
      expect(platform.requests.single.promptIfUnauthorized, isFalse);
      expect(
        platform.requests.single.scopes,
        isNot(contains('https://www.googleapis.com/auth/drive')),
      );
      expect(
        platform.requests.single.scopes,
        contains('https://www.googleapis.com/auth/classroom.topics.readonly'),
      );
      expect(platform.requests.single.userId, 'owner');
      expect(platform.requests.single.email, 'student@example.edu');
      client!.close();
    },
  );
  test(
    'scope upgrade requiring consent returns reconnect without showing UI',
    () async {
      platform.consentRequired = true;
      final session = GoogleClassroomSession(
        accountId: 'owner',
        accountEmail: 'student@example.edu',
      );
      expect(await session.silentClient(), isNull);
      expect(platform.authenticationCalls, 0);
      expect(platform.requests.single.promptIfUnauthorized, false);
    },
  );
  test(
    'Office save requests broader scope only through bound foreground consent',
    () async {
      final session = GoogleClassroomSession(
        accountId: 'owner',
        accountEmail: 'student@example.edu',
        transportFactory: () => MockClient(
          (_) async => http.Response(
            '{"id":"owner"}',
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final client = await session.conversionClient(interactive: true);
      expect(platform.authenticationCalls, 0);
      expect(platform.requests.single.promptIfUnauthorized, true);
      expect(platform.requests.single.userId, 'owner');
      expect(platform.requests.single.email, 'student@example.edu');
      expect(
        platform.requests.single.scopes,
        contains('https://www.googleapis.com/auth/drive'),
      );
      client!.close();
    },
  );
  test('Office background authorization never opens consent UI', () async {
    platform.consentRequired = true;
    final session = GoogleClassroomSession(
      accountId: 'owner',
      accountEmail: 'student@example.edu',
    );
    expect(await session.conversionClient(interactive: false), isNull);
    expect(platform.requests.single.promptIfUnauthorized, false);
    expect(
      platform.requests.single.scopes,
      contains('https://www.googleapis.com/auth/drive'),
    );
    expect(platform.authenticationCalls, 0);
  });
  test(
    'unknown legacy ownership never chooses an arbitrary background account',
    () async {
      final session = GoogleClassroomSession();
      expect(await session.silentClient(), isNull);
      expect(platform.authenticationCalls, 0);
      expect(platform.requests, isEmpty);
    },
  );
  test(
    'a token failure invalidates both read-only and conversion credentials',
    () async {
      platform.distinctTokens = true;
      final session = GoogleClassroomSession(
        accountId: 'owner',
        accountEmail: 'student@example.edu',
        transportFactory: () => MockClient(
          (_) async => http.Response(
            '{"id":"owner"}',
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final base = await session.silentClient();
      final conversion = await session.conversionClient(interactive: true);
      await session.invalidateAuthorization();
      expect(
        platform.clearedTokens,
        unorderedEquals(['base-token', 'conversion-token']),
      );
      base!.close();
      conversion!.close();
    },
  );
  test(
    'token profile mismatch is rejected before any course data is written',
    () async {
      final session = GoogleClassroomSession(
        accountId: 'owner',
        accountEmail: 'student@example.edu',
        transportFactory: () => MockClient(
          (_) async => http.Response(
            '{"id":"different-owner"}',
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      await expectLater(
        session.silentClient(),
        throwsA(isA<SyncUnavailable>()),
      );
    },
  );
  test(
    'fresh-session disconnect supplies revocation ownership without showing authentication UI',
    () async {
      final session = GoogleClassroomSession(
        accountId: 'owner',
        accountEmail: 'student@example.edu',
      );
      await session.disconnect();
      expect(platform.authenticationCalls, 0);
      expect(platform.requests.single.email, 'student@example.edu');
      expect(platform.requests.single.scopes, ['openid']);
      expect(platform.disconnectCalls, 1);
    },
  );
}
