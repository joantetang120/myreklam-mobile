import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myreklam/widgets/post_hashtags.dart';
import 'package:myreklam/widgets/mention_picker_button.dart';

void main() {
  test('Post hashtags support accents, deduplicate and respect boundaries', () {
    expect(postHashtags('#Bricolage et #bricolage, #été_2026 !'), [
      'bricolage',
      'été_2026',
    ]);
    expect(postHashtags('texte#interne pas de hashtag'), isEmpty);
    expect(postHashtags('#bricolages'), ['bricolages']);
  });
  test('Selected company and member mentions display readable names', () {
    expect(
      readableMentions('Bonjour @[Entreprise exemple](42) et @[Louis](7)'),
      'Bonjour @Entreprise exemple et @Louis',
    );
    expect(readableMentions('Texte libre @Louis'), 'Texte libre @Louis');
  });
  testWidgets(
    'Typing @ in a comment opens suggestions without leaving the field',
    (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TextField(
              controller: controller,
              decoration: InputDecoration(
                suffixIcon: MentionPickerButton(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), 'Une adresse nom@');
      await tester.pumpAndSettle();
      expect(find.text('Saisissez au moins deux caractères'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Bonjour @');
      await tester.pumpAndSettle();
      expect(find.text('Saisissez au moins deux caractères'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.enterText(find.byType(TextField), 'Bonjour ');
      await tester.pumpAndSettle();
      expect(find.text('Saisissez au moins deux caractères'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}
