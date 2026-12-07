import 'dart:math' as math;

double photoStraightenScale(double radians, double aspectRatio) {
  final diagonal = math.max(aspectRatio, 1 / aspectRatio);
  return math.cos(radians).abs() + math.sin(radians).abs() * diagonal;
}

enum PhotoFilter {
  original('Original', 1, 1, 0, 0),
  warm('Cálido', 1.12, 1.03, 0, .55),
  kodakWarm('Kodak', 1.16, 1.08, .03, .68),
  atardecer('Atardecer', 1.18, 1.04, -.01, .92),
  cool('Frío', .91, 1.05, 0, -.55),
  linoFrio('Lino frío', .84, .96, .05, -.38),
  mono('Blanco y negro', 0, 1.10, 0, 0),
  sepia('Sepia', 0, .94, .04, .85),
  soft('Suave', .78, .82, .07, .15),
  vivid('Intenso', 1.26, 1.19, 0, 0);

  const PhotoFilter(
      this.label, this.saturation, this.contrast, this.light, this.warmth);

  final String label;
  final double saturation;
  final double contrast;
  final double light;
  final double warmth;

  /// A single matrix shared by the preview and the saved pixels.
  List<double> matrix({
    double intensity = 1,
    double brightness = 0,
    double contrastAdjustment = 0,
    double saturationAdjustment = 0,
    double temperature = 0,
  }) {
    final chroma =
        (1 + (saturation - 1) * intensity + saturationAdjustment).clamp(0, 2);
    final contrastLevel = 1 + (contrast - 1) * intensity + contrastAdjustment;
    final offset =
        128 * (1 - contrastLevel) + (light * intensity + brightness) * 105;
    final tint = (warmth * intensity + temperature) * 32;
    final gray = (1 - chroma) * contrastLevel;
    final r = .2126 * gray;
    final g = .7152 * gray;
    final b = .0722 * gray;
    final color = chroma * contrastLevel;
    return [
      r + color,
      g,
      b,
      0,
      offset + tint,
      r,
      g + color,
      b,
      0,
      offset + tint * .22,
      r,
      g,
      b + color,
      0,
      offset - tint,
      0,
      0,
      0,
      1,
      0,
    ];
  }
}
