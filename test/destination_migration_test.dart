import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/services/app_destination.dart';

void main() {
  test('navigation order and legacy integer compatibility are explicit', () {
    expect(AppDestination.values.map((value) => value.label), [
      'Library',
      'Favourites',
      'Tools',
      'Settings',
    ]);
    for (final (old, destination) in [
      (0, AppDestination.library),
      (1, AppDestination.library),
      (2, AppDestination.favourites),
      (3, AppDestination.settings),
      (-1, AppDestination.library),
      (9, AppDestination.library),
      ('2', AppDestination.library),
      (null, AppDestination.library),
    ]) {
      expect(AppDestination.fromSettings({'lastTab': old}), destination);
    }
  });

  test(
    'stable identities survive repeated launches with old numbers retained',
    () {
      for (final value in AppDestination.values) {
        final settings = <String, Object?>{
          'lastTab': 2,
          'lastDestination': value.name,
        };
        for (var launch = 0; launch < 3; launch++) {
          expect(AppDestination.fromSettings(settings), value);
          settings['lastDestination'] = AppDestination.fromSettings(
            settings,
          ).name;
        }
      }
    },
  );

  test(
    'restoration follows destination identity without reusing Search scroll',
    () {
      expect(AppDestination.library.scrollRestorationKey, 'tab_scroll_0');
      expect(AppDestination.favourites.scrollRestorationKey, 'tab_scroll_2');
      expect(AppDestination.tools.scrollRestorationKey, 'tools_scroll');
      expect(AppDestination.settings.scrollRestorationKey, 'tab_scroll_3');
    },
  );

  test('portable backups do not import machine-local navigation positions', () {
    expect(
      portableSettings({
        'lastTab': 1,
        'lastDestination': 'tools',
        'theme': 'dark',
      }),
      {'theme': 'dark'},
    );
  });
}
