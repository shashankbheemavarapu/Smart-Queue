import 'package:flutter/material.dart';
import 'breakpoints.dart';

/// Centers [child] within a maximum width (1200 for content, 480 for forms)
/// and applies responsive horizontal padding (16 mobile, 24 tablet, 32 desktop).
class ResponsiveCenter extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final bool applyHorizontalPadding;

  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = 1200.0,
    this.padding,
    this.applyHorizontalPadding = true,
  });

  const ResponsiveCenter.form({
    super.key,
    required this.child,
    this.maxWidth = 480.0,
    this.padding,
    this.applyHorizontalPadding = true,
  });

  @override
  Widget build(BuildContext context) {
    final horizontal = applyHorizontalPadding
        ? context.responsiveHorizontalPadding
        : 0.0;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding ?? EdgeInsets.symmetric(horizontal: horizontal),
          child: child,
        ),
      ),
    );
  }
}

/// Adaptive grid powered by [SliverGridDelegateWithMaxCrossAxisExtent].
class ResponsiveGrid extends StatelessWidget {
  final List<Widget>? children;
  final IndexedWidgetBuilder? itemBuilder;
  final int? itemCount;
  final double maxCrossAxisExtent;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final double childAspectRatio;
  final double? mainAxisExtent;
  final EdgeInsetsGeometry? padding;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  const ResponsiveGrid({
    super.key,
    required List<Widget> this.children,
    this.maxCrossAxisExtent = 340.0,
    this.mainAxisSpacing = 16.0,
    this.crossAxisSpacing = 16.0,
    this.childAspectRatio = 1.0,
    this.mainAxisExtent,
    this.padding,
    this.shrinkWrap = true,
    this.physics = const NeverScrollableScrollPhysics(),
  })  : itemBuilder = null,
        itemCount = null;

  const ResponsiveGrid.builder({
    super.key,
    required IndexedWidgetBuilder this.itemBuilder,
    required int this.itemCount,
    this.maxCrossAxisExtent = 340.0,
    this.mainAxisSpacing = 16.0,
    this.crossAxisSpacing = 16.0,
    this.childAspectRatio = 1.0,
    this.mainAxisExtent,
    this.padding,
    this.shrinkWrap = true,
    this.physics = const NeverScrollableScrollPhysics(),
  }) : children = null;

  @override
  Widget build(BuildContext context) {
    final delegate = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: maxCrossAxisExtent,
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
      childAspectRatio: childAspectRatio,
      mainAxisExtent: mainAxisExtent,
    );

    if (itemBuilder != null && itemCount != null) {
      return GridView.builder(
        padding: padding ?? EdgeInsets.zero,
        shrinkWrap: shrinkWrap,
        physics: physics,
        gridDelegate: delegate,
        itemCount: itemCount,
        itemBuilder: itemBuilder!,
      );
    }

    return GridView(
      padding: padding ?? EdgeInsets.zero,
      shrinkWrap: shrinkWrap,
      physics: physics,
      gridDelegate: delegate,
      children: children ?? const [],
    );
  }
}

/// Shows a modal bottom sheet on mobile and a centered Dialog (maxWidth 520)
/// on tablet/desktop.
Future<T?> showAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 520.0,
  bool isScrollControlled = true,
  Color? backgroundColor,
}) {
  if (context.isMobile) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      backgroundColor: backgroundColor ?? Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: builder,
    );
  }

  return showDialog<T>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: backgroundColor ?? Theme.of(dialogContext).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.85,
        ),
        child: SingleChildScrollView(
          child: builder(dialogContext),
        ),
      ),
    ),
  );
}

/// Wraps interactive cards/buttons with pointer cursor and subtle elevation on desktop hover.
class ResponsiveHoverCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;

  const ResponsiveHoverCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
  });

  @override
  State<ResponsiveHoverCard> createState() => _ResponsiveHoverCardState();
}

class _ResponsiveHoverCardState extends State<ResponsiveHoverCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final enableHover = !context.isMobile;
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: enableHover ? (_) => setState(() => _isHovered = true) : null,
      onExit: enableHover ? (_) => setState(() => _isHovered = false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: enableHover && _isHovered
            ? (Matrix4.identity()..translateByDouble(0.0, -2.0, 0.0, 1.0))
            : Matrix4.identity(),
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          boxShadow: enableHover && _isHovered
              ? [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: widget.onTap != null
            ? GestureDetector(
                onTap: widget.onTap,
                child: widget.child,
              )
            : widget.child,
      ),
    );
  }
}

/// Shows a visible [Scrollbar] on desktop/web viewports while keeping mobile clean.
class DesktopScrollbar extends StatelessWidget {
  final Widget child;
  final ScrollController? controller;

  const DesktopScrollbar({
    super.key,
    required this.child,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    if (!context.isDesktop) return child;
    return Scrollbar(
      controller: controller,
      thumbVisibility: true,
      child: child,
    );
  }
}
