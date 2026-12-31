import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/whole_words_text.dart';
import '../../reader/presentation/reader_providers.dart';

/// One switch for the whole app: the interface and the look of books.
class LowVisionSwitch extends ConsumerWidget {
  final EdgeInsetsGeometry? contentPadding;

  const LowVisionSwitch({super.key, this.contentPadding});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchListTile(
    contentPadding: contentPadding,
    // In very large print the title needs the whole width.
    secondary: MediaQuery.textScalerOf(context).scale(10) > 14
        ? null
        : const Icon(Icons.visibility),
    title: const WholeWordsText('Для слабовидящих'),
    subtitle: const WholeWordsText('Крупный текст и высокий контраст в приложении и книгах'),
    value: ref.watch(lowVisionProvider),
    onChanged: (on) {
      ref.read(lowVisionProvider.notifier).set(on);
      unawaited(ref.read(readerSettingsProvider.notifier).setLowVision(on));
    },
  );
}
