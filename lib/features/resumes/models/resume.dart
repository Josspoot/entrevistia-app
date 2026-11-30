/// CV subido por el usuario.
class Resume {
  final int id;
  final String fileName;
  final int pages;
  final DateTime createdAt;

  const Resume({
    required this.id,
    required this.fileName,
    required this.pages,
    required this.createdAt,
  });

  factory Resume.fromJson(Map<String, dynamic> json) => Resume(
    id: json['resumeId'] as int,
    fileName: json['fileName'] as String,
    pages: json['pages'] as int,
    createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
  );
}

/// Revisión de un CV. El puntaje lo calcula el backend con una fórmula fija;
/// Gemini solo aporta lo que detectó (secciones, fortalezas, mejoras…).
class ResumeReview {
  final int score;
  final int? vacancyId;
  final String? vacancyTitle;
  final ScorePart structure;
  final ScorePart quality;
  final ScorePart? match; // null si no se comparó con una vacante
  final Map<String, bool> sections;
  final List<String> strengths;
  final List<Improvement> improvements;
  final List<String> skills;
  final List<RequirementCheck> requirements;

  const ResumeReview({
    required this.score,
    required this.vacancyId,
    required this.vacancyTitle,
    required this.structure,
    required this.quality,
    required this.match,
    required this.sections,
    required this.strengths,
    required this.improvements,
    required this.skills,
    required this.requirements,
  });

  factory ResumeReview.fromJson(Map<String, dynamic> json) {
    final b = json['breakdown'] as Map<String, dynamic>;
    final a = json['analysis'] as Map<String, dynamic>;
    List<String> strings(String key) => (a[key] as List? ?? []).cast<String>();
    return ResumeReview(
      score: json['score'] as int,
      vacancyId: json['vacancyId'] as int?,
      vacancyTitle: json['vacancyTitle'] as String?,
      structure: ScorePart(b['structure'] as int, b['structureMax'] as int),
      quality: ScorePart(b['quality'] as int, b['qualityMax'] as int),
      match: b['match'] == null
          ? null
          : ScorePart(b['match'] as int, b['matchMax'] as int),
      sections: (a['sections'] as Map<String, dynamic>).cast<String, bool>(),
      strengths: strings('strengths'),
      improvements: [
        for (final i in a['improvements'] as List? ?? [])
          Improvement(i['issue'] as String, i['suggestion'] as String),
      ],
      skills: strings('skills'),
      requirements: [
        for (final r in a['requirements'] as List? ?? [])
          RequirementCheck(
            r['requirement'] as String,
            r['met'] as bool,
            r['evidence'] as String? ?? '',
          ),
      ],
    );
  }
}

class ScorePart {
  final int points;
  final int max;

  const ScorePart(this.points, this.max);
}

class Improvement {
  final String issue;
  final String suggestion;

  const Improvement(this.issue, this.suggestion);
}

class RequirementCheck {
  final String requirement;
  final bool met;
  final String evidence;

  const RequirementCheck(this.requirement, this.met, this.evidence);
}
