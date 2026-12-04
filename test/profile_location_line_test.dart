import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myreklam/widgets/profile_location_line.dart';

void main() {
  testWidgets(
    'shows city and postal code only when public on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const location = {'ville': 'Nancy', 'code_postal': '54000'};

      for (final isProfessional in [true, false]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ProfileLocationLine(
                isProfessional: isProfessional,
                profile: location,
              ),
            ),
          ),
        );
        expect(
          find.text(isProfessional ? 'Professionnel' : 'Particulier'),
          findsOneWidget,
        );
        expect(find.text('Nancy 54000'), findsOneWidget);
        expect(find.byIcon(Icons.location_on_outlined), findsOneWidget);
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProfileLocationLine(
              isProfessional: false,
              profile: {...location, 'show_city_public': false},
            ),
          ),
        ),
      );
      expect(find.text('Particulier'), findsOneWidget);
      expect(find.text('Nancy 54000'), findsNothing);
      expect(find.byIcon(Icons.location_on_outlined), findsNothing);
    },
  );
}
