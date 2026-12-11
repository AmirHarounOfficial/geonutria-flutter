import 'dart:async';

/// App-wide event bus, the Flutter counterpart of the web app's window
/// CustomEvents (`credits-updated`, `session-expired`, `refresh-credits`,
/// `active-farm-changed`, `context-changed`, `automation-changed`,
/// `open-support`, `profile-updated`, `farms-changed`).
///
/// Features publish with [AppEvents.emit] and listen with [AppEvents.on].
sealed class AppEvent {
  const AppEvent();
}

/// `X-Credits-Remaining` / `X-Team-Credits` arrived on a response.
class CreditsUpdated extends AppEvent {
  const CreditsUpdated({required this.aiCredits, this.teamCredits, this.charged = 0});
  final int aiCredits;
  final int? teamCredits;
  final int charged;
}

/// The server rejected the saved token (HTTP 401 while signed in).
class SessionExpired extends AppEvent {
  const SessionExpired();
}

/// Re-read the balance from `GET /credits/balance`.
class RefreshCredits extends AppEvent {
  const RefreshCredits();
}

class ActiveFarmChanged extends AppEvent {
  const ActiveFarmChanged(this.farmId);
  final int? farmId;
}

/// The farm context changed on the server; [source] identifies the publisher
/// so it can ignore its own event.
class ContextChanged extends AppEvent {
  const ContextChanged({this.source});
  final String? source;
}

class AutomationChanged extends AppEvent {
  const AutomationChanged();
}

class FarmsChanged extends AppEvent {
  const FarmsChanged();
}

class ProfileUpdated extends AppEvent {
  const ProfileUpdated({this.name, this.picture});
  final String? name;
  final String? picture;
}

/// Open the support chat ([mode] `bot`, or an admin opening [userId]'s thread).
class OpenSupport extends AppEvent {
  const OpenSupport({this.mode, this.userId});
  final String? mode;
  final int? userId;
}

/// Switch the shell to a tab id (web `setActiveTab`).
class NavigateTab extends AppEvent {
  const NavigateTab(this.tab);
  final String tab;
}

class AppEvents {
  AppEvents._();

  static final StreamController<AppEvent> _bus = StreamController<AppEvent>.broadcast();

  static void emit(AppEvent event) => _bus.add(event);

  static Stream<AppEvent> get stream => _bus.stream;

  /// Typed subscription helper.
  static StreamSubscription<T> on<T extends AppEvent>(void Function(T event) handler) =>
      _bus.stream.where((e) => e is T).cast<T>().listen(handler);
}
