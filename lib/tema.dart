import 'package:material_ui/material_ui.dart';

class Paleta {
  final String nome;
  final Color destaque, escuro, papel;
  const Paleta(this.nome, this.destaque, this.escuro, this.papel);
}

/// A primeira é a do ícone.
const paletas = [
  Paleta('Coral', Color(0xFFFF6B57), Color(0xFF7A1F3D), Color(0xFFFFF8EC)),
  Paleta('Mar', Color(0xFF4FA3FF), Color(0xFF12336B), Color(0xFFF3F7FD)),
  Paleta('Mata', Color(0xFF5CC48D), Color(0xFF0F4D3C), Color(0xFFF3F8F1)),
  Paleta('Uva', Color(0xFFA98BFF), Color(0xFF43278F), Color(0xFFF7F4FD)),
  Paleta('Grafite', Color(0xFFA9B1BC), Color(0xFF262B33), Color(0xFFF5F5F4)),
];

ThemeData montaTema(Paleta p, Brightness b) {
  final claro = b == Brightness.light;
  Color mistura(Color a, Color c, double t) => Color.lerp(a, c, t)!;
  final fundo = claro
      ? p.papel
      : mistura(const Color(0xFF121013), p.escuro, .12);
  final cartao = claro ? Colors.white : mistura(fundo, Colors.white, .06);
  final texto = claro
      ? mistura(const Color(0xFF17131A), p.escuro, .2)
      : const Color(0xFFF4EFF0);
  final esquema = ColorScheme.fromSeed(seedColor: p.destaque, brightness: b)
      .copyWith(
        primary: claro ? p.escuro : p.destaque,
        onPrimary: claro ? Colors.white : mistura(p.escuro, Colors.black, .55),
        primaryContainer: p.destaque,
        onPrimaryContainer: mistura(p.escuro, Colors.black, .45),
        secondaryContainer: claro
            ? mistura(p.papel, p.destaque, .28)
            : mistura(fundo, p.destaque, .28),
        onSecondaryContainer: claro ? p.escuro : texto,
        surface: fundo,
        onSurface: texto,
        onSurfaceVariant: mistura(texto, fundo, .3),
        surfaceContainerLowest: cartao,
        surfaceContainerLow: cartao,
        surfaceContainer: claro ? mistura(p.papel, p.destaque, .07) : cartao,
        surfaceContainerHigh: claro
            ? mistura(p.papel, p.destaque, .1)
            : mistura(cartao, Colors.white, .05),
        surfaceContainerHighest: claro
            ? mistura(p.papel, p.destaque, .14)
            : mistura(cartao, Colors.white, .09),
        outline: mistura(texto, fundo, .5),
        outlineVariant: mistura(texto, fundo, .84),
        surfaceTint: Colors.transparent,
      );
  return ThemeData(
    colorScheme: esquema,
    scaffoldBackgroundColor: fundo,
    appBarTheme: AppBarTheme(
      backgroundColor: fundo,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cartao,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Cores de notas e compromissos. O índice 0 é "sem cor".
const nomesCores = [
  'Padrão', 'Coral', 'Amarelo', 'Verde', 'Azul', 'Roxo', 'Rosa', 'Cinza', //
];
const _claras = [
  null, Color(0xFFFFD9D2), Color(0xFFFFEDB8), Color(0xFFD5F0DC), //
  Color(0xFFD5E8FF), Color(0xFFE5DCFF), Color(0xFFFFDBEA), Color(0xFFE4E5E8),
];
const _escuras = [
  null, Color(0xFF5B2A24), Color(0xFF524212), Color(0xFF1F4730), //
  Color(0xFF1D3B5C), Color(0xFF3B2F66), Color(0xFF592A40), Color(0xFF3B3E44),
];
const _vivas = [
  null, Color(0xFFE8503A), Color(0xFFD99A00), Color(0xFF2E9E5B), //
  Color(0xFF2B7DE0), Color(0xFF7B5CE6), Color(0xFFD6488A), Color(0xFF6B7280),
];

Color corNota(BuildContext c, int i) {
  final t = Theme.of(c);
  return (t.brightness == Brightness.light ? _claras : _escuras)[i] ??
      t.colorScheme.surfaceContainerLowest;
}

Color corEvento(BuildContext c, int i) =>
    _vivas[i] ?? Theme.of(c).colorScheme.primary;
