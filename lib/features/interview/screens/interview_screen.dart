import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_settings.dart';
import '../../../shared/brand/brand.dart';
import '../../../shared/character/blob_character.dart';
import '../../../shared/voice/mic_button.dart';
import '../../assistant/services/assistant_service.dart';
import '../../resumes/models/resume.dart';
import '../../vacancies/models/vacancy.dart';
import '../services/interview_service.dart';

/// Entrevista de práctica por voz: la IA pregunta según tu CV (y la
/// vacante), el teléfono lee la pregunta en voz alta y tú respondes
/// hablando con el micrófono o escribiendo.
class InterviewScreen extends StatefulWidget {
  final Resume resume;
  final Vacancy? vacancy;

  const InterviewScreen({super.key, required this.resume, this.vacancy});

  @override
  State<InterviewScreen> createState() => _InterviewScreenState();
}

class _InterviewScreenState extends State<InterviewScreen> {
  // Se elige en Configuración (el backend acepta de 3 a 8)
  final _questions = AppSettings.interviewQuestions;

  final _service = InterviewService();
  final _tts = FlutterTts(); // texto a voz del propio teléfono
  final _input = TextEditingController();
  final _scroll = ScrollController();

  final List<ChatMessage> _messages = [];
  bool _waiting = false;
  bool _finished = false;
  // Conversación del historial donde se guarda esta entrevista
  int? _conversationId;
  bool _speakerOn = AppSettings.readAloud;

  /// Preguntas hechas hasta ahora (cada turno de la IA es una pregunta).
  int get _asked => _messages.where((m) => !m.isUser && !m.isError).length;

  @override
  void initState() {
    super.initState();
    _setUpVoice();
    _next(); // la IA abre la entrevista
  }

  Future<void> _setUpVoice() async {
    final english = AppSettings.speechLocale.startsWith('en');
    await _tts.setLanguage(english ? 'en-US' : 'es-MX');
    await _tts.setSpeechRate(AppSettings.voiceRate);
    // En iOS: que suene por la bocina aunque el micrófono se haya usado
    await _tts.setSharedInstance(true);
    await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playAndRecord, [
      IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
      IosTextToSpeechAudioCategoryOptions.allowBluetooth,
    ]);
  }

  @override
  void dispose() {
    _tts.stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Manda la respuesta (si hay) y pide el siguiente turno.
  Future<void> _next([String? answer]) async {
    if (_waiting || _finished) return;
    final text = answer?.trim();
    if (answer != null && (text == null || text.isEmpty)) return;

    _tts.stop();
    setState(() {
      if (text != null) _messages.add(ChatMessage(role: 'user', text: text));
      _waiting = true;
      _input.clear();
    });
    _scrollToEnd();

    try {
      final turn = await _service.next(
        resumeId: widget.resume.id,
        vacancyId: widget.vacancy?.id,
        questions: _questions,
        conversationId: _conversationId,
        conversation: _messages,
      );
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(role: 'assistant', text: turn.reply));
        _finished = turn.finished;
        _conversationId = turn.conversationId;
      });
      if (_speakerOn) _tts.speak(turn.reply);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // El error se ve en el chat, pero no se manda a la IA
        _messages.add(
          ChatMessage(
            role: 'assistant',
            text: e.toString().replaceFirst('Exception: ', ''),
            isError: true,
          ),
        );
        // Si falló la respuesta, se devuelve al campo para reintentar
        if (text != null) {
          _messages.removeWhere((m) => m.isUser && m.text == text);
          _input.text = text;
        }
      });
    } finally {
      if (mounted) setState(() => _waiting = false);
      _scrollToEnd();
    }
  }

  void _restart() {
    _tts.stop();
    setState(() {
      _messages.clear();
      _finished = false;
      _conversationId = null; // otra entrevista = otra conversación
    });
    _next();
  }

  void _toggleSpeaker() {
    setState(() => _speakerOn = !_speakerOn);
    if (!_speakerOn) _tts.stop();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final progress = _finished ? 1.0 : (_asked / _questions).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Entrevista de práctica'),
        actions: [
          IconButton(
            tooltip: _speakerOn ? 'Silenciar voz' : 'Activar voz',
            icon: Icon(_speakerOn ? Icons.volume_up : Icons.volume_off),
            onPressed: _toggleSpeaker,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: progress,
            backgroundColor: AppColors.border,
          ),
        ),
      ),
      body: Column(
        children: [
          _buildContext(),
          Expanded(
            child: ListView(
              // Al deslizar se cierra el teclado
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                for (final m in _messages) _Bubble(message: m),
                if (_waiting) const _Thinking(),
              ],
            ),
          ),
          if (_finished)
            _buildFinished()
          // Si falló la primera pregunta, no hay qué responder: reintentar
          else if (_asked == 0 && !_waiting && _messages.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  onPressed: _restart,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              ),
            )
          else
            _buildInput(),
        ],
      ),
    );
  }

  /// Contra qué se practica: el CV y la vacante (o entrevista general).
  Widget _buildContext() {
    final vacancy = widget.vacancy;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      color: AppColors.surfaceLight,
      child: Row(
        children: [
          const Halo(size: 44, child: BlobCharacter(size: 32)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vacancy == null
                      ? 'Entrevista general'
                      : '${vacancy.title} · ${vacancy.company}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  _finished
                      ? 'Entrevista terminada'
                      : 'Pregunta ${_asked.clamp(1, _questions)} de $_questions'
                            ' · ${widget.resume.fileName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInput() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                enabled: !_waiting,
                textInputAction: TextInputAction.send,
                onSubmitted: _next,
                decoration: InputDecoration(
                  hintText: 'Responde hablando o escribe…',
                  // Al empezar a hablar se calla al entrevistador
                  suffixIcon: MicButton(
                    onStart: _tts.stop,
                    onText: (text, _) => _input.text = text,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _waiting ? null : () => _next(_input.text),
              style: IconButton.styleFrom(backgroundColor: AppColors.ink),
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinished() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Salir'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _restart,
                icon: const Icon(Icons.replay),
                label: const Text('Otra entrevista'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;

  const _Bubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final user = message.isUser;
    final color = message.isError
        ? AppColors.error.withValues(alpha: 0.1)
        : user
        ? AppColors.ink
        : AppColors.surface;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(18),
          border: user ? null : Border.all(color: AppColors.border),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            color: message.isError
                ? AppColors.error
                : user
                ? Colors.white
                : AppColors.textPrimary,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Text(
              'El entrevistador está pensando…',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
