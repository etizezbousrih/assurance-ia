import 'dart:math' as math;

import 'package:flutter/material.dart';

const Color kLogoNavy = Color(0xFF0F2D52);
const Color kLogoBlue = Color(0xFF1565C0);

/// Carrosserie, dessinée dans un repère de 200 x 80, voiture tournée vers la droite.
Path _carBodyPath() {
  return Path()
    ..moveTo(6, 58)
    ..lineTo(6, 47)
    ..quadraticBezierTo(6, 41, 13, 39)
    ..lineTo(46, 34)
    ..quadraticBezierTo(56, 14, 74, 13)
    ..lineTo(118, 13)
    ..quadraticBezierTo(136, 14, 150, 33)
    ..lineTo(184, 38)
    ..quadraticBezierTo(196, 41, 196, 50)
    ..lineTo(196, 58)
    ..close();
}

/// Voiture vue de profil. [wheelAngle] fait tourner les roues.
class CarPainter extends CustomPainter {
  final double wheelAngle;
  final Color bodyColor;
  final Color bodyLight;
  final Color windowColor;
  final bool beam;

  const CarPainter({
    this.wheelAngle = 0,
    this.bodyColor = const Color(0xFF1E88E5),
    this.bodyLight = const Color(0xFF64B5F6),
    this.windowColor = const Color(0xFFBBDEFB),
    this.beam = false,
  });

  /// Dessine la voiture dans un repère de 200 x 80.
  static void paintCar(
    Canvas canvas, {
    required double wheelAngle,
    required Color bodyColor,
    required Color bodyLight,
    required Color windowColor,
    bool beam = false,
    bool shadow = true,
  }) {
    if (shadow) {
      canvas.drawOval(
        Rect.fromLTWH(12, 70, 182, 9),
        Paint()..color = const Color(0x40000000),
      );
    }

    if (beam) {
      // Faisceau des phares
      canvas.drawPath(
        Path()
          ..moveTo(196, 43)
          ..lineTo(290, 26)
          ..lineTo(290, 66)
          ..lineTo(196, 50)
          ..close(),
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0x80FFF59D), Color(0x00FFF59D)],
          ).createShader(Rect.fromLTRB(196, 26, 290, 66)),
      );
    }

    // Carrosserie
    canvas.drawPath(
      _carBodyPath(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bodyLight, bodyColor],
        ).createShader(Rect.fromLTRB(0, 13, 200, 58)),
    );

    // Vitres
    final glass = Paint()..color = windowColor;
    canvas.drawPath(
      Path()
        ..moveTo(54, 34)
        ..lineTo(62, 20)
        ..lineTo(87, 20)
        ..lineTo(87, 34)
        ..close(),
      glass,
    );
    canvas.drawPath(
      Path()
        ..moveTo(93, 34)
        ..lineTo(93, 20)
        ..lineTo(115, 20)
        ..lineTo(131, 34)
        ..close(),
      glass,
    );

    // Porte
    canvas.drawLine(
      const Offset(90, 36),
      const Offset(90, 56),
      Paint()
        ..color = const Color(0x55000000)
        ..strokeWidth = 1.4,
    );

    // Feux
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(186, 42, 10, 6),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFFFFF59D),
    );
    canvas.drawRect(
      Rect.fromLTWH(6, 43, 5, 6),
      Paint()..color = const Color(0xFFEF5350),
    );

    // Roues
    final spoke = Paint()
      ..color = const Color(0xFF78909C)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final cx in const [52.0, 148.0]) {
      const cy = 60.0;
      canvas.drawCircle(
        Offset(cx, cy),
        17,
        Paint()..color = const Color(0xFF0B1F3A),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        14,
        Paint()..color = const Color(0xFF1F2933),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        8,
        Paint()..color = const Color(0xFFCFD8DC),
      );
      for (var i = 0; i < 5; i++) {
        final a = wheelAngle + i * 2 * math.pi / 5;
        canvas.drawLine(
          Offset(cx, cy),
          Offset(cx + 7 * math.cos(a), cy + 7 * math.sin(a)),
          spoke,
        );
      }
      canvas.drawCircle(
        Offset(cx, cy),
        2.5,
        Paint()..color = const Color(0xFF455A64),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 80);
    paintCar(
      canvas,
      wheelAngle: wheelAngle,
      bodyColor: bodyColor,
      bodyLight: bodyLight,
      windowColor: windowColor,
      beam: beam,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CarPainter oldDelegate) {
    return oldDelegate.wheelAngle != wheelAngle ||
        oldDelegate.beam != beam ||
        oldDelegate.bodyColor != bodyColor;
  }
}

class _ShieldLogoPainter extends CustomPainter {
  const _ShieldLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width, size.height);

    final shield = Path()
      ..moveTo(0.5, 0.08)
      ..lineTo(0.82, 0.20)
      ..lineTo(0.82, 0.50)
      ..quadraticBezierTo(0.82, 0.78, 0.5, 0.92)
      ..quadraticBezierTo(0.18, 0.78, 0.18, 0.50)
      ..lineTo(0.18, 0.20)
      ..close();
    canvas.drawPath(shield, Paint()..color = Colors.white);

    // Liseré intérieur
    canvas.save();
    canvas.translate(0.5, 0.5);
    canvas.scale(0.90);
    canvas.translate(-0.5, -0.5);
    canvas.drawPath(
      shield,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.012
        ..strokeJoin = StrokeJoin.round
        ..color = kLogoBlue,
    );
    canvas.restore();

    // Voiture au centre du bouclier
    const carWidth = 0.54;
    const k = carWidth / 200;
    canvas.save();
    canvas.translate(0.5 - 100 * k, 0.5 - 40 * k + 0.015);
    canvas.scale(k);
    CarPainter.paintCar(
      canvas,
      wheelAngle: 0.4,
      bodyColor: kLogoNavy,
      bodyLight: const Color(0xFF1B4F8A),
      windowColor: const Color(0xFFBBDEFB),
      shadow: false,
    );
    canvas.restore();

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ShieldLogoPainter oldDelegate) => false;
}

/// Logo de l'application : un bouclier (protection) avec une voiture.
class AppLogo extends StatelessWidget {
  final double size;

  const AppLogo({super.key, this.size = 120});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: const _ShieldLogoPainter(),
    );
  }
}