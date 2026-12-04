import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myreklam/widgets/premium_seal.dart';

void main() {
  testWidgets('official seal shows the Premium tooltip on long press', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: PremiumSeal(size: 24))),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.width, 24);
    expect(
      (image.image as AssetImage).assetName,
      'assets/images/badge-premium.png',
    );
    expect(find.text('Entreprise Premium'), findsNothing);
    await tester.longPress(find.byType(Image));
    await tester.pumpAndSettle();
    expect(find.text('Entreprise Premium'), findsOneWidget);
  });
}
