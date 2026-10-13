class ClassroomConfig {
  ClassroomConfig._();

  /// Set at build/run time; never commit an OAuth client ID:
  /// --dart-define=STUDLI_GOOGLE_SERVER_CLIENT_ID=...apps.googleusercontent.com
  static const serverClientId = String.fromEnvironment(
    'STUDLI_GOOGLE_SERVER_CLIENT_ID',
  );

  static const scopes = <String>[
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.courseworkmaterials.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me.readonly',
    'https://www.googleapis.com/auth/classroom.announcements.readonly',
    'https://www.googleapis.com/auth/drive.readonly',
  ];

  static const periodicTaskName = 'studliClassroomSync';
  static const periodicTaskUniqueName = 'studli.classroom.sync.periodic';
}
