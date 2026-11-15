import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/navigation_service.dart';
import '../../providers/bill_detection_provider.dart';
import '../../screens/detected_bills_screen.dart';

/// "2 bills need a look" banner, shown on the Dues tab.
class DetectedBillsBanner extends ConsumerWidget {
  const DetectedBillsBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(billsToReviewCountProvider);
    if (count == 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Material(
        color: cs.tertiaryContainer,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap:
              () => NavigationService.navigateTo(
                context,
                const DetectedBillsScreen(),
              ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.mark_email_unread_outlined, color: cs.onTertiaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        count == 1 ? '1 bill needs a look' : '$count bills need a look',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: cs.onTertiaryContainer,
                        ),
                      ),
                      Text(
                        'Found in your SMS. Tap to confirm.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onTertiaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: cs.onTertiaryContainer),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
