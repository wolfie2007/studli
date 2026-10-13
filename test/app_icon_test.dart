import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/ui/app_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every AppIcons value has a loadable SVG asset', () async {
    expect(kIconAsset.keys.toSet(), AppIcons.values.toSet());
    for (final icon in AppIcons.values) {
      final path = kIconAsset[icon];
      expect(path, isNotNull, reason: 'No asset mapping for $icon');
      final data = await rootBundle.load(path!);
      expect(data.lengthInBytes, greaterThan(0), reason: '$path is empty');
    }
  });

  testWidgets('AppIcon is exact and AppIconButton is at least 48 square', (
    tester,
  ) async {
    for (final size in <double>[20, 24, 28]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: AppIcon(AppIcons.about, size: size)),
          ),
        ),
      );
      expect(tester.getSize(find.byType(AppIcon)), Size.square(size));
    }

    for (final icon in AppIcons.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppIconButton(
                icon: icon,
                semanticLabel: icon.name,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      final size = tester.getSize(find.byType(AppIconButton));
      expect(size.width, greaterThanOrEqualTo(48), reason: '$icon width');
      expect(size.height, greaterThanOrEqualTo(48), reason: '$icon height');
    }
  });
}
