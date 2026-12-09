import 'package:flutter/material.dart';

class Breakpoints {
  Breakpoints._();

  static const double mobileMax = 599.0;
  static const double tabletMin = 600.0;
  static const double tabletMax = 1023.0;
  static const double desktopMin = 1024.0;
  static const double wideMin = 1440.0;
}

extension ResponsiveBreakpointsExtension on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  bool get isMobile => screenWidth < Breakpoints.tabletMin;

  bool get isTablet =>
      screenWidth >= Breakpoints.tabletMin &&
      screenWidth <= Breakpoints.tabletMax;

  bool get isDesktop => screenWidth >= Breakpoints.desktopMin;

  bool get isWide => screenWidth >= Breakpoints.wideMin;

  /// Adaptive column count:
  /// mobile: 1-2, tablet: 2-3, desktop: 3-4, wide: 4-5
  int get columns {
    final w = screenWidth;
    if (w < Breakpoints.tabletMin) {
      return w < 420 ? 1 : 2;
    }
    if (w < Breakpoints.desktopMin) {
      return w < 820 ? 2 : 3;
    }
    if (w < Breakpoints.wideMin) {
      return w < 1240 ? 3 : 4;
    }
    return w < 1680 ? 4 : 5;
  }

  double get responsiveHorizontalPadding {
    if (isMobile) return 16.0;
    if (isTablet) return 24.0;
    return 32.0;
  }
}
