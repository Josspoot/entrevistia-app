import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../../../shared/brand/brand.dart';
import '../../../shared/character/blob_character.dart';
import '../../../shared/voice/mic_button.dart';
import '../../vacancies/models/vacancy.dart';
import '../../vacancies/screens/vacancy_detail_screen.dart';
import '../../vacancies/services/vacancy_service.dart';
import '../../vacancies/widgets/vacancy_card.dart';
import '../../conversations/screens/conversations_screen.dart';
import '../../voice_call/screens/voice_call_screen.dart';
import '../../conversations/services/conversation_service.dart';
import '../services/assistant_service.dart';

/// Chat con el asistente de vacantes (Gemini a través de Spring Boot).
/// Se puede escribir o dictar con el micrófono.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  static const _suggestions = [
    '¿Qué vacante de tecnología paga más?',
    'Recomiéndame 3 vacantes remotas',
    '¿Qué hay de diseño en Mérida?',
    'Vacantes de más de \$20,000',
  ];

  final _assistant = AssistantService();
  final _input = TextEditingController();
  final _scroll = ScrollController();

  final List<ChatMessage> _messages = [];
  // Vacantes por id, para mostrar las que menciona la IA como tarjetas
  Map<int, Vacancy> _vacancies = {};
  bool _waiting = false;
  // Conversación del historial donde se guarda este chat (null = nueva)
  int? _conversationId;

  @override
  void initState() {
    super.initState();
    VacancyService()
        .getVacancies()
        .then((list) {
          if (!mounted) return;
          setState(() => _vacancies = {for (final v in list) v.id!: v});
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _waiting) return;

    setState(() {
      _messages.add(ChatMessage(role: 'user', text: text));
      _waiting = true;
    });
    _input.clear();
    _scrollToEnd();

    ChatMessage answer;
    try {
      final (reply, id) = await _assistant.ask(
        _messages,
        conversationId: _conversationId,
      );
      answer = reply;
      _conversationId = id;
    } catch (e) {
      answer = ChatMessage(
        role: 'assistant',
        text: e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
    if (!mounted) return;
    setState(() {
      _messages.add(answer);
      _waiting = false;
    });
    _scrollToEnd();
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

  /// Empieza un chat nuevo (el anterior queda guardado en el historial).
  void _newChat() {
    setState(() {
      _messages.clear();
      _conversationId = null;
    });
  }

  /// Abre el historial; si se elige una conversación, se carga para seguirla.
  Future<void> _openHistory() async {
    final id = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => const ConversationsScreen(
          type: 'ASSISTANT',
          title: 'Mis conversaciones',
          pickToContinue: true,
        ),
      ),
    );
    if (id == null) return;
    try {
      final messages = await ConversationService().messages(id);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(messages);
        _conversationId = id;
      });
      _scrollToEnd();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  void _openVacancy(Vacancy vacancy) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => VacancyDetailScreen(vacancy: vacancy)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asistente de vacantes'),
        actions: [
          // Llamada de voz en tiempo real con el asistente
          IconButton(
            tooltip: 'Llamar al asistente',
            icon: const Icon(Icons.call_outlined),
            onPressed: _waiting
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      fullscreenDialog: true,
                      builder: (_) => const VoiceCallScreen(),
                    ),
                  ),
          ),
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Nueva conversación',
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: _waiting ? null : _newChat,
            ),
          IconButton(
            tooltip: 'Historial',
            icon: const Icon(Icons.history),
            onPressed: _waiting ? null : _openHistory,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _messages.isEmpty ? _buildWelcome() : _buildChat()),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildWelcome() {
    return ListView(
      // Al deslizar se cierra el teclado
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(24),
      children: [
        Center(child: const Halo(size: 190, child: BlobCharacter(size: 120))),
        const SizedBox(height: 8),
        Text(
          '¿Qué vacante buscas?',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Pregúntame por salarios, áreas o modalidades. '
          'Solo respondo con vacantes reales del catálogo.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _suggestions)
              ActionChip(
                label: Text(s),
                backgroundColor: AppColors.surface,
                side: BorderSide(color: AppColors.border),
                shape: const StadiumBorder(),
                onPressed: () => _send(s),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildChat() {
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      itemCount: _messages.length + (_waiting ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == _messages.length) return const _TypingBubble();
        final message = _messages[i];
        return Column(
          crossAxisAlignment: message.isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            _Bubble(message: message),
            // Tarjetas de las vacantes que mencionó la IA
            for (final id in message.vacancyIds)
              if (_vacancies[id] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: VacancyCard(
                    vacancy: _vacancies[id]!,
                    onTap: () => _openVacancy(_vacancies[id]!),
                  ),
                ),
          ],
        );
      },
    );
  }

  Widget _buildInputBar() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Escribe o dicta tu pregunta…',
                  fillColor: AppColors.surfaceLight,
                  suffixIcon: MicButton(
                    onText: (text, isFinal) {
                      _input.text = text;
                      if (isFinal) _send();
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              onPressed: _waiting ? null : _send,
              icon: const Icon(Icons.arrow_upward),
              style: IconButton.styleFrom(backgroundColor: AppColors.primary),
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
    final Color background = user
        ? AppColors.primary
        : message.isError
        ? AppColors.error.withValues(alpha: 0.1)
        : AppColors.surface;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.8,
      ),
      decoration: BoxDecoration(
        color: background,
        border: user ? null : Border.all(color: AppColors.border),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(user ? 18 : 4),
          bottomRight: Radius.circular(user ? 4 : 18),
        ),
      ),
      child: Text(
        message.text,
        style: TextStyle(
          color: user
              ? Colors.white
              : message.isError
              ? AppColors.error
              : AppColors.textPrimary,
          height: 1.35,
        ),
      ),
    );
  }
}

/// Tres puntos que suben y bajan mientras la IA responde.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(18),
        ),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Transform.translate(
                  // Cada punto va un tercio de vuelta atrás del anterior
                  offset: Offset(
                    0,
                    -4 *
                        (0.5 - ((_controller.value - i / 3) % 1 - 0.5).abs()) *
                        2,
                  ),
                  child: Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: AppColors.textHint,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
