import 'package:flutter/material.dart';

import '../../../../app/theme/app_spacing.dart';

/// Google sign-in button.
///
/// Follows Google's branding guidance — white surface, grey border, the
/// four-colour mark and the wording "Sign in with Google" — drawn with a
/// `CustomPainter` so no logo asset has to be bundled and relicensed.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    required this.onPressed,
    this.isBusy = false,
    super.key,
  });

  final VoidCallback? onPressed;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onPressed != null && !isBusy;

    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Sign in with Google',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        elevation: enabled ? 1 : 0,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: const Color(0xFFDADCE0)),
            ),
            child: Center(
              child: isBusy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Color(0xFF4285F4),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CustomPaint(painter: _GoogleMarkPainter()),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Text(
                          'Sign in with Google',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: enabled
                                ? const Color(0xFF3C4043)
                                : const Color(0xFF9AA0A6),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Google "G", drawn as four arcs plus the horizontal bar.
class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  static const Color _blue = Color(0xFF4285F4);
  static const Color _red = Color(0xFFEA4335);
  static const Color _yellow = Color(0xFFFBBC05);
  static const Color _green = Color(0xFF34A853);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.23;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    // Degrees, clockwise from 3 o'clock.
    void arc(double startDeg, double sweepDeg, Color color) {
      canvas.drawArc(
        rect,
        startDeg * 3.1415926535 / 180,
        sweepDeg * 3.1415926535 / 180,
        false,
        paint..color = color,
      );
    }

    arc(-50, -78, _red); // top right to top left
    arc(-128, -92, _yellow); // left side
    arc(140, 75, _green); // bottom
    arc(-50, 52, _blue); // right side

    // The bar through the middle of the right-hand side.
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.5,
        size.height * 0.42,
        size.width * 0.5 - stroke * 0.4,
        stroke * 0.92,
      ),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(_GoogleMarkPainter oldDelegate) => false;
}
