import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/api_client.dart';
import 'bloc/water_cubit.dart';
import 'data/water_repository.dart';
import 'ui/water_irrigation_view.dart';

/// "irrigation" tab: port of the web `WaterIrrigationView` (Advanced Smart
/// Irrigation). Rendered inside the shell, so no AppBar.
class WaterIrrigationScreen extends StatelessWidget {
  const WaterIrrigationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return BlocProvider(
      create: (_) => WaterCubit(WaterRepository(api), userId: api.userId)..loadContext(),
      child: const WaterIrrigationView(),
    );
  }
}
