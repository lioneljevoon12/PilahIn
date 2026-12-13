/// Satu pertanyaan klarifikasi dari AI dengan 2 sampai 4 pilihan jawaban.
class FollowUp {
  const FollowUp({required this.question, required this.options});

  static const int maxQuestionLength = 100;
  static const int minOptions = 2;
  static const int maxOptions = 4;
  static const int maxOptionLength = 40;

  final String question;
  final List<String> options;

  static String _collapse(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _truncate(String text, int max) =>
      text.length > max ? text.substring(0, max).trim() : text;

  /// Mengurai dengan toleran. `null` jika pertanyaan kosong atau pilihan kurang dari
  /// [minOptions] setelah dirapikan (kosong dan kembar dibuang, dipotong ke [maxOptions]).
  static FollowUp? tryParse(Object? data) {
    if (data is! Map) return null;

    final rawQuestion = data['question'];
    final question = rawQuestion is String ? _truncate(_collapse(rawQuestion), maxQuestionLength) : '';
    if (question.isEmpty) return null;

    final options = <String>[];
    final seen = <String>{};
    final rawOptions = data['options'];
    if (rawOptions is List) {
      for (final item in rawOptions) {
        if (item is! String) continue;
        final option = _truncate(_collapse(item), maxOptionLength);
        if (option.isEmpty) continue;
        if (!seen.add(option.toLowerCase())) continue;
        options.add(option);
        if (options.length >= maxOptions) break;
      }
    }
    if (options.length < minOptions) return null;

    return FollowUp(question: question, options: List.unmodifiable(options));
  }
}

/// Pertanyaan yang diajukan dan jawaban yang dipilih pengguna. Dikirim ke server pada
/// putaran kedua supaya server tetap tanpa state.
class Clarification {
  const Clarification({required this.question, required this.answer});

  final String question;
  final String answer;

  Map<String, String> toJson() => {'question': question, 'answer': answer};
}
