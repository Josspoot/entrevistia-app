import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shared/character/blob_character.dart';

/// Preferencias del usuario guardadas en el teléfono (SharedPreferences).
/// Se cargan una vez en main() antes de abrir la app.
class AppSettings {
  AppSettings._();

  static SharedPreferences? _prefs;

  static const _kShowIntro = 'showIntro';
  static const _kSpeechLocale = 'speechLocale';
  static const _kRandomBlob = 'randomBlob';
  static const _kBlobSeed = 'blobSeed';
  static const _kBlobHead = 'blobHead';
  static const _kBlobEye = 'blobEye';
  static const _kReadAloud = 'readAloud';
  static const _kVoiceRate = 'voiceRate';
  static const _kQuestions = 'interviewQuestions';
  static const _kTheme = 'themeMode';
  static const _kLiveVoice = 'liveVoice';

  /// Tema: 'light', 'dark' o 'system'. Es un ValueNotifier para que
  /// main.dart redibuje la app en cuanto cambia.
  static final themeMode = ValueNotifier<String>('light');

  static Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return; // sin preferencias se usan los valores por defecto
    }
    themeMode.value = _prefs!.getString(_kTheme) ?? 'light';
    // Si el usuario fijó su blob, se usa el guardado en vez de uno al azar
    final seed = _prefs!.getString(_kBlobSeed);
    if (!randomBlob && seed != null) {
      BlobLook.session = BlobLook(
        seed,
        Color(_prefs!.getInt(_kBlobHead) ?? 0xFF2F4BDB),
        Color(_prefs!.getInt(_kBlobEye) ?? 0xFFFFFFFF),
      );
    }
  }

  /// Ver la intro completa (logo grande) al abrir la app.
  static bool get showIntro => _prefs?.getBool(_kShowIntro) ?? true;
  static set showIntro(bool value) => _prefs?.setBool(_kShowIntro, value);

  /// Idioma del dictado por voz: 'es_MX' o 'en_US'.
  static String get speechLocale =>
      _prefs?.getString(_kSpeechLocale) ?? 'es_MX';
  static set speechLocale(String value) =>
      _prefs?.setString(_kSpeechLocale, value);

  /// true: un blob distinto cada vez que abres la app.
  /// false: siempre el mismo (el que tenías al apagarlo).
  static bool get randomBlob => _prefs?.getBool(_kRandomBlob) ?? true;
  static set randomBlob(bool value) {
    _prefs?.setBool(_kRandomBlob, value);
    if (!value) saveBlob(BlobLook.session);
  }

  static void saveBlob(BlobLook look) {
    _prefs?.setString(_kBlobSeed, look.seed);
    _prefs?.setInt(_kBlobHead, look.head.toARGB32());
    _prefs?.setInt(_kBlobEye, look.eye.toARGB32());
  }

  /// El entrevistador lee sus preguntas en voz alta.
  static bool get readAloud => _prefs?.getBool(_kReadAloud) ?? true;
  static set readAloud(bool value) => _prefs?.setBool(_kReadAloud, value);

  /// Velocidad de la voz del entrevistador (0.4 lenta, 0.5 normal, 0.6 rápida).
  static double get voiceRate => _prefs?.getDouble(_kVoiceRate) ?? 0.5;
  static set voiceRate(double value) => _prefs?.setDouble(_kVoiceRate, value);

  /// Preguntas por entrevista: 3, 5 u 8 (el backend acepta de 3 a 8).
  static int get interviewQuestions => _prefs?.getInt(_kQuestions) ?? 5;
  static set interviewQuestions(int value) =>
      _prefs?.setInt(_kQuestions, value);

  /// Voz de Gemini en la llamada con el asistente.
  static String get liveVoice => _prefs?.getString(_kLiveVoice) ?? 'Kore';
  static set liveVoice(String value) => _prefs?.setString(_kLiveVoice, value);

  static void setThemeMode(String value) {
    _prefs?.setString(_kTheme, value);
    themeMode.value = value;
  }

  /// Regresa todas las preferencias a sus valores por defecto.
  static Future<void> reset() async {
    await _prefs?.clear();
    themeMode.value = 'light';
  }
}
