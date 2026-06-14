class Color {
  final double r;
  final double g;
  final double b;
  final double a;

  const Color(this.r, this.g, this.b, [this.a = 1.0]);

  const Color.fromRGBA(this.r, this.g, this.b, this.a);

  factory Color.fromInt(int argb) => Color(
    ((argb >> 16) & 0xFF) / 255.0,
    ((argb >> 8)  & 0xFF) / 255.0,
    ( argb        & 0xFF) / 255.0,
    ((argb >> 24) & 0xFF) / 255.0,
  );

  Color withAlpha(double alpha) => Color(r, g, b, alpha);

  static const black       = Color(0.0, 0.0, 0.0);
  static const white       = Color(1.0, 1.0, 1.0);
  static const red         = Color(1.0, 0.0, 0.0);
  static const green       = Color(0.0, 1.0, 0.0);
  static const blue        = Color(0.0, 0.0, 1.0);
  static const yellow      = Color(1.0, 1.0, 0.0);
  static const cyan        = Color(0.0, 1.0, 1.0);
  static const magenta     = Color(1.0, 0.0, 1.0);
  static const transparent = Color(0.0, 0.0, 0.0, 0.0);
  static const cornflower  = Color(0.39, 0.58, 0.93);

  @override
  String toString() => 'Color($r, $g, $b, $a)';
}
