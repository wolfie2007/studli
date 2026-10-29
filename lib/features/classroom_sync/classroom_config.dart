class ClassroomConfig {
  ClassroomConfig._();

  /// Studli's registered Google Web OAuth client ID:
  static const defaultServerClientId =
      '914743521563-p63ov3lvj3rmkacshq7f94b43r4i4mh1.apps.googleusercontent.com';

  /// Set at build/run time, or falls back to Studli's registered client ID:
  /// --dart-define=STUDLI_GOOGLE_SERVER_CLIENT_ID=...apps.googleusercontent.com
  static const serverClientId = String.fromEnvironment(
    'STUDLI_GOOGLE_SERVER_CLIENT_ID',
    defaultValue: defaultServerClientId,
  );

  static const maxFileBytes = 250 * 1024 * 1024;

  static const scopes = <String>[
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.topics.readonly',
    'https://www.googleapis.com/auth/classroom.rosters.readonly',
    'https://www.googleapis.com/auth/classroom.courseworkmaterials.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me.readonly',
    'https://www.googleapis.com/auth/classroom.announcements.readonly',
    'https://www.googleapis.com/auth/drive.readonly',
  ];

  // Copying arbitrary teacher-owned files needs Drive authorization for the
  // source, not just drive.file authorization for the new copy. Request this
  // incrementally on the first Office save; ordinary sync keeps scopes above.
  static const conversionScopes = <String>[
    ...scopes,
    'https://www.googleapis.com/auth/drive',
  ];

  static const periodicTaskName = 'studliClassroomSync';
  static const periodicTaskUniqueName = 'studli.classroom.sync.periodic';
}
