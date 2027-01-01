/// A test inside a book: numbered questions with their answers.
class QuizBlock {
  const QuizBlock({
    required this.question,
    required this.options,
    this.correctIndex,
  });

  final String question;
  final List<String> options;
  final int? correctIndex;
}

class QuizParser {
  static final _numberedQuestion = RegExp(
    r'^(?:\d+[\.\)]\s*|Q:\s*|Вопрос).*\?+$',
    caseSensitive: false,
  );
  static final _option = RegExp(r'^(?:[a-dA-D][\.\)]\s*|[-–]\s*|\d+[\.\)]\s*)(.+)$');
  static final _plainOption = RegExp(r'^(?:Да|Нет|Yes|No)$', caseSensitive: false);

  /// How many of [blocks], counted from the first, are one test: a numbered
  /// question and at least two answers. In fiction a question followed by a
  /// line with a dash is a dialogue, so a question without a number is not one.
  static int testLength(List<String> blocks) {
    if (blocks.isEmpty || !_numberedQuestion.hasMatch(blocks.first.trim())) return 0;
    final answers = blocks
        .skip(1)
        .map((b) => b.trim())
        .takeWhile(
          (b) => !b.endsWith('?') && (_option.hasMatch(b) || _plainOption.hasMatch(b)),
        )
        .length;
    return answers < 2 ? 0 : answers + 1;
  }

  /// Try to parse quiz content from a list of text blocks.
  /// Returns null if no quiz-like content is detected.
  static List<QuizBlock>? tryParse(List<String> blocks) {
    final quizzes = <QuizBlock>[];
    String? currentQuestion;
    final currentOptions = <String>[];

    for (final block in blocks) {
      final trimmed = block.trim();
      if (trimmed.isEmpty) continue;

      // Detect question patterns:
      // "1. What is...?" or "Q: What is...?" or "Что такое...?" or "Какой...?"
      final questionMatch = RegExp(
        r'^(?:\d+[\.\)]\s*|Q:\s*|Вопрос\s*\d*[:\.]?\s*)?(.+?)\?+$',
        caseSensitive: false,
      ).firstMatch(trimmed);

      // Only treat as question if it has a prefix OR is short enough
      final hasPrefix = RegExp(
        r'^(?:\d+[\.\)]\s*|Q:\s*|Вопрос)',
        caseSensitive: false,
      ).hasMatch(trimmed);
      final isShortQuestion = trimmed.length < 200;

      if (questionMatch != null && (hasPrefix || isShortQuestion)) {
        // Save previous question if exists
        if (currentQuestion != null && currentOptions.isNotEmpty) {
          quizzes.add(
            QuizBlock(
              question: currentQuestion,
              options: List.unmodifiable(currentOptions),
            ),
          );
        }
        currentQuestion = questionMatch.group(1) ?? trimmed;
        currentOptions.clear();
        continue;
      }

      // Detect answer options:
      // "a) ..." or "A. ..." or "- ..." or "1) ..." or "Правильный ответ: ..."
      final optionMatch = _option.firstMatch(trimmed);

      if (optionMatch != null && currentQuestion != null) {
        currentOptions.add(optionMatch.group(1)?.trim() ?? trimmed);
        continue;
      }

      // Detect correct answer marker
      final correctMatch = RegExp(
        r'(?:Правильный ответ|Ответ|Correct answer)[:\s]+(.+)',
        caseSensitive: false,
      ).firstMatch(trimmed);

      if (correctMatch != null && currentQuestion != null) {
        final answer = correctMatch.group(1)?.trim() ?? '';
        if (answer.isNotEmpty) {
          currentOptions.add('✓ $answer');
        }
        continue;
      }

      // Detect Yes/No questions (common in EPUB quizzes)
      if (currentQuestion != null &&
          (trimmed == 'Да' ||
              trimmed == 'Нет' ||
              trimmed.toLowerCase() == 'yes' ||
              trimmed.toLowerCase() == 'no')) {
        currentOptions.add(trimmed);
      }
    }

    // Save last question
    if (currentQuestion != null && currentOptions.isNotEmpty) {
      quizzes.add(
        QuizBlock(
          question: currentQuestion,
          options: List.unmodifiable(currentOptions),
        ),
      );
    }

    return quizzes.isEmpty ? null : quizzes;
  }
}
