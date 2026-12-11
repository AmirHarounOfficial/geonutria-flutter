import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/context/farm_context.dart';
import '../../core/network/api_client.dart';
import 'bloc/pesticide_cubit.dart';
import 'data/pesticide_repository.dart';
import 'ui/pesticide_view.dart';

/// "pesticide" tab: port of the web `PesticideRecommenderView` (AgriBot).
/// Rendered inside the shell, so no AppBar.
class PesticideScreen extends StatelessWidget {
  const PesticideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return BlocProvider(
      create: (ctx) => PesticideCubit(
        PesticideRepository(api),
        // The GlobalContextBar values, sent as `context` (web `globalContext`).
        readContext: () {
          try {
            return ctx.read<FarmContextCubit>().state.asRequestContext;
          } catch (_) {
            return <String, dynamic>{};
          }
        },
      )..loadMaterials(),
      child: const PesticideView(),
    );
  }
}
