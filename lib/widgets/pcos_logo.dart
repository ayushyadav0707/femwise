import 'package:flutter/material.dart';

class PcosLogo extends StatelessWidget {
  final double size;
  const PcosLogo({super.key, this.size = 120});

  @override
  Widget build(BuildContext context) => Image.asset(
        'website/assets/brand/femwise-icon.png',
        width: size,
        height: size,
        semanticLabel: 'FemWise',
      );
}
