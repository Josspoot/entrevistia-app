import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../../../shared/brand/brand.dart';
import '../../../shared/character/blob_character.dart';
import '../../vacancies/models/vacancy.dart';
import '../../vacancies/services/vacancy_service.dart';
import '../../../core/app_settings.dart';
import '../../interview/screens/interview_screen.dart';
import '../../voice_call/screens/voice_call_screen.dart';
import '../../voice_call/services/voice_call_service.dart';
import '../models/resume.dart';
import '../services/resume_service.dart';

/// Revisión de un CV: elegir vacante (opcional), analizar y ver resultados.
class ResumeReviewScreen extends StatefulWidget {
  final Resume resume;
  final Vacancy? vacancy;

  const ResumeReviewScreen({super.key, required this.resume, this.vacancy});

  @override
  State<ResumeReviewScreen> createState() => _ResumeReviewScreenState();
}

class _ResumeReviewScreenState extends State<ResumeReviewScreen> {
  // Nombres en español de las secciones que detecta la IA
  static const _sectionNames = {
    'contact': 'Contacto',
    'summary': 'Perfil',
    'experience': 'Experiencia',
    'education': 'Educación',
    'skills': 'Habilidades',
    'projects': 'Proyectos',
    'languages': 'Idiomas',
  };

  final _service = ResumeService();
  final _blobKey = GlobalKey<BlobCharacterState>();

  List<Vacancy> _vacancies = [];
  late int? _vacancyId = widget.vacancy?.id;
  ResumeReview? _review;
  bool _loading = true; // cargando la última revisión
  bool _analyzing = false;

  @override
  void initState() {
    super.initState();
    VacancyService()
        .getVacancies()
        .then((list) {
          if (mounted) setState(() => _vacancies = list);
        })
        .catchError((_) {});
    // Si viene desde una vacante, se analiza de una vez contra ella
    if (widget.vacancy != null) {
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _analyze());
    } else {
      _loadLatest();
    }
  }

  Future<void> _loadLatest() async {
    try {
      final review = await _service.latestReview(widget.resume.id);
      if (!mounted) return;
      setState(() {
        _review = review;
        _vacancyId = review?.vacancyId;
      });
    } catch (_) {
      // Sin revisión previa: se muestra el botón de analizar
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _analyze() async {
    setState(() => _analyzing = true);
    _blobKey.currentState?.setThinking(true);
    try {
      final review = await _service.review(
        widget.resume.id,
        vacancyId: _vacancyId,
      );
      if (!mounted) return;
      setState(() => _review = review);
      // El blob reacciona al puntaje
      if (review.score >= 70) {
        _blobKey.currentState?.nodYes();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      _blobKey.currentState?.setThinking(false);
      if (mounted) setState(() => _analyzing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Revisión de CV')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              // Al deslizar se cierra el teclado
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _buildHeader(),
                const SizedBox(height: 16),
                _buildVacancyPicker(),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _analyzing ? null : _analyze,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(
                    _analyzing
                        ? 'Analizando… puede tardar unos segundos'
                        : _review == null
                        ? 'Analizar mi CV'
                        : 'Analizar de nuevo',
                  ),
                ),
                const SizedBox(height: 8),
                // Entrevista por voz con este CV y la vacante elegida
                // Entrevista de práctica: en llamada (voz en tiempo real) o escrita
                OutlinedButton.icon(
                  onPressed: _analyzing ? null : _openCallInterview,
                  icon: const Icon(Icons.call_outlined),
                  label: const Text('Entrevista en llamada'),
                ),
                TextButton.icon(
                  onPressed: _analyzing ? null : _openInterview,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Practicar por escrito'),
                ),
                if (_review != null && !_analyzing) ..._buildResults(_review!),
              ],
            ),
    );
  }

  void _openCallInterview() {
    final vacancy = _selectedVacancy;
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceCallScreen(
          interview: InterviewCall(
            resumeId: widget.resume.id,
            vacancyId: vacancy?.id,
            title: vacancy == null
                ? 'Entrevista general'
                : '${vacancy.title} · ${vacancy.company}',
            questions: AppSettings.interviewQuestions,
          ),
        ),
      ),
    );
  }

  /// La vacante elegida en el selector (o ninguna: entrevista general).
  Vacancy? get _selectedVacancy =>
      _vacancies.where((v) => v.id == _vacancyId).firstOrNull ??
      (widget.vacancy?.id == _vacancyId ? widget.vacancy : null);

  void _openInterview() {
    // La vacante elegida en el selector (o ninguna: entrevista general)
    final vacancy =
        _vacancies.where((v) => v.id == _vacancyId).firstOrNull ??
        (widget.vacancy?.id == _vacancyId ? widget.vacancy : null);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            InterviewScreen(resume: widget.resume, vacancy: vacancy),
      ),
    );
  }

  Widget _buildHeader() {
    final review = _review;
    return Row(
      children: [
        Halo(size: 110, child: BlobCharacter(key: _blobKey, size: 72)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.resume.fileName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _analyzing
                    ? 'Leyendo tu CV…'
                    : review == null
                    ? 'Aún no lo analizas'
                    : _verdict(review.score),
              ),
            ],
          ),
        ),
        if (review != null && !_analyzing) _ScoreRing(score: review.score),
      ],
    );
  }

  Widget _buildVacancyPicker() {
    return DropdownButtonFormField<int?>(
      initialValue: _vacancyId,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Comparar con una vacante (opcional)',
      ),
      items: [
        const DropdownMenuItem(value: null, child: Text('Revisión general')),
        for (final v in _vacancies)
          DropdownMenuItem(
            value: v.id,
            child: Text(
              '${v.title} · ${v.company}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _analyzing ? null : (id) => setState(() => _vacancyId = id),
    );
  }

  List<Widget> _buildResults(ResumeReview r) {
    return [
      const SizedBox(height: 24),
      _SectionTitle('Desglose del puntaje'),
      _ScoreBar('Estructura', r.structure),
      _ScoreBar('Calidad de redacción', r.quality),
      if (r.match != null) _ScoreBar('Ajuste con la vacante', r.match!),
      const SizedBox(height: 20),
      _SectionTitle('Secciones'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in _sectionNames.entries)
            _Pill(label: entry.value, ok: r.sections[entry.key] ?? false),
        ],
      ),
      if (r.requirements.isNotEmpty) ...[
        const SizedBox(height: 20),
        _SectionTitle('Requisitos de ${r.vacancyTitle ?? 'la vacante'}'),
        for (final req in r.requirements) _RequirementTile(req),
      ],
      if (r.strengths.isNotEmpty) ...[
        const SizedBox(height: 20),
        _SectionTitle('Fortalezas'),
        for (final s in r.strengths)
          _Bullet(icon: Icons.check_circle, color: AppColors.success, text: s),
      ],
      if (r.improvements.isNotEmpty) ...[
        const SizedBox(height: 20),
        _SectionTitle('Qué mejorar'),
        for (final i in r.improvements) _ImprovementCard(i),
      ],
      if (r.skills.isNotEmpty) ...[
        const SizedBox(height: 20),
        _SectionTitle('Habilidades detectadas'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in r.skills)
              Chip(
                label: Text(s),
                backgroundColor: AppColors.surface,
                side: BorderSide(color: AppColors.border),
              ),
          ],
        ),
      ],
    ];
  }

  String _verdict(int score) {
    if (score >= 85) return '¡Excelente! Tu CV está listo para enviarse.';
    if (score >= 70) return 'Buen CV. Con unos ajustes queda muy bien.';
    if (score >= 50) return 'Va por buen camino, pero necesita mejoras.';
    return 'Tu CV necesita trabajo. Revisa las sugerencias.';
  }
}

/// Anillo con el puntaje de 0 a 100; el color cambia según el resultado.
class _ScoreRing extends StatelessWidget {
  final int score;

  const _ScoreRing({required this.score});

  @override
  Widget build(BuildContext context) {
    final color = score >= 70
        ? AppColors.success
        : score >= 50
        ? AppColors.tertiary
        : AppColors.error;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: score / 100),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => SizedBox(
        width: 76,
        height: 76,
        child: CustomPaint(
          painter: _RingPainter(value, color),
          child: Center(
            child: Text(
              '${(value * 100).round()}',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;

  _RingPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect.deflate(4),
      0,
      2 * pi,
      false,
      stroke..color = AppColors.border,
    );
    // Empieza arriba (-90°) y avanza en el sentido del reloj
    canvas.drawArc(
      rect.deflate(4),
      -pi / 2,
      2 * pi * progress,
      false,
      stroke..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}

class _ScoreBar extends StatelessWidget {
  final String label;
  final ScorePart part;

  const _ScoreBar(this.label, this.part);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                '${part.points} / ${part.max}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: part.max == 0 ? 0 : part.points / part.max,
              minHeight: 8,
              backgroundColor: AppColors.border,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool ok;

  const _Pill({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ok ? AppColors.mint : AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ok ? AppColors.mint : AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check : Icons.close,
            size: 16,
            color: ok ? AppColors.onPastel : AppColors.textHint,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: ok ? AppColors.textPrimary : AppColors.textHint,
            ),
          ),
        ],
      ),
    );
  }
}

class _RequirementTile extends StatelessWidget {
  final RequirementCheck req;

  const _RequirementTile(this.req);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            req.met ? Icons.check_circle : Icons.radio_button_unchecked,
            color: req.met ? AppColors.success : AppColors.textHint,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  req.requirement,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  req.met ? '“${req.evidence}”' : 'No se encontró en tu CV',
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _Bullet({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: AppColors.textPrimary)),
          ),
        ],
      ),
    );
  }
}

class _ImprovementCard extends StatelessWidget {
  final Improvement improvement;

  const _ImprovementCard(this.improvement);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.tips_and_updates,
                color: AppColors.tertiary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  improvement.issue,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(improvement.suggestion),
        ],
      ),
    );
  }
}
