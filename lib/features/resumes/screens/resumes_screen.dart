import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../../conversations/screens/conversations_screen.dart';
import '../../vacancies/models/vacancy.dart';
import '../models/resume.dart';
import '../services/resume_service.dart';
import 'resume_review_screen.dart';

/// Mis CVs: subir un PDF, verlos y abrir su revisión.
/// Si se abre desde una vacante, [vacancy] llega preseleccionada.
class ResumesScreen extends StatefulWidget {
  final Vacancy? vacancy;

  const ResumesScreen({super.key, this.vacancy});

  @override
  State<ResumesScreen> createState() => _ResumesScreenState();
}

class _ResumesScreenState extends State<ResumesScreen> {
  final _service = ResumeService();

  List<Resume> _resumes = [];
  bool _loading = true;
  bool _uploading = false;
  String? _error;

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
      final resumes = await _service.getResumes();
      if (mounted) setState(() => _resumes = resumes);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    // Solo deja elegir PDFs (null si la persona cancela)
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (file == null) return;

    setState(() => _uploading = true);
    try {
      final resume = await _service.upload(file.name, await file.readAsBytes());
      if (!mounted) return;
      setState(() => _resumes.insert(0, resume));
      _openReview(resume); // directo a analizarlo
    } catch (e) {
      _snack(_message(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _delete(Resume resume) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar CV'),
        content: Text(
          'Se borrará "${resume.fileName}" y todas sus revisiones.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _service.delete(resume.id);
      if (mounted) setState(() => _resumes.remove(resume));
    } catch (e) {
      _snack(_message(e));
    }
  }

  void _openReview(Resume resume) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ResumeReviewScreen(resume: resume, vacancy: widget.vacancy),
      ),
    );
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi CV'),
        actions: [
          IconButton(
            tooltip: 'Mis entrevistas',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ConversationsScreen(
                  type: 'INTERVIEW',
                  title: 'Mis entrevistas',
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _uploading ? null : _upload,
        backgroundColor: AppColors.ink,
        foregroundColor: Colors.white,
        icon: _uploading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.upload_file),
        label: Text(_uploading ? 'Subiendo…' : 'Subir PDF'),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _Empty(
        icon: Icons.wifi_off,
        title: _error!,
        action: FilledButton(onPressed: _load, child: const Text('Reintentar')),
      );
    }
    if (_resumes.isEmpty) {
      return const _Empty(
        icon: Icons.description_outlined,
        title: 'Sube tu CV en PDF',
        subtitle:
            'Lo analizamos con IA: estructura, logros, ortografía '
            'y qué tanto encaja con una vacante.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        if (widget.vacancy != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Elige el CV para compararlo con "${widget.vacancy!.title}".',
            ),
          ),
        for (final resume in _resumes)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppColors.border),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
              leading: const Icon(Icons.picture_as_pdf, color: AppColors.error),
              title: Text(
                resume.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${resume.pages} ${resume.pages == 1 ? 'página' : 'páginas'} · '
                '${_date(resume.createdAt)}',
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Eliminar',
                onPressed: () => _delete(resume),
              ),
              onTap: () => _openReview(resume),
            ),
          ),
        Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Usa un CV de prueba: el plan gratuito de la IA puede usar lo que '
            'envías para mejorar sus productos.',
            style: TextStyle(fontSize: 12, color: AppColors.textHint),
          ),
        ),
      ],
    );
  }

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const _Empty({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: AppColors.primaryLight),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle!, textAlign: TextAlign.center),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

String _message(Object e) => e.toString().replaceFirst('Exception: ', '');
