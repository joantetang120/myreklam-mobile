import 'package:flutter_test/flutter_test.dart';
import 'package:myreklam/widgets/post_hashtags.dart';
import 'package:myreklam/widgets/mention_picker_button.dart';

void main() {
  test('Post hashtags support accents, deduplicate and respect boundaries', () {
    expect(postHashtags('#Bricolage et #bricolage, #été_2026 !'), ['bricolage', 'été_2026']);
    expect(postHashtags('texte#interne pas de hashtag'), isEmpty);
    expect(postHashtags('#bricolages'), ['bricolages']);
  });
  test('Selected company and member mentions display readable names', () {
    expect(readableMentions('Bonjour @[Entreprise exemple](42) et @[Louis](7)'), 'Bonjour @Entreprise exemple et @Louis');
    expect(readableMentions('Texte libre @Louis'), 'Texte libre @Louis');
  });
}
