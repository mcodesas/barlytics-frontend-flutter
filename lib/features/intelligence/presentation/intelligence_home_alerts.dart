import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../deportes/presentation/widgets/sports_agenda_widget.dart';
import 'intelligence_alerts_card.dart';

/// Unified home section. The parent checks the active menu; the alerts API
/// independently verifies branch, user and per-rule permissions.
class IntelligenceHomeAlerts extends ConsumerWidget {
  const IntelligenceHomeAlerts({
    super.key,
    required this.branch,
    required this.showBusiness,
    required this.showSports,
  });

  final int branch;
  final bool showBusiness;
  final bool showSports;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!showBusiness && !showSports) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSports) const SportsAgendaWidget(compact: true),
        if (showSports && showBusiness) const SizedBox(height: 12),
        if (showBusiness)
          IntelligenceAlertsCard(
            key: ValueKey('alerts-$branch'),
            branch: branch, initiallyExpanded: false, compact: true,
          ),
      ],
    );
  }
}
