import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../services/conversation_service.dart';
import 'conversation_detail_screen.dart';

/// Lista del historial (chats del asistente o entrevistas).
/// Con [pickToContinue] al tocar una se regresa su id (el asistente la
/// continúa); si no, se abre para leerla.
class ConversationsScreen extends StatefulWidget {
  final String type; // ASSISTANT o INTERVIEW
  final String title;
  final bool pickToContinue;

  const ConversationsScreen({
    super.key,
    required this.type,
    required this.title,
    this.pickToContinue = false,
  });

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _service = ConversationService();
  List<ConversationSummary> _items = [];
  bool _loading = true;
  String? _error;

  bool get _isInterview => widget.type == 'INTERVIEW';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _service.list(widget.type);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _confirmDelete(ConversationSummary c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Borrar del historial'),
        content: Text('Se borrará "${c.title}" con todos sus mensajes.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      await _service.delete(c.id);
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
      return false;
    }
  }

  void _open(ConversationSummary c) {
    if (widget.pickToContinue) {
      Navigator.pop(context, c.id);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConversationDetailScreen(id: c.id, title: c.title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _Empty(
        icon: Icons.wifi_off,
        text: _error!,
        action: FilledButton(onPressed: _load, child: const Text('Reintentar')),
      );
    }
    if (_items.isEmpty) {
      return _Empty(
        icon: _isInterview
            ? Icons.record_voice_over_outlined
            : Icons.forum_outlined,
        text: _isInterview
            ? 'Aún no tienes entrevistas guardadas.'
            : 'Aún no tienes conversaciones guardadas.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final c = _items[i];
          // Deslizar a la izquierda para borrar
          return Dismissible(
            key: ValueKey(c.id),
            direction: DismissDirection.endToStart,
            confirmDismiss: (_) => _confirmDelete(c),
            onDismissed: (_) => setState(() => _items.removeAt(i)),
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              decoration: BoxDecoration(
                color: AppColors.error,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.delete_outline, color: Colors.white),
            ),
            child: Card(
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: AppColors.border),
              ),
              child: ListTile(
                leading: Icon(
                  _isInterview
                      ? Icons.record_voice_over_outlined
                      : Icons.forum_outlined,
                  color: AppColors.accent,
                ),
                title: Text(
                  c.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _isInterview
                      ? '${_date(c.updatedAt)} · ${c.finished ? 'Terminada' : 'Sin terminar'}'
                      : _date(c.updatedAt),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(c),
              ),
            ),
          );
        },
      ),
    );
  }

  String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const _Empty({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: AppColors.primaryLight),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
