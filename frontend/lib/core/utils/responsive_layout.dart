import 'package:flutter/material.dart';

/// Responsive breakpoints for the app
/// Mobile:  < 600px  (phones)
/// Tablet:  600-1099px (tablets, small laptops)
/// Desktop: >= 1100px (desktop, large screens)
class Breakpoints {
  static const double mobile = 600;
  static const double tablet = 1100;

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < mobile;

  static bool isTablet(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return width >= mobile && width < tablet;
  }

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= tablet;

  static bool isMobileOrTablet(BuildContext context) =>
      MediaQuery.of(context).size.width < tablet;
}

/// A layout builder that renders different widgets based on screen size
class ResponsiveLayout extends StatelessWidget {
  final Widget mobile;
  final Widget? tablet;
  final Widget? desktop;

  const ResponsiveLayout({
    super.key,
    required this.mobile,
    this.tablet,
    this.desktop,
  });

  @override
  Widget build(BuildContext context) {
    if (Breakpoints.isDesktop(context)) {
      return desktop ?? tablet ?? mobile;
    }
    if (Breakpoints.isTablet(context)) {
      return tablet ?? mobile;
    }
    return mobile;
  }
}

/// A responsive grid that adjusts columns based on screen width
class ResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final double spacing;
  final double runSpacing;
  final double mobileItemWidth;
  final double tabletItemWidth;
  final double desktopItemWidth;

  const ResponsiveGrid({
    super.key,
    required this.children,
    this.spacing = 12,
    this.runSpacing = 12,
    this.mobileItemWidth = 160,
    this.tabletItemWidth = 200,
    this.desktopItemWidth = 220,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final itemWidth = Breakpoints.isDesktop(context)
        ? desktopItemWidth
        : Breakpoints.isTablet(context)
            ? tabletItemWidth
            : mobileItemWidth;
    final crossAxisCount = (width / (itemWidth + spacing)).floor().clamp(1, 8);

    return GridView.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        childAspectRatio: 1.0,
        crossAxisSpacing: spacing,
        mainAxisSpacing: runSpacing,
      ),
      itemCount: children.length,
      itemBuilder: (context, index) => children[index],
    );
  }
}

/// A responsive padding that adjusts based on screen size
class ResponsivePadding extends StatelessWidget {
  final Widget child;
  final bool symmetric;

  const ResponsivePadding({
    super.key,
    required this.child,
    this.symmetric = true,
  });

  @override
  Widget build(BuildContext context) {
    final padding = Breakpoints.isDesktop(context)
        ? const EdgeInsets.all(32)
        : Breakpoints.isTablet(context)
            ? const EdgeInsets.all(24)
            : const EdgeInsets.all(16);

    return Padding(
      padding: symmetric
          ? padding
          : EdgeInsets.symmetric(
              horizontal: padding.horizontal / 2,
              vertical: padding.vertical / 2,
            ),
      child: child,
    );
  }
}
