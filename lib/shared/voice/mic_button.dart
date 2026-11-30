import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/app_colors.dart';
import '../../core/app_settings.dart';

/// Botón de micrófono: convierte la voz en texto con el reconocimiento
/// del propio teléfono (speech_to_text, IA en el dispositivo).
///
/// [onText] recibe el texto mientras se habla (`isFinal = false`)
/// y una última vez cuando la persona termina (`isFinal = true`).
class MicButton extends StatefulWidget {
  final void Function(String text, bool isFinal) onText;
  final Color? color; // null: color de texto secundario del tema
  final double size;

  /// Se llama justo antes de escuchar (p. ej. para callar al entrevistador).
  final VoidCallback? onStart;

  const MicButton({
    super.key,
    required this.onText,
    this.color,
    this.size = 24,
    this.onStart,
  });

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton>
    with SingleTickerProviderStateMixin {
  // Una sola instancia para toda la app
  static final _speech = SpeechToText();
  static bool _ready = false;

  bool _listening = false;

  // Pulso mientras escucha
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  Future<void> _toggle() async {
    if (_listening) {
      await _speech.stop();
      return;
    }

    // La primera vez iOS pide permiso de micrófono y de reconocimiento de voz
    _ready =
        _ready ||
        await _speech.initialize(
          onStatus: _onStatus,
          onError: (_) => _stopped(),
        );
    if (!_ready) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Activa el micrófono y el reconocimiento de voz en Ajustes.',
          ),
        ),
      );
      return;
    }

    widget.onStart?.call();
    setState(() => _listening = true);
    _pulse.repeat(reverse: true);
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: AppSettings.speechLocale, // se elige en Configuración
        partialResults: true,
      ),
      onResult: (result) =>
          widget.onText(result.recognizedWords, result.finalResult),
    );
  }

  void _onStatus(String status) {
    if (status == SpeechToText.doneStatus ||
        status == SpeechToText.notListeningStatus) {
      _stopped();
    }
  }

  void _stopped() {
    if (!mounted) return;
    _pulse.stop();
    _pulse.value = 0;
    setState(() => _listening = false);
  }

  @override
  void dispose() {
    if (_listening) _speech.stop();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _listening ? 'Detener' : 'Hablar',
      onPressed: _toggle,
      iconSize: widget.size,
      icon: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) =>
            Transform.scale(scale: 1 + _pulse.value * 0.18, child: child),
        child: Icon(
          _listening ? Icons.mic : Icons.mic_none,
          color: _listening
              ? AppColors.error
              : widget.color ?? AppColors.textSecondary,
        ),
      ),
    );
  }
}
