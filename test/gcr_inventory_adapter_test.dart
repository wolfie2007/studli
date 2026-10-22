import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/classroom/v1.dart' as api;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';

void main() {
  test(
    'Google inventory keeps paginated files, topic labels, due dates and source-only posts',
    () async {
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        final path = request.url.path;
        final Object data;
        if (path.endsWith('/topics')) {
          data = {
            'topic': [
              {'topicId': 't', 'name': 'Cell biology'},
            ],
          };
        } else if (path.endsWith('/courseWorkMaterials')) {
          data = request.url.queryParameters['pageToken'] == 'second'
              ? {
                  'courseWorkMaterial': [
                    {
                      'id': 'reading',
                      'title': 'Reading',
                      'materials': [
                        {
                          'link': {
                            'title': 'Read this',
                            'url': 'https://example.org/reading',
                          },
                        },
                      ],
                    },
                  ],
                }
              : {
                  'courseWorkMaterial': [
                    {
                      'id': 'notes',
                      'title': 'Lecture',
                      'description': 'Prepare before class',
                      'topicId': 't',
                      'alternateLink': 'https://classroom.google.com/post',
                      'materials': [
                        {
                          'driveFile': {
                            'driveFile': {'id': 'pdf', 'title': 'Notes.pdf'},
                          },
                        },
                      ],
                    },
                  ],
                  'nextPageToken': 'second',
                };
        } else if (path.endsWith('/courseWork')) {
          data = {
            'courseWork': [
              {
                'id': 'assignment',
                'title': 'Report',
                'dueDate': {'year': 2026, 'month': 10, 'day': 25},
                'materials': [
                  {
                    'driveFile': {
                      'driveFile': {'id': 'pdf', 'title': 'Notes.pdf'},
                    },
                  },
                  {
                    'form': {
                      'title': 'Survey',
                      'formUrl': 'https://docs.google.com/forms/test',
                    },
                  },
                ],
              },
            ],
          };
        } else if (path.endsWith('/announcements')) {
          data = {
            'announcements': [
              {
                'id': 'announcement',
                'text': 'Room changed',
                'alternateLink': 'https://classroom.google.com/announcement',
              },
            ],
          };
        } else {
          throw StateError('Unexpected Google request $path');
        }
        return http.Response(
          jsonEncode(data),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final result = await GoogleClassroomGateway(
        api.ClassroomApi(client),
      ).listAttachments('course');
      expect(result.where((i) => i.remoteFileId == 'pdf'), hasLength(2));
      expect(result.first.topic, 'Cell biology');
      expect(result.first.postBody, 'Prepare before class');
      expect(result.first.postUrl, 'https://classroom.google.com/post');
      expect(
        result.firstWhere((i) => i.sourceKind == 'Classwork').dueDate,
        '2026-10-25',
      );
      expect(
        result.where((i) => !i.isFile).map((i) => i.kind),
        containsAll(['link', 'form', 'post']),
      );
      expect(
        result.firstWhere((i) => i.kind == 'post').postBody,
        'Room changed',
      );
      expect(
        requests.where((u) => u.queryParameters['pageToken'] == 'second'),
        hasLength(1),
      );
      client.close();
    },
  );
}
