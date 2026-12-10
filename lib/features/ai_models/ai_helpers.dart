import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/context/farm_context.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/sse.dart';

/// Shared bits of the AI screens (advanced AI, crop, yield, satellite, leaf,
/// consultant).

/// Web `t.section.key || "fallback"`.
String wtOr(BuildContext context, String path, String fallback) =>
    WebT.has(path) ? context.wt(path) : fallback;

/// Web `window.alert(msg)`.
Future<void> showWebAlert(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
        ),
      ],
    ),
  );
}

/// The shell provides [FarmContextCubit]; tolerate its absence (tests).
FarmContextCubit? maybeFarmContext(BuildContext context) {
  try {
    return context.read<FarmContextCubit>();
  } catch (_) {
    return null;
  }
}

/// Runs an SSE stream with a cancellable subscription (web AbortController).
/// [run] completes with `true` when the stream ended, `false` when [cancel]
/// stopped it, and throws what the stream threw.
class SseRun {
  StreamSubscription<SseEvent>? _sub;
  Completer<bool>? _done;

  bool get active => _done != null && !_done!.isCompleted;

  Future<bool> run(Stream<SseEvent> stream, void Function(SseEvent event) onEvent) {
    cancel();
    final done = Completer<bool>();
    _done = done;
    _sub = stream.listen(
      onEvent,
      onError: (Object e, StackTrace st) {
        if (!done.isCompleted) done.completeError(e, st);
      },
      onDone: () {
        if (!done.isCompleted) done.complete(true);
      },
      cancelOnError: true,
    );
    return done.future;
  }

  void cancel() {
    _sub?.cancel();
    _sub = null;
    final d = _done;
    if (d != null && !d.isCompleted) d.complete(false);
  }
}
