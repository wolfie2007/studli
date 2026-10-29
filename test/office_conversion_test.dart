import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';
import 'package:study_library/features/classroom_sync/sync_engine.dart';

const officeMime =
    'application/vnd.openxmlformats-officedocument.presentationml.presentation';
RemoteAttachment office({String mime = officeMime}) => RemoteAttachment(
  remoteFileId: 'teacher-original',
  courseId: 'course',
  sourceItemId: 'post',
  sourceKind: 'Material',
  title: 'Lecture.PPTX',
  mimeType: mime,
  size: 20000,
  md5Checksum: 'original-office-checksum',
);

AuthClient authorized(http.Client client) => authenticatedClient(
  client,
  AccessCredentials(
    AccessToken(
      'Bearer',
      'test',
      DateTime.now().toUtc().add(const Duration(hours: 1)),
    ),
    null,
    [],
  ),
  closeUnderlyingClient: true,
);

class TrackedTransport extends http.BaseClient {
  final http.Client delegate;
  int closes = 0;
  TrackedTransport(this.delegate);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      delegate.send(request);
  @override
  void close() {
    closes++;
  }
}

http.Response jsonResponse(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);

class ConversionHarness {
  final requests = <http.Request>[];
  final deleted = <String>[];
  final Directory directory;
  late final AuthClient client;
  late final GoogleDriveGateway gateway;
  int copyStatus = 200, exportStatus = 200, deleteStatus = 204;
  String convertedId = 'temporary-copy';
  String convertedMime = 'application/vnd.google-apps.presentation';
  List<Map<String, Object?>> abandoned = [];
  Completer<void>? holdCleanup, holdCopy;
  ConversionHarness(this.directory) {
    client = authorized(
      MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (request.method == 'GET' && path == '/drive/v3/files') {
          if (holdCleanup != null) await holdCleanup!.future;
          return jsonResponse({'files': abandoned});
        }
        if (request.method == 'POST' &&
            path.endsWith('/teacher-original/copy')) {
          if (holdCopy != null) await holdCopy!.future;
          return jsonResponse(
            copyStatus == 200
                ? {'id': convertedId, 'mimeType': convertedMime}
                : {
                    'error': {'code': copyStatus, 'message': 'copy failed'},
                  },
            copyStatus,
          );
        }
        if (request.method == 'GET' &&
            path.endsWith('/temporary-copy/export')) {
          return http.Response(
            exportStatus == 200
                ? '%PDF-1.4\n%%EOF'
                : '{"error":"export failed"}',
            exportStatus,
          );
        }
        if (request.method == 'DELETE') {
          deleted.add(path.split('/').last);
          return deleteStatus == 204
              ? http.Response('', 204)
              : jsonResponse({
                  'error': {'code': deleteStatus, 'message': 'offline'},
                }, deleteStatus);
        }
        if (request.method == 'GET' &&
            path == '/drive/v3/files/teacher-original') {
          expect(request.url.queryParameters['alt'], 'media');
          return http.Response('%PDF-1.4\n%%EOF', 200);
        }
        fail('Unexpected request: ${request.method} ${request.url}');
      }),
    );
    gateway = GoogleDriveGateway(client);
  }
  String get output => '${directory.path}/lecture.pdf';
  Future<void> dispose() async {
    await gateway.close();
    client.close();
    await directory.delete(recursive: true);
  }
}

void main() {
  late ConversionHarness harness;
  setUp(() async {
    harness = ConversionHarness(
      await Directory.systemTemp.createTemp('office-test-'),
    );
  });
  tearDown(() => harness.dispose());

  test(
    'conversion consent is shared by concurrent Office saves and its client closes once',
    () async {
      var consents = 0;
      final transport = TrackedTransport(harness.client);
      final conversionClient = authorized(transport);
      final gateway = GoogleDriveGateway(
        harness.client,
        authorizeConversion: () async {
          consents++;
          await Future<void>.delayed(Duration.zero);
          return conversionClient;
        },
      );
      await Future.wait([
        gateway.download(office(), harness.output),
        gateway.download(office(), '${harness.directory.path}/second.pdf'),
      ]);
      expect(consents, 1);
      expect(transport.closes, 0);
      await gateway.close();
      expect(transport.closes, 1);
    },
  );

  test('ordinary PDF sync never requests broader authorization', () async {
    final gateway = GoogleDriveGateway(
      harness.client,
      authorizeConversion: () => throw StateError('Unexpected Office consent'),
    );
    await gateway.download(office(mime: 'application/pdf'), harness.output);
    await gateway.close();
    expect(harness.requests, hasLength(1));
  });

  test(
    'copy failure never downloads source media or deletes the original',
    () async {
      harness.copyStatus = 403;
      await expectLater(
        harness.gateway.download(office(), harness.output),
        throwsA(isA<SyncHttpFailure>()),
      );
      expect(harness.deleted, isEmpty);
      expect(
        harness.requests.where((r) => r.url.queryParameters['alt'] == 'media'),
        isEmpty,
      );
    },
  );

  test('export failure cleans up only the converted copy', () async {
    harness.exportStatus = 503;
    await expectLater(
      harness.gateway.download(office(), harness.output),
      throwsA(isA<SyncHttpFailure>()),
    );
    expect(harness.deleted, ['temporary-copy']);
  });

  test('cancellation during cleanup never starts a conversion', () async {
    harness.holdCleanup = Completer<void>();
    final pending = harness.gateway.download(office(), harness.output);
    final assertion = expectLater(pending, throwsA(isA<SyncCanceled>()));
    while (harness.requests.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    harness.gateway.cancel();
    harness.holdCleanup!.complete();
    await assertion;
    expect(harness.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  test(
    'cancellation during copy removes the result without exporting it',
    () async {
      harness.holdCopy = Completer<void>();
      final pending = harness.gateway.download(office(), harness.output);
      final assertion = expectLater(pending, throwsA(isA<SyncCanceled>()));
      while (!harness.requests.any((r) => r.method == 'POST')) {
        await Future<void>.delayed(Duration.zero);
      }
      harness.gateway.cancel();
      harness.holdCopy!.complete();
      await assertion;
      expect(harness.deleted, ['temporary-copy']);
      expect(
        harness.requests.where((r) => r.url.path.endsWith('/export')),
        isEmpty,
      );
    },
  );

  test('unexpected Office copy is removed and never saved as a PDF', () async {
    harness.convertedMime = officeMime;
    await expectLater(
      harness.gateway.download(office(), harness.output),
      throwsA(isA<FormatException>()),
    );
    expect(harness.deleted, ['temporary-copy']);
    expect(await File(harness.output).exists(), isFalse);
  });

  test('a bad copy response can never delete the teacher original', () async {
    harness.convertedId = 'teacher-original';
    await expectLater(
      harness.gateway.download(office(), harness.output),
      throwsA(isA<FormatException>()),
    );
    expect(harness.deleted, isEmpty);
  });

  test(
    'cleanup failure does not discard a successfully downloaded PDF',
    () async {
      harness.deleteStatus = 503;
      await harness.gateway.download(office(), harness.output);
      expect(await File(harness.output).readAsString(), startsWith('%PDF-'));
    },
  );

  test(
    'stale recovery excludes originals, recent, renamed and unowned files',
    () async {
      Map<String, Object?> stale(String id) => {
        'id': id,
        'name': 'Studli conversion nonce',
        'mimeType': 'application/vnd.google-apps.document',
        'ownedByMe': true,
        'createdTime': DateTime.now()
            .toUtc()
            .subtract(const Duration(days: 2))
            .toIso8601String(),
        'appProperties': {
          'studliOfficeConversion': 'v1',
          'studliConversionSource': 'teacher-original',
          'studliConversionNonce': 'nonce',
        },
      };
      harness.abandoned = [
        stale('stale-copy'),
        stale('teacher-original'),
        {
          ...stale('recent'),
          'createdTime': DateTime.now().toUtc().toIso8601String(),
        },
        {...stale('renamed'), 'name': 'My saved document'},
        {...stale('other-owner'), 'ownedByMe': false},
      ];
      await harness.gateway.download(office(), harness.output);
      expect(harness.deleted, ['stale-copy', 'temporary-copy']);
    },
  );

  test(
    'ordinary PDFs use the existing download path without conversion',
    () async {
      await harness.gateway.download(
        office(mime: 'application/pdf'),
        harness.output,
      );
      expect(harness.requests, hasLength(1));
      expect(harness.deleted, isEmpty);
    },
  );

  test('DOCX requests Google Docs conversion rather than Slides', () async {
    harness.convertedMime = 'application/vnd.google-apps.document';
    await harness.gateway.download(
      office(
        mime:
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ),
      harness.output,
    );
    expect(
      jsonDecode(
        harness.requests.firstWhere((r) => r.method == 'POST').body,
      )['mimeType'],
      'application/vnd.google-apps.document',
    );
    expect(harness.deleted, ['temporary-copy']);
  });
  test(
    'Office attachments enter sync as PDF saves without source-byte dedupe',
    () {
      final item = office();
      final plan = const ClassroomDiffEngine().diff(
        remote: [item],
        stored: [],
        localDocumentsByMd5: {item.md5Checksum!: 'unrelated-original'},
      );
      expect(plan.downloads, [item]);
      expect(plan.unsupported, isEmpty);
      expect(plan.knownBytes, 0);
      expect(plan.unknownSizeCount, 1);
      expect(item.filename, 'Lecture.pdf');
      expect(
        office(
          mime:
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ).supported,
        isTrue,
      );
    },
  );

  test(
    'server copy converts and exports PDF without transferring Office bytes',
    () async {
      final requests = <http.Request>[];
      final client = authorized(
        MockClient((request) async {
          requests.add(request);
          if (request.method == 'GET' &&
              request.url.path == '/drive/v3/files') {
            return http.Response(
              '{"files":[]}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path.endsWith('/teacher-original/copy')) {
            expect(
              request.url.queryParameters['ignoreDefaultVisibility'],
              'true',
            );
            final body = jsonDecode(request.body) as Map;
            expect(
              body['mimeType'],
              'application/vnd.google-apps.presentation',
            );
            expect(body['parents'], ['root']);
            expect(body['appProperties'], isNotEmpty);
            return http.Response(
              '{"id":"temporary-copy","mimeType":"application/vnd.google-apps.presentation"}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'GET' &&
              request.url.path.endsWith('/temporary-copy/export')) {
            expect(request.url.queryParameters['mimeType'], 'application/pdf');
            return http.Response('%PDF-1.4\n%%EOF', 200);
          }
          if (request.method == 'DELETE' &&
              request.url.path.endsWith('/temporary-copy')) {
            return http.Response('', 204);
          }
          fail('Unexpected request: ${request.method} ${request.url}');
        }),
      );
      final directory = await Directory.systemTemp.createTemp(
        'office-gateway-',
      );
      addTearDown(() async {
        client.close();
        await directory.delete(recursive: true);
      });
      final output = File('${directory.path}/lecture.pdf');
      await GoogleDriveGateway(client).download(office(), output.path);
      expect(await output.readAsString(), startsWith('%PDF-'));
      expect(requests.map((r) => r.method), ['GET', 'POST', 'GET', 'DELETE']);
      expect(
        requests.any((r) => r.url.queryParameters['alt'] == 'media'),
        isFalse,
      );
    },
  );
}
