import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myreklam/widgets/public_profile_banner.dart';
import 'package:myreklam/widgets/reklam_avatar.dart';

void main() {
  testWidgets('default mobile banner keeps the avatar over its lower edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 330,
              child: PublicProfileBanner(
                profile: null,
                avatarUrl: null,
                name: 'Profil test',
                isProfessional: false,
              ),
            ),
          ),
        ),
      ),
    );

    final backdrop = tester.getRect(find.byType(AspectRatio));
    final avatar = tester.getRect(find.byType(ReklamAvatar));
    expect(backdrop.size, const Size(330, 110));
    expect(avatar.center.dy, closeTo(backdrop.bottom, 1));
    expect(avatar.left - backdrop.left, closeTo(21, 1));
    expect(find.byType(Image), findsNothing);
    expect(find.byTooltip('Modifier la bannière'), findsNothing);
  });

  testWidgets('owner can open their banner editor', (tester) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PublicProfileBanner(
            profile: null,
            avatarUrl: null,
            name: 'Profil test',
            isProfessional: true,
            onEdit: () => opened = true,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Modifier la bannière'));
    expect(opened, isTrue);
  });
}
