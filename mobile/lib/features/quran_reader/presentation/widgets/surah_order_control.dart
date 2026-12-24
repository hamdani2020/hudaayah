import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/path_order.dart';

/// Two-option control for the surah order, shared by the Read and Learn tabs.
/// Reads and saves [pathOrderProvider], so both tabs always agree.
class SurahOrderControl extends ConsumerWidget {
  const SurahOrderControl({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order =
        ref.watch(pathOrderProvider).valueOrNull ?? PathOrder.shortestFirst;
    return SegmentedButton<PathOrder>(
      key: const Key('surah_order_control'),
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      segments: [
        for (final o in PathOrder.values)
          ButtonSegment(value: o, label: Text(o.label)),
      ],
      selected: {order},
      onSelectionChanged: (s) =>
          ref.read(pathOrderProvider.notifier).setOrder(s.first),
    );
  }
}

/// A heading with the order control on the same line. Both shrink a little on
/// narrow phones instead of overflowing.
class HeadingWithOrderControl extends StatelessWidget {
  const HeadingWithOrderControl({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineSmall;
    // Both parts take at most their share and shrink to fit, so neither can
    // push the other out on a narrow phone.
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          flex: 2,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(title, style: style, maxLines: 1),
          ),
        ),
        const SizedBox(width: 8),
        const Flexible(
          flex: 3,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerEnd,
            child: SurahOrderControl(),
          ),
        ),
      ],
    );
  }
}
