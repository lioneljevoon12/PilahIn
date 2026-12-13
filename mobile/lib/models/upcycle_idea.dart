/// Satu ide kreasi dari barang bekas, lengkap dengan langkah singkat.
class UpcycleIdea {
  const UpcycleIdea({required this.title, required this.steps});

  static const int maxIdeas = 2;
  static const int maxTitleLength = 60;
  static const int minSteps = 2;
  static const int maxSteps = 4;

  final String title;
  final List<String> steps;

  /// Mengurai satu ide. `null` jika judul kosong atau langkahnya kurang dari [minSteps].
  static UpcycleIdea? tryParse(Object? data) {
    if (data is! Map) return null;

    final rawTitle = data['title'];
    var title = rawTitle is String ? rawTitle.trim() : '';
    if (title.length > maxTitleLength) {
      title = title.substring(0, maxTitleLength).trim();
    }

    final rawSteps = data['steps'];
    final steps = rawSteps is List
        ? rawSteps
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .take(maxSteps)
            .toList(growable: false)
        : const <String>[];

    if (title.isEmpty || steps.length < minSteps) return null;
    return UpcycleIdea(title: title, steps: steps);
  }

  /// Mengurai daftar ide, membuang yang tidak layak, dan memotong ke [maxIdeas].
  static List<UpcycleIdea> parseList(Object? data) {
    if (data is! List) return const [];
    final ideas = <UpcycleIdea>[];
    for (final item in data) {
      final idea = tryParse(item);
      if (idea == null) continue;
      ideas.add(idea);
      if (ideas.length >= maxIdeas) break;
    }
    return List.unmodifiable(ideas);
  }
}
