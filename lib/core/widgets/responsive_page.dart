import 'package:material_ui/material_ui.dart';

/// Scrollable page body that stays readable on phones, tablets and in
/// landscape by capping the content width. With [onRefresh] it supports
/// pull to refresh (screens also show a visible refresh button).
class ResponsivePage extends StatelessWidget {
  const ResponsivePage({
    super.key,
    required this.child,
    this.maxWidth = 760,
    this.onRefresh,
  });

  final Widget child;
  final double maxWidth;
  final RefreshCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scroll = SingleChildScrollView(
          physics: onRefresh == null
              ? null
              : const AlwaysScrollableScrollPhysics(),
          // Plus the system nav bar inset, which SingleChildScrollView does
          // not add on its own (edge-to-edge Android).
          padding:
              EdgeInsets.all(constraints.maxWidth >= 600 ? 32 : 20) +
              EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: child,
            ),
          ),
        );
        return onRefresh == null
            ? scroll
            : RefreshIndicator(onRefresh: onRefresh!, child: scroll);
      },
    );
  }
}
