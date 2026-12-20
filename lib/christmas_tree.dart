import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Keep the phone board in one reading column. Each branch grows with its
/// child, leaving room for long notes, seat numbers and the editor buttons.
class ChristmasBranch extends StatelessWidget {
  const ChristmasBranch({super.key, required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _BranchPainter(index),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          math.max(8, 22 - index * 6),
          index == 0 ? 108 : 38,
          math.max(8, 22 - index * 6),
          0,
        ),
        child: child,
      ),
    ),
  );
}

class _BranchPainter extends CustomPainter {
  const _BranchPainter(this.index);
  final int index;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width / 2, h = s.height, p = Paint();
    c.translate(w, 0);
    final y = index == 0 ? 36.0 : -28.0;
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      for (int i = 5; i >= 1; i--) {
        final b = y + (h - y) * i / 5;
        final x = w * (index == 0 ? .24 + i * .15 : .74 + i * .05);
        c.drawPath(
          Path()
            ..moveTo(-1, y)
            ..quadraticBezierTo(x * .36, b - 42, x, b)
            ..quadraticBezierTo(x * .63, b + 12, -1, b + 10)
            ..close(),
          p
            ..color = i.isOdd
                ? const Color(0xff146050)
                : const Color(0xff0d4e46),
        );
      }
      final top = index == 0 ? 88.0 : 16.0;
      final wire = Path()
        ..moveTo(0, top + 9)
        ..quadraticBezierTo(w * .54, top + 11, w * .96, top - 7);
      c.drawPath(
        wire,
        p
          ..color = const Color(0xffffcd75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      p.style = PaintingStyle.fill;
      for (int j = 1; j <= 8; j++) {
        final t = j / 8, o = Offset(w * .96 * t, top + 9 + 4 * t - 20 * t * t);
        c.drawCircle(o, 7, p..color = const Color(0x42ffd470));
        c.drawCircle(o, 3, p..color = const Color(0xffffedb5));
        if (j % 3 == 2) {
          c.drawCircle(
            o + const Offset(0, 10),
            6,
            p..color = const Color(0xffda3541),
          );
          c.drawCircle(
            o + const Offset(-2, 8),
            1.6,
            p..color = const Color(0xffffe8b4),
          );
        }
      }
      c.restore();
    }
    if (index == 0) {
      final star = Path();
      for (int i = 0; i < 10; i++) {
        final o =
            const Offset(0, 38) +
            Offset.fromDirection((i / 5 - .5) * math.pi, i.isEven ? 32 : 15);
        if (i == 0) {
          star.moveTo(o.dx, o.dy);
        } else {
          star.lineTo(o.dx, o.dy);
        }
      }
      c.drawPath(star..close(), p..color = const Color(0xffffcd65));
    }
  }

  @override
  bool shouldRepaint(_BranchPainter old) => old.index != index;
}
