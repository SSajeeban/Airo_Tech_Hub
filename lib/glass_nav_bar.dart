import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

/// ஒரு tab-இன் தரவு. (பழைய வடிவமே; Admin + Member இரண்டிலும் மாற்றம் தேவையில்லை.)
class GlassNavItem {
  const GlassNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badge = false,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool badge;
}

/// கண்ணாடி pill bar: தேர்ந்த tab-இன் மேலே வட்டக் குமிழி (bubble),
/// bar-இன் மேல் விளிம்பில் மென்மையான பள்ளம் (dip). tab மாறும்போது
/// குமிழியும் பள்ளமும் சேர்ந்து நகரும்.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onTap,
    this.activeColor = const Color(0xFF1B9A85),
  });

  final List<GlassNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onTap;
  final Color activeColor;

  static const double _barHeight = 56;
  static const double _bubbleSize = 48;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final n = items.length;
    final hasSel = selectedIndex >= 0 && selectedIndex < n;
    final target = (hasSel ? selectedIndex : 0).toDouble();

    final inactive = isDark
        ? Colors.white.withValues(alpha: 0.88)
        : const Color(0xFF1F2937).withValues(alpha: 0.80);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: SizedBox(
          height: _barHeight + 28,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: target),
            duration: const Duration(milliseconds: 560),
            curve: Curves.easeInOutCubic,
            builder: (context, pos, _) {
              return LayoutBuilder(
                builder: (context, c) {
                  final tabW = c.maxWidth / n;
                  final cx = (pos + 0.5) * tabW;

                  // குமிழிக்குள் icon: குமிழி இலக்கை அடையும்போது மட்டும் தெரியும்.
                  final near = (1 - (pos - selectedIndex).abs())
                      .clamp(0.0, 1.0)
                      .toDouble();
                  final bubbleIconOpacity = near * near;

                  final baseColor = Color.lerp(
                    activeColor,
                    Colors.black,
                    isDark ? 0.50 : 0.12,
                  )!;
                  final lightColor = Color.lerp(
                    activeColor,
                    Colors.black,
                    isDark ? 0.25 : 0.0,
                  )!;

                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // 1) கண்ணாடி (blur + மெல்லிய நிறம்)
                      Positioned(top: 28, left: 0, right: 0, bottom: 0,
                        child: ClipPath(
                          clipper: _BarClipper(cx: cx, dip: hasSel),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: isDark
                                      ? [
                                          Colors.white.withValues(alpha: 0.16),
                                          Colors.white.withValues(alpha: 0.05),
                                        ]
                                      : [
                                          Colors.white.withValues(alpha: 0.80),
                                          Colors.white.withValues(alpha: 0.55),
                                        ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // 2) விளிம்புக் கோடு + மெல்லிய ஒளி
                      Positioned(top: 28, left: 0, right: 0, bottom: 0,
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _OutlinePainter(
                              cx: cx,
                              dip: hasSel,
                              isDark: isDark,
                              glow: activeColor,
                            ),
                          ),
                        ),
                      ),
                      // 3) icon-கள் (தேர்ந்ததன் மேல் குமிழி வரும்போது மறையும்)
                      Positioned(top: 28, left: 0, right: 0, bottom: 0,
                        child: Row(
                          children: [
                            for (var i = 0; i < n; i++)
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  selected: i == selectedIndex,
                                  label: items[i].label,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => onTap(i),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      alignment: Alignment.center,
                                      children: [
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Opacity(
                                              opacity: hasSel
                                                  ? (pos - i)
                                                        .abs()
                                                        .clamp(0.0, 1.0)
                                                        .toDouble()
                                                  : 1.0,
                                              child: Icon(
                                                items[i].icon,
                                                size: 24,
                                                color: inactive,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              items[i].label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: inactive,
                                                fontSize: 10,
                                                height: 1,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (items[i].badge &&
                                            i != selectedIndex)
                                          const Positioned(
                                            right: 12,
                                            top: 4,
                                            child: _BadgeDot(),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      // 4) மிதக்கும் குமிழி
                      if (hasSel)
                        Positioned(
                          left: cx - _bubbleSize / 2,
                          top: 0,
                          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onTap(selectedIndex),
                            child: Container(
                              width: _bubbleSize,
                              height: _bubbleSize,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  center: const Alignment(-0.3, -0.4),
                                  radius: 0.95,
                                  colors: [lightColor, baseColor],
                                ),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: activeColor.withValues(alpha: 0.40),
                                    blurRadius: 14,
                                    spreadRadius: 0.5,
                                  ),
                                ],
                              ),
                              child: Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.center,
                                children: [
                                  Opacity(
                                    opacity: bubbleIconOpacity,
                                    child: Icon(
                                      items[selectedIndex].activeIcon,
                                      size: 24,
                                      color: Colors.white,
                                    ),
                                  ),
                                  if (items[selectedIndex].badge)
                                    const Align(
                                      alignment: Alignment(0.75, -0.75),
                                      child: _BadgeDot(),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BadgeDot extends StatelessWidget {
  const _BadgeDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: const BoxDecoration(
        color: Color(0xFFEF4444),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// bar வடிவம்: முழு வட்ட முனை pill; `dip` true என்றால் cx இடத்தில் மென்மையான பள்ளம்.
Path _barPath(Size s, double cx, bool dip) {
  final bar = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Offset.zero & s,
        Radius.circular(s.height / 2),
      ),
    );
  if (!dip) return bar;

  const a = 46.0; // பள்ளத்தின் அரை அகலம்
  const depth = 24.0; // பள்ளத்தின் ஆழம்
  final cut = Path()
    ..moveTo(cx - a, -1)
    ..cubicTo(cx - a + 24, -1, cx - 26, depth, cx, depth)
    ..cubicTo(cx + 26, depth, cx + a - 24, -1, cx + a, -1)
    ..lineTo(cx + a, -60)
    ..lineTo(cx - a, -60)
    ..close();
  return Path.combine(PathOperation.difference, bar, cut);
}

class _BarClipper extends CustomClipper<Path> {
  _BarClipper({required this.cx, required this.dip});

  final double cx;
  final bool dip;

  @override
  Path getClip(Size size) => _barPath(size, cx, dip);

  @override
  bool shouldReclip(covariant _BarClipper old) =>
      old.cx != cx || old.dip != dip;
}

class _OutlinePainter extends CustomPainter {
  _OutlinePainter({
    required this.cx,
    required this.dip,
    required this.isDark,
    required this.glow,
  });

  final double cx;
  final bool dip;
  final bool isDark;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _barPath(size, cx, dip);
    final rect = Offset.zero & size;

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = glow.withValues(alpha: isDark ? 0.22 : 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(path, glowPaint);

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.60),
                Colors.white.withValues(alpha: 0.14),
                Colors.white.withValues(alpha: 0.38),
              ]
            : [
                Colors.white.withValues(alpha: 0.95),
                Colors.black.withValues(alpha: 0.16),
                Colors.white.withValues(alpha: 0.90),
              ],
      ).createShader(rect);
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _OutlinePainter old) =>
      old.cx != cx ||
      old.dip != dip ||
      old.isDark != isDark ||
      old.glow != glow;
}
