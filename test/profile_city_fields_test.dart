import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myreklam/models/location_data.dart';
import 'package:myreklam/widgets/location_picker_field.dart';
import 'package:myreklam/widgets/profile_city_fields.dart';

void main() {
  testWidgets('the city is optional and a selection fills both fields', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final city = TextEditingController();
    final postalCode = TextEditingController();
    addTearDown(city.dispose);
    addTearDown(postalCode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            child: ProfileCityFields(city: city, postalCode: postalCode),
          ),
        ),
      ),
    );

    expect(tester.state<FormState>(find.byType(Form)).validate(), isTrue);
    expect(city.text, isEmpty);
    expect(postalCode.text, isEmpty);
    final picker = tester.widget<LocationPickerField>(
      find.byType(LocationPickerField),
    );
    expect(picker.municipalityOnly, isTrue);
    picker.onLocationSelected(
      LocationData(address: 'Nancy', city: 'Nancy', postalCode: '54000'),
    );
    await tester.pump();
    expect(city.text, 'Nancy');
    expect(postalCode.text, '54000');
    await tester.enterText(find.widgetWithText(TextFormField, '54000'), '');
    expect(postalCode.text, isEmpty);
    expect(tester.state<FormState>(find.byType(Form)).validate(), isTrue);
  });
}
