import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../../assistant/services/assistant_service.dart';
import '../services/conversation_service.dart';

/// Lectura de una conversación guardada (por ejemplo, una entrevista pasada
/// con su retroalimentación final).
class ConversationDetailScreen extends StatefulWidget {
  final int id;
  final String title;

  const ConversationDetailScreen({
    super.key,
    required this.id,
    required this.title,
  });

  @override
  State<ConversationDetailScreen> createState() =>
      _ConversationDetailScreenState();
}

class _ConversationDetailScreenState extends State<ConversationDetailScreen> {
  late final Future<List<ChatMessage>> _messages = ConversationService()
      .messages(widget.id);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: FutureBuilder<List<ChatMessage>>(
        future: _messages,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Text(
                snap.error.toString().replaceFirst('Exception: ', ''),
              ),
            );
          }
          final messages = snap.data!;
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: messages.length,
            itemBuilder: (_, i) {
              final m = messages[i];
              return Align(
                alignment: m.isUser
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.8,
                  ),
                  decoration: BoxDecoration(
                    color: m.isUser ? AppColors.ink : AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: m.isUser
                        ? null
                        : Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    m.text,
                    style: TextStyle(
                      color: m.isUser ? Colors.white : AppColors.textPrimary,
                      height: 1.35,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
