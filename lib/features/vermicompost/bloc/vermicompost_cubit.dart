import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/app_exception.dart';
import '../data/vermicompost_models.dart';
import '../data/vermicompost_repository.dart';

class VermicompostState extends Equatable {
  const VermicompostState({
    this.tab = 'guide',
    this.beds = const [],
    this.loading = false,
    this.error,
    this.openBed,
    this.logs = const {},
    this.busy = const {},
  });

  /// `guide` (default) or `beds`.
  final String tab;
  final List<VermiBed> beds;
  final bool loading;

  /// null = no error; '' = the generic "Something went wrong" text.
  final String? error;
  final int? openBed;
  final Map<int, List<VermiLog>> logs;

  /// Beds whose "Log" request is in flight.
  final Set<int> busy;

  VermicompostState copyWith({
    String? tab,
    List<VermiBed>? beds,
    bool? loading,
    String? error,
    bool clearError = false,
    int? openBed,
    bool clearOpenBed = false,
    Map<int, List<VermiLog>>? logs,
    Set<int>? busy,
  }) =>
      VermicompostState(
        tab: tab ?? this.tab,
        beds: beds ?? this.beds,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        openBed: clearOpenBed ? null : (openBed ?? this.openBed),
        logs: logs ?? this.logs,
        busy: busy ?? this.busy,
      );

  @override
  List<Object?> get props => [tab, beds, loading, error, openBed, logs, busy];
}

/// Logic of the web `VermicompostView` (guide + beds CRUD + logs).
class VermicompostCubit extends Cubit<VermicompostState> {
  VermicompostCubit(this._repo) : super(const VermicompostState());

  final VermicompostRepository _repo;

  static String _msg(Object e) => e is AppException ? e.message : '';

  /// The beds list loads whenever the beds tab is shown.
  void setTab(String tab) {
    emit(state.copyWith(tab: tab));
    if (tab == 'beds') load();
  }

  Future<void> load() async {
    emit(state.copyWith(loading: true));
    try {
      final beds = await _repo.beds();
      if (isClosed) return;
      emit(state.copyWith(beds: beds, clearError: true));
    } catch (e) {
      if (!isClosed) emit(state.copyWith(error: _msg(e)));
    } finally {
      if (!isClosed) emit(state.copyWith(loading: false));
    }
  }

  /// Returns true when saved (the form closes). A blank name silently does
  /// nothing, as on the web.
  Future<bool> saveBed(BedForm form) async {
    if (form.name.trim().isEmpty) return false;
    try {
      await _repo.saveBed(form);
      load();
      return true;
    } catch (e) {
      if (!isClosed) emit(state.copyWith(error: _msg(e)));
      return false;
    }
  }

  /// Called after the confirmation; errors are ignored and the list reloads.
  Future<void> deleteBed(int id) async {
    try {
      await _repo.deleteBed(id);
    } catch (_) {}
    await load();
  }

  void toggleBed(int id) {
    if (state.openBed == id) {
      emit(state.copyWith(clearOpenBed: true));
      return;
    }
    emit(state.copyWith(openBed: id));
    _loadLogs(id);
  }

  Future<void> _loadLogs(int id) async {
    List<VermiLog> logs;
    try {
      logs = await _repo.logs(id);
    } catch (_) {
      logs = const [];
    }
    if (!isClosed) emit(state.copyWith(logs: {...state.logs, id: logs}));
  }

  /// Returns true when the entry was saved (the amount/moisture/temp/note
  /// fields are cleared).
  Future<bool> addLog(int bedId, {
    required String logType,
    required String amount,
    required String moisture,
    required String temp,
    required String note,
  }) async {
    emit(state.copyWith(busy: {...state.busy, bedId}));
    try {
      await _repo.addLog(bedId, logType: logType, amount: amount, moisture: moisture, temp: temp, note: note);
      await _loadLogs(bedId);
      load();
      return true;
    } catch (_) {
      return false;
    } finally {
      if (!isClosed) emit(state.copyWith(busy: {...state.busy}..remove(bedId)));
    }
  }
}
