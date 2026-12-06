import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Coordonnées géographiques (latitude, longitude en degrés)
class GeoCoord {
  final double lat;
  final double lon;
  const GeoCoord(this.lat, this.lon);
}

/// Port historique réel affiché sur le globe 3D
class GlobePort {
  final String name;
  final GeoCoord coord;
  final bool isAfrica;
  const GlobePort(this.name, this.coord, {required this.isAfrica});
}

/// Expédition active animée en 3D sur le globe (données réelles SlaveVoyages)
class GlobeVoyageArc {
  final String id;
  final String vesselName;
  final String flag;
  final String flagKey; // portugal, uk, france, spain, other
  final Color arcColor;
  final String embarkPort;
  final String disembarkPort;
  final int year;
  final int embarked;
  final int disembarked;
  final double mortality;
  final int durationDays;
  final GeoCoord origin;
  final GeoCoord dest;
  final bool coordinatesEstimated;
  double progress; // 0.0 -> 1.0
  final double speed;
  final double arcHeight; // élévation balistique 3D au-dessus de la sphère

  GlobeVoyageArc({
    required this.id,
    required this.vesselName,
    required this.flag,
    required this.flagKey,
    required this.arcColor,
    required this.embarkPort,
    required this.disembarkPort,
    required this.year,
    required this.embarked,
    required this.disembarked,
    required this.mortality,
    required this.durationDays,
    required this.origin,
    required this.dest,
    this.coordinatesEstimated = false,
    required this.progress,
    required this.speed,
    required this.arcHeight,
  });
}

/// Point projeté en 3D orthographique sur le canvas
class _ProjectedPoint {
  final Offset offset;
  final double z; // > 0 = face visible de la sphère
  const _ProjectedPoint(this.offset, this.z);
}

/// Globe orthographique avec les côtes, ports et traversées documentés.
class AtlanticGlobePainter extends CustomPainter {
  final List<GlobeVoyageArc> arcs;
  final GlobeVoyageArc? selectedArc;
  final double centerLat; // degrés
  final double centerLon; // degrés
  final int currentYear;
  final double zoom;

  AtlanticGlobePainter({
    required this.arcs,
    required this.selectedArc,
    required this.centerLat,
    required this.centerLon,
    required this.currentYear,
    this.zoom = 1.0,
  });

  static const double _deg2Rad = math.pi / 180.0;

  /// Ports majeurs affichés sur le globe
  static const List<GlobePort> keyPorts = [
    GlobePort('Gorée', GeoCoord(14.67, -17.40), isAfrica: true),
    GlobePort('Elmina', GeoCoord(5.08, -1.35), isAfrica: true),
    GlobePort('Ouidah', GeoCoord(6.36, 2.09), isAfrica: true),
    GlobePort('Calabar', GeoCoord(4.95, 8.32), isAfrica: true),
    GlobePort('Luanda', GeoCoord(-8.84, 13.23), isAfrica: true),
    GlobePort('Benguela', GeoCoord(-12.58, 13.41), isAfrica: true),
    GlobePort('La Havane', GeoCoord(23.11, -82.37), isAfrica: false),
    GlobePort('Cap-Français', GeoCoord(19.76, -72.20), isAfrica: false),
    GlobePort('Kingston', GeoCoord(17.97, -76.79), isAfrica: false),
    GlobePort('Barbade', GeoCoord(13.10, -59.61), isAfrica: false),
    GlobePort('Salvador', GeoCoord(-12.97, -38.50), isAfrica: false),
    GlobePort('Rio', GeoCoord(-22.91, -43.17), isAfrica: false),
    GlobePort('Charleston', GeoCoord(32.78, -79.93), isAfrica: false),
  ];

  // Polygones géographiques réalistes (lat, lon) pour le bassin Atlantique (Afrique, Europe, Amériques, Caraïbes)
  static const List<List<GeoCoord>> _continents = [
    // Afrique
    [
      GeoCoord(35.8, -5.8),
      GeoCoord(37.2, 10.0),
      GeoCoord(32.5, 15.0),
      GeoCoord(31.2, 25.0),
      GeoCoord(31.2, 32.3),
      GeoCoord(22.0, 36.8),
      GeoCoord(11.8, 43.2),
      GeoCoord(11.5, 51.2),
      GeoCoord(2.0, 45.3),
      GeoCoord(-4.7, 39.2),
      GeoCoord(-15.0, 40.7),
      GeoCoord(-25.9, 32.6),
      GeoCoord(-34.8, 20.0),
      GeoCoord(-33.9, 18.4),
      GeoCoord(-28.6, 16.4),
      GeoCoord(-22.9, 14.5),
      GeoCoord(-17.2, 11.8),
      GeoCoord(-12.5, 13.3),
      GeoCoord(-8.8, 13.2),
      GeoCoord(-5.9, 12.2),
      GeoCoord(-0.7, 8.8),
      GeoCoord(3.9, 9.2),
      GeoCoord(4.5, 7.0),
      GeoCoord(6.4, 3.4),
      GeoCoord(6.1, 1.2),
      GeoCoord(4.8, -2.0),
      GeoCoord(5.2, -4.0),
      GeoCoord(4.4, -7.7),
      GeoCoord(6.3, -10.8),
      GeoCoord(8.5, -13.2),
      GeoCoord(11.8, -15.6),
      GeoCoord(14.7, -17.5),
      GeoCoord(16.0, -16.5),
      GeoCoord(20.8, -17.0),
      GeoCoord(27.8, -13.2),
      GeoCoord(30.4, -9.6),
      GeoCoord(33.6, -7.6),
    ],
    // Europe de l'Ouest & Péninsule Ibérique
    [
      GeoCoord(36.0, -5.6),
      GeoCoord(37.0, -8.9),
      GeoCoord(38.7, -9.5),
      GeoCoord(41.2, -8.7),
      GeoCoord(43.4, -9.2),
      GeoCoord(43.5, -1.8),
      GeoCoord(45.6, -1.1),
      GeoCoord(47.2, -2.2),
      GeoCoord(48.4, -4.8),
      GeoCoord(49.6, -1.9),
      GeoCoord(51.0, 2.0),
      GeoCoord(53.4, 6.8),
      GeoCoord(57.7, 10.6),
      GeoCoord(55.5, 13.0),
      GeoCoord(54.0, 19.0),
      GeoCoord(47.5, 16.0),
      GeoCoord(45.5, 13.7),
      GeoCoord(44.4, 8.9),
      GeoCoord(43.3, 5.4),
      GeoCoord(41.4, 2.2),
      GeoCoord(38.3, -0.5),
      GeoCoord(36.7, -4.4),
    ],
    // Grande-Bretagne & Irlande
    [
      GeoCoord(50.1, -5.6),
      GeoCoord(51.5, -3.2),
      GeoCoord(53.4, -3.0),
      GeoCoord(55.8, -4.8),
      GeoCoord(58.6, -5.0),
      GeoCoord(57.7, -1.8),
      GeoCoord(55.0, -1.4),
      GeoCoord(52.9, 1.7),
      GeoCoord(51.1, 1.4),
      GeoCoord(50.6, -2.0),
    ],
    // Amérique du Sud
    [
      GeoCoord(12.2, -71.5),
      GeoCoord(10.6, -66.9),
      GeoCoord(10.0, -61.8),
      GeoCoord(6.8, -58.2),
      GeoCoord(4.9, -52.3),
      GeoCoord(0.0, -50.0),
      GeoCoord(-2.5, -44.3),
      GeoCoord(-5.8, -35.2),
      GeoCoord(-8.1, -34.9),
      GeoCoord(-13.0, -38.5),
      GeoCoord(-18.5, -39.7),
      GeoCoord(-22.9, -42.0),
      GeoCoord(-23.0, -43.2),
      GeoCoord(-25.5, -48.5),
      GeoCoord(-32.0, -52.1),
      GeoCoord(-34.9, -56.2),
      GeoCoord(-38.5, -58.0),
      GeoCoord(-42.8, -65.0),
      GeoCoord(-52.4, -68.4),
      GeoCoord(-54.8, -68.3),
      GeoCoord(-51.5, -75.0),
      GeoCoord(-41.5, -73.8),
      GeoCoord(-33.0, -71.6),
      GeoCoord(-18.5, -70.4),
      GeoCoord(-12.0, -77.1),
      GeoCoord(-4.7, -81.3),
      GeoCoord(1.0, -79.7),
      GeoCoord(7.0, -77.7),
      GeoCoord(10.4, -75.5),
    ],
    // Amérique du Nord & Centrale
    [
      GeoCoord(47.5, -52.7),
      GeoCoord(44.6, -63.6),
      GeoCoord(41.7, -70.0),
      GeoCoord(40.7, -74.0),
      GeoCoord(36.8, -76.0),
      GeoCoord(32.8, -79.9),
      GeoCoord(30.4, -81.4),
      GeoCoord(25.2, -80.3),
      GeoCoord(27.9, -82.8),
      GeoCoord(30.4, -88.0),
      GeoCoord(29.3, -94.8),
      GeoCoord(25.9, -97.1),
      GeoCoord(19.2, -96.1),
      GeoCoord(21.4, -89.0),
      GeoCoord(18.5, -87.4),
      GeoCoord(15.8, -88.6),
      GeoCoord(15.0, -83.2),
      GeoCoord(10.0, -83.0),
      GeoCoord(9.0, -79.5),
      GeoCoord(8.0, -82.9),
      GeoCoord(13.5, -89.8),
      GeoCoord(16.8, -99.9),
      GeoCoord(23.0, -106.0),
      GeoCoord(32.5, -117.1),
      GeoCoord(49.0, -123.0),
      GeoCoord(58.0, -94.0),
      GeoCoord(55.0, -60.0),
    ],
    // Cuba
    [
      GeoCoord(21.9, -84.9),
      GeoCoord(23.2, -82.4),
      GeoCoord(22.8, -79.5),
      GeoCoord(20.2, -74.1),
      GeoCoord(19.9, -77.7),
      GeoCoord(21.5, -81.8),
    ],
    // Hispaniola (Saint-Domingue / Haïti)
    [
      GeoCoord(19.9, -73.4),
      GeoCoord(19.8, -70.6),
      GeoCoord(18.6, -68.4),
      GeoCoord(17.9, -71.6),
      GeoCoord(18.3, -74.4),
    ],
    // Jamaïque
    [
      GeoCoord(18.4, -78.3),
      GeoCoord(18.5, -77.0),
      GeoCoord(17.9, -76.2),
      GeoCoord(17.8, -77.8),
    ],
  ];

  // Conversion (lat, lon, altitude) -> vecteur 3D (x, y, z) dans le repère caméra
  (double x, double y, double z) _toCamera3D(
    double latDeg,
    double lonDeg,
    double alt,
  ) {
    final lat = latDeg * _deg2Rad;
    final lon = lonDeg * _deg2Rad;
    final cLat = centerLat * _deg2Rad;
    final cLon = centerLon * _deg2Rad;
    final dLon = lon - cLon;

    final cosLat = math.cos(lat);
    final sinLat = math.sin(lat);
    final cosCLat = math.cos(cLat);
    final sinCLat = math.sin(cLat);
    final cosDLon = math.cos(dLon);
    final sinDLon = math.sin(dLon);

    final x = alt * cosLat * sinDLon;
    final y = alt * (cosCLat * sinLat - sinCLat * cosLat * cosDLon);
    final z = alt * (sinCLat * sinLat + cosCLat * cosLat * cosDLon);
    return (x, y, z);
  }

  _ProjectedPoint _project(
    double latDeg,
    double lonDeg,
    double alt,
    Offset center,
    double radius,
  ) {
    final (x, y, z) = _toCamera3D(latDeg, lonDeg, alt);
    return _ProjectedPoint(
      Offset(center.dx + x * radius, center.dy - y * radius),
      z,
    );
  }

  // Interpolation sphérique (great-circle slerp) entre deux coordonnées géographiques
  GeoCoord _slerpGeo(GeoCoord a, GeoCoord b, double t) {
    final lat1 = a.lat * _deg2Rad;
    final lon1 = a.lon * _deg2Rad;
    final lat2 = b.lat * _deg2Rad;
    final lon2 = b.lon * _deg2Rad;

    final ax = math.cos(lat1) * math.cos(lon1);
    final ay = math.cos(lat1) * math.sin(lon1);
    final az = math.sin(lat1);

    final bx = math.cos(lat2) * math.cos(lon2);
    final by = math.cos(lat2) * math.sin(lon2);
    final bz = math.sin(lat2);

    final dot = (ax * bx + ay * by + az * bz).clamp(-1.0, 1.0).toDouble();
    final omega = math.acos(dot);
    if (omega.abs() < 1e-5) return a;

    final sinOmega = math.sin(omega);
    final s1 = math.sin((1.0 - t) * omega) / sinOmega;
    final s2 = math.sin(t * omega) / sinOmega;

    final rx = s1 * ax + s2 * bx;
    final ry = s1 * ay + s2 * by;
    final rz = s1 * az + s2 * bz;

    final rLat = math.atan2(rz, math.sqrt(rx * rx + ry * ry)) / _deg2Rad;
    final rLon = math.atan2(ry, rx) / _deg2Rad;
    return GeoCoord(rLat, rLon);
  }

  /// Helper public pour la détection de tap sur une comète du globe 3D
  Offset? projectArcHead(GlobeVoyageArc arc, Size size) {
    final center = Offset(size.width / 2, size.height * 0.52);
    final radius = math.min(size.width, size.height) * 0.45 * zoom;
    final t = arc.progress.clamp(0.0, 1.0).toDouble();
    final posGeo = _slerpGeo(arc.origin, arc.dest, t);
    final alt = 1.0 + arc.arcHeight * math.sin(math.pi * t);
    final p = _project(posGeo.lat, posGeo.lon, alt, center, radius);
    return p.z > -0.1 ? p.offset : null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.52);
    final radius = math.min(size.width, size.height) * 0.45 * zoom;

    // 1. Fond bleu profond inspiré des atlas historiques
    final bgRect = Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.drawRect(
      bgRect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.0, 0.05),
          radius: 1.15,
          colors: [Color(0xFF0E1726), Color(0xFF060A12)],
        ).createShader(bgRect),
    );

    // 2. Halo atmosphérique discret
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF9E2A2B).withValues(alpha: 0.10),
          const Color(0xFFC6A66B).withValues(alpha: 0.035),
          Colors.transparent,
        ],
        stops: const [0.76, 0.90, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 1.18));
    canvas.drawCircle(center, radius * 1.18, haloPaint);

    // 3. Sphère 3D de l'océan avec éclairage directionnel
    final spherePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.28, -0.32),
        radius: 1.15,
        colors: const [Color(0xFF1A2639), Color(0xFF0F1724), Color(0xFF070B12)],
        stops: const [0.0, 0.62, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, spherePaint);

    // Clipper le graticule et les continents à la sphère
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
    );

    // 4. Grille méridiens / parallèles 3D
    final gridPaint = Paint()
      ..color = const Color(0xFF9AA5A9).withValues(alpha: 0.18)
      ..strokeWidth = 0.6
      ..style = PaintingStyle.stroke;

    for (double lat = -60; lat <= 60; lat += 20) {
      final path = Path();
      bool started = false;
      for (double lon = -180; lon <= 180; lon += 6) {
        final p = _project(lat, lon, 1.0, center, radius);
        if (p.z > 0) {
          if (!started) {
            path.moveTo(p.offset.dx, p.offset.dy);
            started = true;
          } else {
            path.lineTo(p.offset.dx, p.offset.dy);
          }
        } else {
          started = false;
        }
      }
      canvas.drawPath(path, gridPaint);
    }

    for (double lon = -180; lon < 180; lon += 20) {
      final path = Path();
      bool started = false;
      for (double lat = -80; lat <= 80; lat += 6) {
        final p = _project(lat, lon, 1.0, center, radius);
        if (p.z > 0) {
          if (!started) {
            path.moveTo(p.offset.dx, p.offset.dy);
            started = true;
          } else {
            path.lineTo(p.offset.dx, p.offset.dy);
          }
        } else {
          started = false;
        }
      }
      canvas.drawPath(path, gridPaint);
    }

    // 5. Continents 3D aux teintes minérales
    final landFill = Paint()
      ..color = const Color(0xFF37443F)
      ..style = PaintingStyle.fill;
    final landStroke = Paint()
      ..color = const Color(0xFF89938B).withValues(alpha: 0.65)
      ..strokeWidth = 0.95
      ..style = PaintingStyle.stroke;

    for (final poly in _continents) {
      final path = Path();
      bool started = false;
      int visiblePts = 0;
      for (final coord in poly) {
        final p = _project(coord.lat, coord.lon, 1.0, center, radius);
        if (p.z >= -0.08) {
          visiblePts++;
          if (!started) {
            path.moveTo(p.offset.dx, p.offset.dy);
            started = true;
          } else {
            path.lineTo(p.offset.dx, p.offset.dy);
          }
        }
      }
      if (visiblePts >= 3) {
        path.close();
        canvas.drawPath(path, landFill);
        canvas.drawPath(path, landStroke);
      }
    }

    canvas.restore();

    // Bordure lumineuse fine du limbe terrestre
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFFC6A66B).withValues(alpha: 0.28)
        ..strokeWidth = 1.1
        ..style = PaintingStyle.stroke,
    );

    // 6. Ports historiques
    const defaultPortLabels = {
      'Gorée',
      'Ouidah',
      'Luanda',
      'La Havane',
      'Charleston',
      'Salvador',
    };
    for (final port in keyPorts) {
      final p = _project(port.coord.lat, port.coord.lon, 1.003, center, radius);
      if (p.z <= 0.08) continue;

      final portColor = port.isAfrica
          ? const Color(0xFFC6A66B)
          : const Color(0xFFA86268);
      canvas.drawCircle(
        p.offset,
        4.2,
        Paint()..color = portColor.withValues(alpha: 0.22),
      );
      canvas.drawCircle(p.offset, 1.8, Paint()..color = portColor);

      if (zoom < 1.25 && !defaultPortLabels.contains(port.name)) continue;

      final tp = TextPainter(
        text: TextSpan(
          text: port.name,
          style: TextStyle(
            fontSize: 7.5,
            fontWeight: FontWeight.w600,
            color: const Color(0xFFCBD5E1)
                .withValues(alpha: (p.z * 1.15).clamp(0.35, 0.92)),
            shadows: const [Shadow(color: Colors.black, blurRadius: 3)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = port.isAfrica
          ? p.offset.dx + 4.5
          : p.offset.dx - tp.width - 4.5;
      tp.paint(canvas, Offset(dx, p.offset.dy - tp.height / 2));
    }

    // 7. Traversées animées
    for (final arc in arcs) {
      final isSelected = selectedArc != null && arc.id == selectedArc!.id;
      final tHead = arc.progress.clamp(0.0, 1.0).toDouble();

      // 7a. Trajectoire complète très subtile en fond
      const int totalSegs = 28;
      final fullPath = Path();
      bool fullStarted = false;
      for (int i = 0; i <= totalSegs; i++) {
        final t = i / totalSegs;
        final geo = _slerpGeo(arc.origin, arc.dest, t);
        final alt = 1.0 + arc.arcHeight * math.sin(math.pi * t);
        final p = _project(geo.lat, geo.lon, alt, center, radius);
        if (p.z > -0.15) {
          if (!fullStarted) {
            fullPath.moveTo(p.offset.dx, p.offset.dy);
            fullStarted = true;
          } else {
            fullPath.lineTo(p.offset.dx, p.offset.dy);
          }
        } else {
          fullStarted = false;
        }
      }
      canvas.drawPath(
        fullPath,
        Paint()
          ..color = arc.arcColor.withValues(alpha: isSelected ? 0.55 : 0.17)
          ..strokeWidth = isSelected ? 1.7 : 0.85
          ..style = PaintingStyle.stroke,
      );

      // 7b. Traînée cométaire lumineuse (du point tTail jusqu'à tHead)
      final tTail = (tHead - (isSelected ? 0.34 : 0.24))
          .clamp(0.0, 1.0)
          .toDouble();
      if (tHead > tTail + 0.01) {
        const int trailSteps = 14;
        Offset? prevPt;
        for (int i = 0; i <= trailSteps; i++) {
          final frac = i / trailSteps;
          final t = tTail + (tHead - tTail) * frac;
          final geo = _slerpGeo(arc.origin, arc.dest, t);
          final alt = 1.0 + arc.arcHeight * math.sin(math.pi * t);
          final p = _project(geo.lat, geo.lon, alt, center, radius);
          if (p.z > -0.15) {
            if (prevPt != null) {
              // Halo lumineux externe
              canvas.drawLine(
                prevPt,
                p.offset,
                Paint()
                  ..color = arc.arcColor.withValues(
                    alpha: frac * (isSelected ? 0.50 : 0.28),
                  )
                  ..strokeWidth = (isSelected ? 5.2 : 3.2) * frac
                  ..strokeCap = StrokeCap.round,
              );
              // Trait central de la route
              canvas.drawLine(
                prevPt,
                p.offset,
                Paint()
                  ..color = Color.lerp(
                    arc.arcColor,
                    const Color(0xFFE8D9B7),
                    frac * 0.25,
                  )!.withValues(alpha: (0.15 + 0.85 * frac))
                  ..strokeWidth = (isSelected ? 2.1 : 1.35) * (0.4 + 0.6 * frac)
                  ..strokeCap = StrokeCap.round,
              );
            }
            prevPt = p.offset;
          } else {
            prevPt = null;
          }
        }
      }

      // 7c. Tête lumineuse du navire / comète
      final headGeo = _slerpGeo(arc.origin, arc.dest, tHead);
      final headAlt = 1.0 + arc.arcHeight * math.sin(math.pi * tHead);
      final headPt = _project(
        headGeo.lat,
        headGeo.lon,
        headAlt,
        center,
        radius,
      );
      if (headPt.z > -0.1) {
        canvas.drawCircle(
          headPt.offset,
          isSelected ? 9.5 : 5.5,
          Paint()
            ..color = arc.arcColor.withValues(alpha: isSelected ? 0.38 : 0.24),
        );
        canvas.drawCircle(
          headPt.offset,
          isSelected ? 4.0 : 2.3,
          Paint()..color = arc.arcColor,
        );
        canvas.drawCircle(
          headPt.offset,
          isSelected ? 1.9 : 1.1,
          Paint()..color = const Color(0xFFF2E9D7),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant AtlanticGlobePainter oldDelegate) => true;
}
