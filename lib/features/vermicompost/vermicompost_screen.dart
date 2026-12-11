import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/api_client.dart';
import 'bloc/vermicompost_cubit.dart';
import 'data/vermicompost_repository.dart';
import 'ui/vermicompost_view.dart';

/// "vermicompost" tab: port of the web `VermicompostView`. Rendered inside
/// the shell, so no AppBar.
class VermicompostScreen extends StatelessWidget {
  const VermicompostScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => VermicompostCubit(VermicompostRepository(context.read<ApiClient>())),
      child: const VermicompostView(),
    );
  }
}
