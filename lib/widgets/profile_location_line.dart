import 'package:flutter/material.dart';

class ProfileLocationLine extends StatelessWidget {
  const ProfileLocationLine({
    super.key,
    required this.isProfessional,
    required this.profile,
  });

  final bool isProfessional;
  final Object? profile;

  @override
  Widget build(BuildContext context) {
    final data = profile;
    final visible =
        isProfessional ||
        (data is Map &&
            data['show_city_public'] != false &&
            data['show_city_public'] != 0);
    final city = visible && data is Map
        ? data['ville']?.toString().trim() ?? ''
        : '';
    final postalCode = data is Map
        ? data['code_postal']?.toString().trim() ?? ''
        : '';
    final style = Theme.of(context).textTheme.bodySmall;

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Text(isProfessional ? 'Professionnel' : 'Particulier', style: style),
        if (city.isNotEmpty) ...[
          Text('·', style: style),
          const Icon(Icons.location_on_outlined, size: 15),
          Text(postalCode.isEmpty ? city : '$city $postalCode', style: style),
        ],
      ],
    );
  }
}
