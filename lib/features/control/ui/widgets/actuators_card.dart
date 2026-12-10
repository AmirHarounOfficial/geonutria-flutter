import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/web_t.dart';
import '../../bloc/control_cubit.dart';
import 'actuator_card.dart';

/// Compact actuator list for screens outside the Control tab (the dashboard
/// imports it). Renders nothing when the account has no actuators.
class ActuatorsCard extends StatelessWidget {
  const ActuatorsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ControlCubit, ControlState>(
      builder: (context, state) {
        if (state.actuators.isEmpty) return const SizedBox.shrink();
        final auto = state.automation;
        final rules = auto?.rulesByActuator ?? const {};
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.power_settings_new, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    context.wt('control.manualControl'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final a in state.actuators) ...[
                ActuatorCard(
                  key: ValueKey(a.id),
                  actuator: a,
                  isOn: state.isOn(a),
                  automation: auto?.actuators['${a.id}'],
                  rules: rules[a.id] ?? const [],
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
