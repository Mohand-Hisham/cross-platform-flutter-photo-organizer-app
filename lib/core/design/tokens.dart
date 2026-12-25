import 'package:material_ui/material_ui.dart';

/// Tessera's palette: glazed-tile cobalt on porcelain, with saffron kept for things people love.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.ground, required this.surface, required this.raised, required this.ink, required this.muted,
    required this.line, required this.cobalt, required this.onCobalt, required this.glaze, required this.onGlaze,
    required this.saffron, required this.danger, required this.positive,
  });

  final Color ground, surface, raised, ink, muted, line, cobalt, onCobalt, glaze, onGlaze, saffron, danger, positive;

  static const light = Palette(
    ground: Color(0xFFF5F6F9), surface: Color(0xFFFFFFFF), raised: Color(0xFFE9ECF3), ink: Color(0xFF121722),
    muted: Color(0xFF5B6375), line: Color(0xFFDADFE9), cobalt: Color(0xFF2342D0), onCobalt: Color(0xFFFFFFFF),
    glaze: Color(0xFFE1E7FD), onGlaze: Color(0xFF172C8C), saffron: Color(0xFFE3A012), danger: Color(0xFFBF3128),
    positive: Color(0xFF1B7A58),
  );
  static const dark = Palette(
    ground: Color(0xFF0C0F15), surface: Color(0xFF151922), raised: Color(0xFF222836), ink: Color(0xFFEEF1F7),
    muted: Color(0xFF9AA4B8), line: Color(0xFF2A3140), cobalt: Color(0xFF94A8FF), onCobalt: Color(0xFF0B1650),
    glaze: Color(0xFF1F2B60), onGlaze: Color(0xFFD5DDFF), saffron: Color(0xFFF6C44F), danger: Color(0xFFFF8A7E),
    positive: Color(0xFF6FD1A9),
  );

  @override
  Palette copyWith() => this;
  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color m(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      ground: m(ground, other.ground), surface: m(surface, other.surface), raised: m(raised, other.raised),
      ink: m(ink, other.ink), muted: m(muted, other.muted), line: m(line, other.line), cobalt: m(cobalt, other.cobalt),
      onCobalt: m(onCobalt, other.onCobalt), glaze: m(glaze, other.glaze), onGlaze: m(onGlaze, other.onGlaze),
      saffron: m(saffron, other.saffron), danger: m(danger, other.danger), positive: m(positive, other.positive),
    );
  }
}

abstract final class Space {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0, page = 20.0;
}

abstract final class Radii {
  static const tile = 6.0, control = 14.0, card = 20.0, sheet = 28.0;
}

/// The gap between photos, like grout between tiles. Used by every grid in the app.
const grout = 3.0;

abstract final class Motion {
  static const quick = Duration(milliseconds: 160), normal = Duration(milliseconds: 260);
  static const curve = Curves.easeOutCubic;
}

extension PaletteContext on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>()!;
  TextTheme get type => Theme.of(this).textTheme;
}
