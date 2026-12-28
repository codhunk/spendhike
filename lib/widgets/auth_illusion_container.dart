import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/responsive_utils.dart';

/// Lightweight, high-performance background with subtle soft radial accents.
/// Eliminates continuous 60fps tickers and expensive BackdropFilter Gaussian blurs
/// so forms render and scroll at a locked 60/120fps on all devices.
class AuthIllusionBackground extends StatelessWidget {
  final Widget child;

  const AuthIllusionBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.of(context);
    final isDark = colors.isDark;

    return Stack(
      children: [
        // Static GPU-friendly gradient background isolated in a RepaintBoundary
        Positioned.fill(
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [
                          Color(0xFF0B1120),
                          Color(0xFF0F172A),
                          Color(0xFF131D35),
                        ]
                      : const [
                          Color(0xFFF8FAFC),
                          Color(0xFFEFF6FF),
                          Color(0xFFF1F5F9),
                        ],
                ),
              ),
              child: CustomPaint(
                painter: _SubtleAccentPainter(
                  primaryColor: colors.primary.withValues(alpha: isDark ? 0.12 : 0.07),
                  secondaryColor: const Color(0xFF06B6D4).withValues(alpha: isDark ? 0.08 : 0.05),
                ),
              ),
            ),
          ),
        ),
        // Foreground Content
        SafeArea(child: child),
      ],
    );
  }
}

class _SubtleAccentPainter extends CustomPainter {
  final Color primaryColor;
  final Color secondaryColor;

  const _SubtleAccentPainter({
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final topOrbRect = Rect.fromCircle(
      center: Offset(size.width * 0.15, size.height * 0.12),
      radius: size.shortestSide * 0.45,
    );
    final bottomOrbRect = Rect.fromCircle(
      center: Offset(size.width * 0.85, size.height * 0.85),
      radius: size.shortestSide * 0.45,
    );

    canvas.drawCircle(
      topOrbRect.center,
      topOrbRect.width / 2,
      Paint()
        ..shader = RadialGradient(
          colors: [primaryColor, primaryColor.withValues(alpha: 0)],
        ).createShader(topOrbRect),
    );

    canvas.drawCircle(
      bottomOrbRect.center,
      bottomOrbRect.width / 2,
      Paint()
        ..shader = RadialGradient(
          colors: [secondaryColor, secondaryColor.withValues(alpha: 0)],
        ).createShader(bottomOrbRect),
    );
  }

  @override
  bool shouldRepaint(covariant _SubtleAccentPainter oldDelegate) =>
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor;
}

/// Clean, fast, responsive surface card for authentication forms.
class AuthIllusionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const AuthIllusionCard({
    super.key,
    required this.child,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.of(context);
    final isCompact = ResponsiveUtils.isCompact(context);
    final effectivePadding = padding ??
        EdgeInsets.symmetric(
          horizontal: isCompact ? 16 : 24,
          vertical: isCompact ? 16 : 22,
        );

    return Container(
      padding: effectivePadding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.border,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: colors.isDark ? 0.3 : 0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}
