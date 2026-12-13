import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/app_logo.dart';

/// Écran d'ouverture : une voiture sportive de profil type BMW traverse la
/// route, le logo et le nom apparaissent, puis la page [next] s'ouvre en
/// fondu. Un appui n'importe où passe directement à la suite.
class SplashScreen extends StatefulWidget {
  final Widget next;
  final Duration duration;

  const SplashScreen({
    super.key,
    required this.next,
    this.duration = const Duration(milliseconds: 3800),
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _goNext();
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goNext() {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (context, animation, secondaryAnimation) => widget.next,
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  /// Avancement (0 à 1) de [t] entre [from] et [to].
  double _step(
    double t,
    double from,
    double to, [
    Curve curve = Curves.linear,
  ]) {
    final raw = ((t - from) / (to - from)).clamp(0.0, 1.0).toDouble();
    return curve.transform(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLogoNavy,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _goNext,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) => _buildScene(context),
        ),
      ),
    );
  }

  Widget _buildScene(BuildContext context) {
    final media = MediaQuery.of(context);
    final w = media.size.width;
    final h = media.size.height;
    final t = _controller.value;

    final roadTop = h * 0.64;
    final roadHeight = h * 0.14;

    // Voiture type BMW : capot long, ligne sportive, roues qui tournent
    final carW = math.min(w * 0.52, 235.0);
    final carH = carW * 0.36;
    final drive = _step(t, 0.04, 0.74, Curves.easeInOut);
    final carX = -carW * 1.1 + drive * (w + carW * 1.5);
    final wheelRadius = carH * 0.24;
    final wheelAngle = carX / wheelRadius;
    final bounce = drive > 0 && drive < 1 ? math.sin(t * 170) * 0.9 : 0.0;
    final carY = roadTop + roadHeight * 0.54 - carH * 0.78 + bounce;

    // Logo, titre, slogan
    final logoOpacity = _step(t, 0.12, 0.34, Curves.easeOut);
    final logoScale = 0.6 + 0.4 * _step(t, 0.12, 0.42, Curves.easeOutBack);
    final titleOpacity = _step(t, 0.34, 0.56, Curves.easeOut);
    final taglineOpacity = _step(t, 0.50, 0.70, Curves.easeOut);

    final logoSize = math.min(w * 0.42, 190.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF071A33),
                  Color(0xFF0F2D52),
                  Color(0xFF1565C0),
                ],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: CustomPaint(
            painter: _SkylinePainter(offset: t * 160, baseY: roadTop),
          ),
        ),
        Positioned.fill(
          child: CustomPaint(
            painter: _RoadPainter(
              offset: t * 1100,
              top: roadTop,
              height: roadHeight,
            ),
          ),
        ),
        Positioned(
          left: carX,
          top: carY,
          width: carW,
          height: carH,
          child: CustomPaint(
            painter: _BmwStyleCarPainter(wheelAngle: wheelAngle, beam: true),
          ),
        ),
        Positioned(
          top: h * 0.13,
          left: 0,
          right: 0,
          child: Column(
            children: [
              Opacity(
                opacity: logoOpacity,
                child: Transform.scale(
                  scale: logoScale,
                  child: Container(
                    width: logoSize,
                    height: logoSize,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black38,
                          blurRadius: 16,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Image.asset(
                        'assets/logo.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Opacity(
                opacity: titleOpacity,
                child: Transform.translate(
                  offset: Offset(0, (1 - titleOpacity) * 14),
                  child: const Text(
                    'Assurance Auto IA',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Opacity(
                opacity: taglineOpacity,
                child: const Text(
                  'Votre assurance auto, simple et intelligente',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: w * 0.3,
          right: w * 0.3,
          bottom: 36 + media.padding.bottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: t,
                  minHeight: 4,
                  color: Colors.white,
                  backgroundColor: Colors.white24,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Appuyez pour passer',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Berline sportive de profil inspirée des lignes BMW (capot long, double
/// calandre avant, pli latéral, phares LED et jantes qui tournent).
class _BmwStyleCarPainter extends CustomPainter {
  final double wheelAngle;
  final bool beam;

  const _BmwStyleCarPainter({required this.wheelAngle, this.beam = true});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final wheelRadius = h * 0.24;
    final wheelY = h - wheelRadius * 0.92;
    final frontWheelX = w * 0.75;
    final backWheelX = w * 0.24;

    // Faisceau LED avant
    if (beam) {
      final beamPath = Path()
        ..moveTo(w * 0.96, h * 0.50)
        ..lineTo(w * 1.48, h * 0.30)
        ..lineTo(w * 1.48, h * 0.74)
        ..close();
      final beamRect = Rect.fromLTWH(w * 0.96, h * 0.30, w * 0.52, h * 0.44);
      canvas.drawPath(
        beamPath,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0x66E3F2FD), Color(0x00E3F2FD)],
          ).createShader(beamRect),
      );
    }

    // Ombre portée sous le châssis
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h - 1),
        width: w * 0.86,
        height: h * 0.12,
      ),
      Paint()..color = const Color(0x66000000),
    );

    // Toit profilé type coupé / berline sportive
    final roofPath = Path()
      ..moveTo(w * 0.23, h * 0.46)
      ..lineTo(w * 0.37, h * 0.14)
      ..quadraticBezierTo(w * 0.42, h * 0.08, w * 0.52, h * 0.08)
      ..lineTo(w * 0.64, h * 0.08)
      ..quadraticBezierTo(w * 0.70, h * 0.08, w * 0.76, h * 0.44)
      ..close();
    canvas.drawPath(roofPath, Paint()..color = const Color(0xFFF4F7FB));

    // Vitres avec remontée arrière type Hofmeister kink
    final rearWindow = Path()
      ..moveTo(w * 0.28, h * 0.43)
      ..lineTo(w * 0.39, h * 0.16)
      ..lineTo(w * 0.50, h * 0.16)
      ..lineTo(w * 0.50, h * 0.43)
      ..close();
    canvas.drawPath(rearWindow, Paint()..color = const Color(0xFF102A43));

    final frontWindow = Path()
      ..moveTo(w * 0.53, h * 0.43)
      ..lineTo(w * 0.53, h * 0.16)
      ..lineTo(w * 0.64, h * 0.16)
      ..quadraticBezierTo(w * 0.68, h * 0.16, w * 0.72, h * 0.43)
      ..close();
    canvas.drawPath(frontWindow, Paint()..color = const Color(0xFF102A43));

    // Carrosserie : capot long et nez plongeant
    final bodyPath = Path()
      ..moveTo(w * 0.04, h * 0.52)
      ..quadraticBezierTo(w * 0.04, h * 0.42, w * 0.14, h * 0.41)
      ..lineTo(w * 0.88, h * 0.39)
      ..quadraticBezierTo(w * 0.97, h * 0.40, w * 0.98, h * 0.54)
      ..lineTo(w * 0.96, h * 0.74)
      ..lineTo(w * 0.06, h * 0.74)
      ..close();
    canvas.drawPath(bodyPath, Paint()..color = Colors.white);

    // Double calandre ("haricots") stylisée sur l'avant droit
    final grillePaint = Paint()..color = const Color(0xFF102A43);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.935, h * 0.44, w * 0.022, h * 0.085),
        Radius.circular(w * 0.008),
      ),
      grillePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.962, h * 0.44, w * 0.022, h * 0.085),
        Radius.circular(w * 0.008),
      ),
      grillePaint,
    );

    // Ligne de caractère latérale + liseré bleu / rouge sport
    canvas.drawLine(
      Offset(w * 0.10, h * 0.53),
      Offset(w * 0.91, h * 0.46),
      Paint()
        ..color = const Color(0xFF1565C0)
        ..strokeWidth = 2.0,
    );
    canvas.drawLine(
      Offset(w * 0.16, h * 0.71),
      Offset(w * 0.88, h * 0.71),
      Paint()
        ..color = const Color(0xFFD32F2F)
        ..strokeWidth = 1.6,
    );

    // Phare LED effilé à l'avant et feu arrière rouge
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.89, h * 0.43, w * 0.05, h * 0.055),
        Radius.circular(h * 0.02),
      ),
      Paint()..color = const Color(0xFF80D8FF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.045, h * 0.45, w * 0.04, h * 0.07),
        Radius.circular(h * 0.02),
      ),
      Paint()..color = const Color(0xFFFF1744),
    );

    // Passages de roues sombres
    final archPaint = Paint()..color = const Color(0xFF1F2933);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(backWheelX, wheelY), radius: wheelRadius * 1.12),
      math.pi,
      math.pi,
      false,
      archPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(frontWheelX, wheelY), radius: wheelRadius * 1.12),
      math.pi,
      math.pi,
      false,
      archPaint,
    );

    // Jantes alliage en rotation
    _drawAlloyWheel(canvas, backWheelX, wheelY, wheelRadius, wheelAngle);
    _drawAlloyWheel(canvas, frontWheelX, wheelY, wheelRadius, wheelAngle);
  }

  void _drawAlloyWheel(
    Canvas canvas,
    double cx,
    double cy,
    double radius,
    double angle,
  ) {
    canvas.drawCircle(
      Offset(cx, cy),
      radius,
      Paint()..color = const Color(0xFF0B111E),
    );
    canvas.drawCircle(
      Offset(cx, cy),
      radius * 0.72,
      Paint()..color = const Color(0xFFCFD8DC),
    );
    canvas.drawCircle(
      Offset(cx, cy),
      radius * 0.25,
      Paint()..color = const Color(0xFF0F2D52),
    );

    final spokePaint = Paint()
      ..color = const Color(0xFF263238)
      ..strokeWidth = 2.0;
    for (var i = 0; i < 5; i++) {
      final a = angle + i * (2 * math.pi / 5);
      canvas.drawLine(
        Offset(cx + math.cos(a) * radius * 0.25, cy + math.sin(a) * radius * 0.25),
        Offset(cx + math.cos(a) * radius * 0.70, cy + math.sin(a) * radius * 0.70),
        spokePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BmwStyleCarPainter oldDelegate) =>
      oldDelegate.wheelAngle != wheelAngle || oldDelegate.beam != beam;
}

/// Silhouette d'immeubles qui défile lentement derrière la route.
class _SkylinePainter extends CustomPainter {
  final double offset;
  final double baseY;

  const _SkylinePainter({required this.offset, required this.baseY});

  static const List<double> _heights = [
    60,
    95,
    70,
    130,
    85,
    110,
    65,
    150,
    90,
    75,
    120,
    80,
  ];
  static const List<double> _widths = [
    38,
    46,
    34,
    52,
    40,
    44,
    36,
    56,
    42,
    38,
    48,
    40,
  ];
  static const double _gap = 6;

  @override
  void paint(Canvas canvas, Size size) {
    var tile = 0.0;
    for (final width in _widths) {
      tile += width + _gap;
    }
    final fill = Paint()..color = const Color(0xCC0A2447);
    final lit = Paint()..color = const Color(0x66FFEB3B);

    var x = -(offset % tile);
    var i = 0;
    while (x < size.width) {
      final bw = _widths[i % _widths.length];
      final bh = _heights[i % _heights.length];
      canvas.drawRect(Rect.fromLTWH(x, baseY - bh, bw, bh), fill);
      for (var row = 0; row < bh ~/ 16; row++) {
        for (var col = 0; col < 3; col++) {
          if ((i + row * 2 + col) % 3 == 0) {
            canvas.drawRect(
              Rect.fromLTWH(
                x + 6 + col * 11,
                baseY - bh + 8 + row * 16.0,
                5,
                7,
              ),
              lit,
            );
          }
        }
      }
      x += bw + _gap;
      i++;
    }
  }

  @override
  bool shouldRepaint(covariant _SkylinePainter oldDelegate) =>
      oldDelegate.offset != offset || oldDelegate.baseY != baseY;
}

/// Route avec bords et lignes blanches qui défilent.
class _RoadPainter extends CustomPainter {
  final double offset;
  final double top;
  final double height;

  const _RoadPainter({
    required this.offset,
    required this.top,
    required this.height,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, top, size.width, height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B3A42), Color(0xFF1F2A30)],
        ).createShader(rect),
    );

    final edge = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(0, top + 3), Offset(size.width, top + 3), edge);
    canvas.drawLine(
      Offset(0, top + height - 3),
      Offset(size.width, top + height - 3),
      edge,
    );

    final dash = Paint()
      ..color = const Color(0xDDFFFFFF)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const dashLength = 40.0;
    const period = dashLength + 34.0;
    final y = top + height / 2;
    var x = -(offset % period);
    while (x < size.width) {
      canvas.drawLine(Offset(x, y), Offset(x + dashLength, y), dash);
      x += period;
    }
  }

  @override
  bool shouldRepaint(covariant _RoadPainter oldDelegate) =>
      oldDelegate.offset != offset ||
      oldDelegate.top != top ||
      oldDelegate.height != height;
}