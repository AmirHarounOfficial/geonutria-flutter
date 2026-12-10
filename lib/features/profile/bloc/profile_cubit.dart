import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/context/farm_context.dart';
import '../../../core/network/app_events.dart';
import '../../../core/storage/secure_session.dart';
import '../../auth/bloc/auth_cubit.dart';
import '../data/profile_models.dart';
import '../data/profile_repository.dart';

class ProfileState extends Equatable {
  const ProfileState({
    this.loading = true,
    this.profile,
    this.team = const [],
    this.farms = const [],
    this.crops = const [],
    this.trees = const [],
    this.selectedFarm,
    this.selectedCrop,
    this.defaultFarmId,
    this.mediaEntity,
    this.media = const [],
  });

  final bool loading;
  final UserProfile? profile;
  final List<TeamMember> team;
  final List<Farm> farms;
  final List<Crop> crops;
  final List<TreeItem> trees;
  final Farm? selectedFarm;
  final Crop? selectedCrop;
  final int? defaultFarmId;
  final MediaEntity? mediaEntity;
  final List<AssetMedia> media;

  ProfileState copyWith({
    bool? loading,
    UserProfile? profile,
    List<TeamMember>? team,
    List<Farm>? farms,
    List<Crop>? crops,
    List<TreeItem>? trees,
    Farm? selectedFarm,
    bool clearFarm = false,
    Crop? selectedCrop,
    bool clearCrop = false,
    int? defaultFarmId,
    MediaEntity? mediaEntity,
    bool clearMedia = false,
    List<AssetMedia>? media,
  }) => ProfileState(
    loading: loading ?? this.loading,
    profile: profile ?? this.profile,
    team: team ?? this.team,
    farms: farms ?? this.farms,
    crops: crops ?? this.crops,
    trees: trees ?? this.trees,
    selectedFarm: clearFarm ? null : (selectedFarm ?? this.selectedFarm),
    selectedCrop: clearCrop ? null : (selectedCrop ?? this.selectedCrop),
    defaultFarmId: defaultFarmId ?? this.defaultFarmId,
    mediaEntity: clearMedia ? null : (mediaEntity ?? this.mediaEntity),
    media: media ?? this.media,
  );

  @override
  List<Object?> get props => [
    loading, profile, team, farms, crops, trees, selectedFarm, selectedCrop,
    defaultFarmId, mediaEntity, media,
  ];
}

/// State and actions of the web `ProfileView.js`. Mutating calls throw the
/// API error so the UI can show it (the web's notices / `alert`).
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit(
    this._repo,
    this._auth, {
    SecureSession? session,
    FarmContextCubit? farmContext,
  }) : _session = session,
       _farmContext = farmContext,
       super(const ProfileState());

  final ProfileRepository _repo;
  final AuthCubit _auth;
  final SecureSession? _session;
  final FarmContextCubit? _farmContext;

  void _emit(ProfileState s) {
    if (!isClosed) emit(s);
  }

  /// On mount: profile + team, farms, `/context/me`.
  Future<void> load() async {
    await Future.wait([
      fetchProfileData(),
      fetchFarms(),
      _repo
          .getDefaultFarmId()
          .then((id) => _emit(state.copyWith(defaultFarmId: id)))
          .catchError((_) {}),
    ]);
  }

  /// `fetchProfileData` (shows the loading view, like the web).
  Future<void> fetchProfileData({bool showLoading = true}) async {
    if (showLoading) _emit(state.copyWith(loading: true));
    try {
      final results = await Future.wait<dynamic>([
        _repo.getProfile(),
        _repo.getTeam(),
      ]);
      _emit(state.copyWith(
        profile: results[0] as UserProfile,
        team: results[1] as List<TeamMember>,
      ));
    } catch (_) {
      // web: console.error only.
    } finally {
      _emit(state.copyWith(loading: false));
    }
  }

  Future<void> fetchFarms() async {
    try {
      final farms = await _repo.getFarms();
      _emit(state.copyWith(farms: farms));
    } catch (_) {}
  }

  // ── Profile ──────────────────────────────────────────────────────────────

  /// `PUT /profile/update` with the web body.
  Future<void> saveProfile(Map<String, dynamic> body) async {
    final updated = await _repo.updateProfile(body);
    if (updated != null) {
      _emit(state.copyWith(profile: updated));
      AppEvents.emit(ProfileUpdated(name: updated.name, picture: updated.picture ?? ''));
      _auth.updateIdentity(name: updated.name, picture: updated.picture ?? '');
    }
  }

  /// `POST /profile/password`; `old_password` only when the account has one.
  Future<void> changePassword({String oldPassword = '', required String newPassword}) async {
    final hasPassword = state.profile?.hasPassword ?? false;
    final body = hasPassword
        ? {'old_password': oldPassword, 'new_password': newPassword}
        : {'new_password': newPassword};
    final token = await _repo.changePassword(body);
    // Changing the password signs out other sessions; this one gets a fresh token.
    if (token != null) await _session?.updateToken(token);
    final p = state.profile ?? const UserProfile();
    _emit(state.copyWith(profile: p.copyWith(hasPassword: true)));
    _auth.updateIdentity(hasPassword: true);
  }

  Future<void> uploadPhoto(UploadImage image) async {
    final picture = await _repo.uploadPicture(image);
    final p = state.profile ?? const UserProfile();
    _emit(state.copyWith(profile: p.copyWith(picture: picture, clearPicture: picture == null)));
    AppEvents.emit(ProfileUpdated(picture: picture ?? ''));
    _auth.updateIdentity(picture: picture ?? '');
  }

  Future<void> removePhoto() async {
    await _repo.deletePicture();
    clearPicture();
    // '' = removed (AuthState.copyWith ignores null).
    AppEvents.emit(const ProfileUpdated(picture: ''));
    _auth.updateIdentity(picture: '');
  }

  /// The image failed to load (web `onError` → initials).
  void clearPicture() {
    final p = state.profile;
    if (p != null) _emit(state.copyWith(profile: p.copyWith(clearPicture: true)));
  }

  Future<void> addTeamMember(String email, int? sharedCredits) async {
    await _repo.addTeamMember(email, sharedCredits);
    await fetchProfileData(showLoading: false);
  }

  Future<void> removeTeamMember(int memberId) async {
    await _repo.removeTeamMember(memberId);
    await fetchProfileData(showLoading: false);
  }

  // ── Assets ───────────────────────────────────────────────────────────────

  Future<void> selectFarm(Farm farm) async {
    _emit(state.copyWith(selectedFarm: farm, clearCrop: true, crops: const [], trees: const []));
    await _fetchCrops(farm.id);
  }

  Future<void> selectCrop(Crop crop) async {
    _emit(state.copyWith(selectedCrop: crop, trees: const []));
    await _fetchTrees(crop.id);
  }

  Future<void> _fetchCrops(int farmId) async {
    try {
      final crops = await _repo.getCrops(farmId);
      if (state.selectedFarm?.id == farmId) _emit(state.copyWith(crops: crops));
    } catch (_) {}
  }

  Future<void> _fetchTrees(int cropId) async {
    try {
      final trees = await _repo.getTrees(cropId);
      if (state.selectedCrop?.id == cropId) _emit(state.copyWith(trees: trees));
    } catch (_) {}
  }

  Future<void> openMedia(String type, int id) async {
    final entity = MediaEntity(type, id);
    _emit(state.copyWith(mediaEntity: entity, media: const []));
    await _fetchMedia(entity);
  }

  void closeMedia() => _emit(state.copyWith(clearMedia: true, media: const []));

  Future<void> _fetchMedia(MediaEntity entity) async {
    try {
      final media = await _repo.getMedia(entity.type, entity.id);
      if (state.mediaEntity == entity) _emit(state.copyWith(media: media));
    } catch (_) {}
  }

  Future<void> uploadMedia(List<UploadImage> files) async {
    final entity = state.mediaEntity;
    if (files.isEmpty || entity == null) return;
    await _repo.uploadMedia(entity.type, entity.id, files);
    await _fetchMedia(entity);
  }

  Future<void> createFarm(Map<String, dynamic> body) async {
    await _repo.createFarm(body);
    await fetchFarms();
    AppEvents.emit(const FarmsChanged());
  }

  Future<void> createCrop(Map<String, dynamic> body) async {
    final farm = state.selectedFarm;
    if (farm == null) return;
    await _repo.createCrop({'farm_id': farm.id, ...body});
    await _fetchCrops(farm.id);
  }

  Future<void> createTree(Map<String, dynamic> body) async {
    final crop = state.selectedCrop;
    if (crop == null) return;
    await _repo.createTree({'crop_id': crop.id, ...body});
    await _fetchTrees(crop.id);
  }

  /// `type` is `Farm`, `Crop` or `Tree`.
  Future<void> deleteEntity(String type, int id) async {
    await _repo.deleteEntity(type, id);
    if (type == 'Farm') {
      _emit(state.copyWith(clearFarm: true, clearCrop: true, crops: const [], trees: const []));
      await fetchFarms();
      AppEvents.emit(const FarmsChanged());
    } else if (type == 'Crop') {
      _emit(state.copyWith(clearCrop: true, trees: const []));
      final farm = state.selectedFarm;
      if (farm != null) await _fetchCrops(farm.id);
    } else {
      final crop = state.selectedCrop;
      if (crop != null) await _fetchTrees(crop.id);
    }
  }

  Future<void> saveFarmContext(int farmId, Map<String, dynamic> draft) async {
    final ctx = await _repo.saveFarmContext(farmId, draft);
    _emit(state.copyWith(
      farms: [for (final f in state.farms) f.id == farmId ? f.withContext(ctx) : f],
    ));
    AppEvents.emit(const ContextChanged(source: 'profile'));
  }

  /// "Make default" (star).
  Future<void> makeDefaultFarm(int farmId) async {
    final fc = _farmContext;
    if (fc != null && !fc.isClosed) {
      await fc.setDefaultFarm(farmId);
    } else {
      await _repo.setDefaultFarm(farmId);
      AppEvents.emit(const ContextChanged(source: 'profile'));
    }
    _emit(state.copyWith(defaultFarmId: farmId));
    _auth.updateIdentity(defaultFarmId: farmId);
  }
}
