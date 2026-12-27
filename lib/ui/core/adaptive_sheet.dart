import 'package:material_ui/material_ui.dart';

/// Shows a slide-in right drawer on wide desktop screens and a draggable bottom
/// sheet on compact screens.
Future<T?> showAdaptiveSideSheet<T>(
  BuildContext context, {
  required String barrierLabel,
  required double desktopWidth,
  double mobileInitialSize = 0.78,
  double mobileMinSize = 0.48,
  double mobileMaxSize = 0.94,
  required Widget Function(
    BuildContext sheetContext,
    bool isSideDrawer,
    ScrollController? scrollController,
  )
  builder,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= 780;
  if (isWide) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: barrierLabel,
      barrierColor: Colors.black.withValues(alpha: 0.28),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, _, _) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: desktopWidth,
            height: double.infinity,
            child: builder(ctx, true, null),
          ),
        ),
      ),
      transitionBuilder: (_, anim, _, child) {
        final offset = Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut));
        return SlideTransition(position: offset, child: child);
      },
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: mobileInitialSize,
      minChildSize: mobileMinSize,
      maxChildSize: mobileMaxSize,
      expand: false,
      builder: (_, scrollCtrl) => builder(ctx, false, scrollCtrl),
    ),
  );
}
