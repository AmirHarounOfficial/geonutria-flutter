import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/web_t.dart';
import '../../bloc/control_cubit.dart';
import 'schedule_builder_sheet.dart';
import 'schedule_item.dart';

/// Compact list of automation rules for screens outside the Control tab (the
/// dashboard imports it). Hidden when there are no actuators.
class SchedulesCard extends StatelessWidget {
  const SchedulesCard({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ControlCubit, ControlState>(
      builder: (context, state) {
        if (state.actuators.isEmpty) return const SizedBox.shrink();
        final statusById = state.automation?.byId ?? const {};
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.schedule, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.wt('control.activeSchedules'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => openScheduleBuilder(context, null),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(
                      context
                          .wt('control.newRule')
                          .replaceFirst(RegExp(r'^\+\s*'), ''),
                    ),
                  ),
                ],
              ),
              if (state.schedules.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    context.wt('control.noSchedules'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                for (final s in state.schedules) ...[
                  ScheduleItem(
                    key: ValueKey(s.id),
                    schedule: s,
                    statusItem: s.id == null ? null : statusById[s.id],
                  ),
                  const SizedBox(height: 12),
                ],
            ],
          ),
        );
      },
    );
  }
}
