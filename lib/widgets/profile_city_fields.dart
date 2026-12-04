import 'package:flutter/material.dart';
import 'package:myreklam/widgets/location_picker_field.dart';

class ProfileCityFields extends StatelessWidget {
  const ProfileCityFields({
    super.key,
    required this.city,
    required this.postalCode,
  });

  final TextEditingController city;
  final TextEditingController postalCode;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LocationPickerField(
          label: 'Rechercher une commune',
          municipalityOnly: true,
          onLocationSelected: (location) {
            if (location == null) return;
            city.text = location.city ?? '';
            postalCode.text = location.postalCode ?? '';
          },
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: city,
          decoration: const InputDecoration(labelText: 'Ville (facultatif)'),
          maxLength: 120,
        ),
        TextFormField(
          controller: postalCode,
          decoration: const InputDecoration(
            labelText: 'Code postal (facultatif)',
          ),
          maxLength: 20,
        ),
      ],
    );
  }
}
