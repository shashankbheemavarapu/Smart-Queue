import 'package:flutter/material.dart';
import 'breakpoints.dart';

/// Clamps system/browser text scaling between 0.9 and 1.3 and provides
/// responsive base font size helpers for tablet/desktop viewports.
class ResponsiveTextScale extends StatelessWidget {
  final Widget child;

  const ResponsiveTextScale({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final clamped = mq.textScaler.clamp(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.3,
    );
    return MediaQuery(
      data: mq.copyWith(textScaler: clamped),
      child: child,
    );
  }
}

extension ResponsiveTextExtension on BuildContext {
  double responsiveFontSize(double base) {
    if (isWide) return base * 1.12;
    if (isDesktop) return base * 1.08;
    if (isTablet) return base * 1.04;
    return base;
  }
}
