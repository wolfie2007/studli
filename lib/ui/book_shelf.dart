import 'package:flutter/material.dart';

class BookLiftShadow extends CustomPainter {
  final double lift;
  final Color color;
  final double topInset;
  BookLiftShadow(this.lift, this.color, [this.topInset = 0]);
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(32, 8 + topInset, size.width - 32, size.height - 8),
          const Radius.circular(5),
        ),
      );
    canvas.drawShadow(path, color.withValues(alpha: .22), 8 * lift, true);
  }

  @override
  bool shouldRepaint(BookLiftShadow old) =>
      lift != old.lift || color != old.color || topInset != old.topInset;
}

/// The sliver owns the moving gap and edge auto-scroll. UI/store changes never
/// synthesize a second set of drag positions after a frame has been painted.
class BookShelf extends StatelessWidget {
  final GlobalKey<SliverReorderableListState> reorderKey;
  final ScrollController? scrollController;
  final EdgeInsets padding;
  final Widget header, footer;
  final List<Widget> children;
  final ReorderCallback onReorderItem;
  final ValueChanged<int> onReorderStart, onReorderEnd;
  final ReorderItemProxyDecorator proxyDecorator;
  final PointerDownEventListener onPointerDown;
  final PointerMoveEventListener onPointerMove;
  final VoidCallback onCancel;
  const BookShelf({
    super.key,
    required this.reorderKey,
    this.scrollController,
    required this.padding,
    required this.header,
    required this.footer,
    required this.children,
    required this.onReorderItem,
    required this.onReorderStart,
    required this.onReorderEnd,
    required this.proxyDecorator,
    required this.onPointerDown,
    required this.onPointerMove,
    required this.onCancel,
  });
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: onPointerDown,
    onPointerMove: onPointerMove,
    onPointerCancel: (_) => onCancel(),
    child: CustomScrollView(
      controller: scrollController,
      slivers: [
        SliverToBoxAdapter(child: header),
        SliverReorderableList(
          key: reorderKey,
          itemCount: children.length,
          itemBuilder: (context, index) => children[index],
          onReorderItem: onReorderItem,
          onReorderStart: onReorderStart,
          onReorderEnd: onReorderEnd,
          proxyDecorator: proxyDecorator,
          findChildIndexCallback: (key) {
            final index = children.indexWhere((child) => child.key == key);
            return index < 0 ? null : index;
          },
        ),
        SliverToBoxAdapter(child: footer),
        SliverToBoxAdapter(child: SizedBox(height: padding.bottom)),
      ],
    ),
  );
}
