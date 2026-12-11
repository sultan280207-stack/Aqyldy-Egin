import 'dart:math' as math;
import 'dart:ui';

const earthRadius = 6371008.8;

// Coordinates are stored as longitude, latitude, in GeoJSON order.
Offset mapProject(Offset point) {
  final latitude = point.dy.clamp(-85.05112878, 85.05112878);
  return Offset(
    (point.dx + 180) / 360,
    (1 - math.log(math.tan(math.pi / 4 + latitude * math.pi / 360)) / math.pi) /
        2,
  );
}

Offset mapUnproject(Offset point) => Offset(
  point.dx * 360 - 180,
  math.atan(math.exp((1 - 2 * point.dy) * math.pi)) * 360 / math.pi - 90,
);

double mapDistance(List<Offset> points) {
  double sum = 0;
  const rad = math.pi / 180;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1];
    final b = points[i];
    final h =
        math.pow(math.sin((b.dy - a.dy) * rad / 2), 2) +
        math.cos(a.dy * rad) *
            math.cos(b.dy * rad) *
            math.pow(math.sin((b.dx - a.dx) * rad / 2), 2);
    sum += 2 * earthRadius * math.asin(math.sqrt(h.clamp(0, 1)));
  }
  return sum;
}

double mapHectares(List<Offset> points) {
  if (points.length < 3) return 0;
  double sum = 0;
  const rad = math.pi / 180;
  for (var i = 0; i < points.length; i++) {
    final a = points[i];
    final b = points[(i + 1) % points.length];
    final longitude = ((b.dx - a.dx + 540) % 360) - 180;
    sum += longitude * rad * (math.sin(a.dy * rad) + math.sin(b.dy * rad));
  }
  return sum.abs() * earthRadius * earthRadius / 20000;
}

bool mapSimplePolygon(List<Offset> points) {
  if (points.length < 3 || points.toSet().length != points.length) return false;
  double side(Offset a, Offset b, Offset c) =>
      (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);
  bool overlap(double a, double b, double c, double d) =>
      math.max(math.min(a, b), math.min(c, d)) <=
      math.min(math.max(a, b), math.max(c, d));
  final vertices = points.map(mapProject).toList();
  for (var i = 0; i < vertices.length; i++) {
    final a = vertices[i];
    final b = vertices[(i + 1) % vertices.length];
    for (var j = i + 2; j < vertices.length; j++) {
      if (i == 0 && j == vertices.length - 1) continue;
      final c = vertices[j];
      final d = vertices[(j + 1) % vertices.length];
      if (overlap(a.dx, b.dx, c.dx, d.dx) &&
          overlap(a.dy, b.dy, c.dy, d.dy) &&
          side(a, b, c) * side(a, b, d) <= 0 &&
          side(c, d, a) * side(c, d, b) <= 0) {
        return false;
      }
    }
  }
  return mapHectares(points) > 0;
}
