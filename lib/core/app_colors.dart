import 'package:flutter/material.dart';

/// Paleta de EntrevistIA — inspirada en un orbe iridiscente.
/// ─────────────────────
/// Primario   → Azul cobalto  #2F4BDB
/// Secundario → Lima          #E8F982
/// Terciario  → Durazno       #F5A06E
/// Acentos del orbe → lila, menta, cielo y periwinkle
class AppColors {
  AppColors._();

  // ── Primario ──────────────────────────────────────────
  static const Color primary = Color(0xFF2F4BDB);
  static const Color primaryLight = Color(0xFF8EA2F2);
  static const Color primaryDark = Color(0xFF1B2FA8);

  // ── Secundario ────────────────────────────────────────
  static const Color secondary = Color(0xFFE8F982);
  static const Color secondaryLight = Color(0xFFF4FCC2);
  static const Color secondaryDark = Color(0xFFC9DB4F);

  // ── Terciario ─────────────────────────────────────────
  static const Color tertiary = Color(0xFFF5A06E);

  // ── Acentos del orbe ──────────────────────────────────
  static const Color lilac = Color(0xFFD9C4F2);
  static const Color mint = Color(0xFFA8F0DC);
  static const Color sky = Color(0xFF9FD8F5);

  // ── Modo oscuro ───────────────────────────────────────
  /// true = modo oscuro. Lo decide la opción "Tema" de Configuración
  /// (ver main.dart). Los fondos y textos de abajo dependen de esto.
  static bool dark = false;

  // ── Fondos ────────────────────────────────────────────
  // Oscuro: fondo casi negro y neutro; las tarjetas suben un tono para
  // separarse del fondo y los bordes se ven sin gritar.
  static Color get background =>
      dark ? const Color(0xFF0D1016) : const Color(0xFFEAF0FC);
  static Color get surface =>
      dark ? const Color(0xFF1A1F2A) : const Color(0xFFFFFFFF);
  static Color get surfaceLight =>
      dark ? const Color(0xFF242A37) : const Color(0xFFF4F7FE);
  static Color get border =>
      dark ? const Color(0xFF323A4B) : const Color(0xFFD9E1F7);

  // ── Texto ─────────────────────────────────────────────
  static Color get textPrimary =>
      dark ? const Color(0xFFF2F4F8) : const Color(0xFF141B3D);
  static Color get textSecondary =>
      dark ? const Color(0xFFB0B8C9) : const Color(0xFF5A6285);
  static Color get textHint =>
      dark ? const Color(0xFF7D8699) : const Color(0xFF9AA1BF);

  /// Azul para TEXTOS e íconos destacados (salario, pestaña activa, enlaces).
  /// En oscuro el cobalto se perdía sobre el fondo: se usa un azul lavanda.
  static Color get accent => dark ? const Color(0xFF9DB0FF) : primary;

  /// Texto sobre colores pastel (lima, lila, menta): siempre oscuro.
  static const Color onPastel = Color(0xFF141B3D);

  /// Relleno de botones y chips destacados: azul noche en claro,
  /// azul cobalto en oscuro (para que se distinga del fondo).
  static Color get ink => dark ? primary : night;

  // ── Estados ───────────────────────────────────────────
  static const Color error = Color(0xFFE5484D);
  static const Color success = Color(0xFF2BB673);
  static const Color warning = tertiary;

  // ── Fondo nocturno (intro, login y encabezado del catálogo) ──
  static const Color night = Color(0xFF0E1330);
  static const Color nightLight = Color(0xFF1B2250);
  // Texto secundario sobre night
  static const Color onNight = Color(0xFFB7BEDD);
}
