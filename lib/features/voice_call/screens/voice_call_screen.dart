import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_settings.dart';
import '../../../shared/brand/brand.dart';
import '../../../shared/character/blob_character.dart';
import '../services/live_call.dart';
import '../services/voice_call_service.dart';

/// Pantalla de llamada con el asistente: hablas y responde con voz en
/// tiempo real. Abajo: silenciar, colgar e interrumpir.
class VoiceCallScreen extends StatefulWidget {
  /// Con [interview] es una entrevista de práctica con el CV del usuario.
  final InterviewCall? interview;

  const VoiceCallScreen({super.key, this.interview});

  @override
  State<VoiceCallScreen> createState() => _VoiceCallScreenState();
}

class _VoiceCallScreenState extends State<VoiceCallScreen> {
  final _call = LiveCall();
  final _voice = AppSettings.liveVoice;

  @override
  void initState() {
    super.initState();
    _call.addListener(_refresh);
    _call.start(_voice, interview: widget.interview);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _call.removeListener(_refresh);
    _call.dispose();
    super.dispose();
  }

  /// Cuelga, guarda la llamada en el historial y regresa al chat.
  Future<void> _hangUp() async {
    await _call.hangUp();
    final turns = List.of(_call.transcript);
    if (mounted) Navigator.pop(context);
    if (turns.any((t) => t.isUser)) {
      try {
        await VoiceCallService().saveTranscript(
          turns,
          interview: widget.interview,
        );
      } catch (_) {
        // Si no se pudo guardar, la llamada igual terminó bien
      }
    }
  }

  String get _status => switch (_call.state) {
    CallState.connecting => 'Conectando…',
    CallState.listening => _call.muted ? 'Micrófono silenciado' : 'Te escucho…',
    CallState.thinking => 'Pensando…',
    CallState.speaking => 'Hablando…',
    CallState.ended => 'Llamada terminada',
    CallState.error => _call.error ?? 'Algo salió mal',
  };

  String get _clock {
    final m = _call.elapsed.inMinutes.toString().padLeft(2, '0');
    final s = (_call.elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final speaking = _call.state == CallState.speaking;
    final listening = _call.state == CallState.listening && !_call.muted;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _hangUp();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: AppColors.night,
          body: NightBackground(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  children: [
                    const Wordmark(fontSize: 20),
                    if (widget.interview != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Entrevista · ${widget.interview!.title}',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      '$_clock · Voz $_voice',
                      style: const TextStyle(color: AppColors.onNight),
                    ),
                    const Spacer(),
                    // El blob "respira" más grande cuando la IA habla
                    AnimatedScale(
                      scale: speaking ? 1.12 : (listening ? 1.0 : 0.94),
                      duration: const Duration(milliseconds: 450),
                      curve: Curves.easeOutBack,
                      child: const Halo(
                        size: 250,
                        child: BlobCharacter(size: 150),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      _status,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _call.state == CallState.error
                            ? AppColors.tertiary
                            : Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _Captions(
                      user: _call.userCaption,
                      model: _call.modelCaption,
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _RoundButton(
                          icon: _call.muted ? Icons.mic_off : Icons.mic_none,
                          label: _call.muted ? 'Activar' : 'Silenciar',
                          onTap: _call.state == CallState.error
                              ? null
                              : _call.toggleMute,
                        ),
                        _RoundButton(
                          icon: Icons.call_end,
                          label: 'Colgar',
                          color: AppColors.error,
                          big: true,
                          onTap: _hangUp,
                        ),
                        _RoundButton(
                          icon: Icons.pan_tool_outlined,
                          label: 'Interrumpir',
                          onTap: speaking ? _call.interrupt : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtítulos: lo que dijiste y lo que responde la IA en este turno.
class _Captions extends StatelessWidget {
  final String user;
  final String model;

  const _Captions({required this.user, required this.model});

  @override
  Widget build(BuildContext context) {
    if (user.isEmpty && model.isEmpty) return const SizedBox(height: 72);
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 150),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(18),
      ),
      child: SingleChildScrollView(
        reverse: true, // siempre muestra lo más reciente
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (user.isNotEmpty)
              Text(
                user,
                style: const TextStyle(
                  color: AppColors.onNight,
                  fontStyle: FontStyle.italic,
                ),
              ),
            if (user.isNotEmpty && model.isNotEmpty) const SizedBox(height: 8),
            if (model.isNotEmpty)
              Text(
                model,
                style: const TextStyle(color: Colors.white, height: 1.35),
              ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final bool big;

  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.big = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = big ? 76.0 : 60.0;
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: color ?? Colors.white.withValues(alpha: 0.12),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: size,
                height: size,
                child: Icon(icon, color: Colors.white, size: big ? 34 : 26),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(color: AppColors.onNight)),
        ],
      ),
    );
  }
}
