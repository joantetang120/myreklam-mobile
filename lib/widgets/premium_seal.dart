import 'package:flutter/material.dart';

class PremiumSeal extends StatelessWidget {
  const PremiumSeal({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Entreprise Premium',
      triggerMode: TooltipTriggerMode.longPress,
      excludeFromSemantics: true,
      child: Semantics(
        image: true,
        label: 'Entreprise Premium',
        child: Image.asset(
          'assets/images/badge-premium.png',
          width: size,
          height: size,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
