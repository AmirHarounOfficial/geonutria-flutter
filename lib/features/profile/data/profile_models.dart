import 'package:equatable/equatable.dart';

import '../../../core/config/env.dart';

/// Web `getFullImageUrl` (`ApiService.assetUrl`).
String fullImageUrl(String? url) => Env.resolveMedia(url);

/// JSX renders numbers as JS prints them (`5.0` → `5`) and `null` as nothing.
String fmtValue(dynamic v) {
  if (v == null) return '';
  if (v is num) {
    if (v is double && v == v.truncateToDouble() && v.isFinite) {
      return v.toInt().toString();
    }
    return '$v';
  }
  return '$v';
}

/// Avatar initials (`name.trim().split(/\s+/).slice(0, 2).map(w => w[0])`).
String initialsOf(String? name) {
  final source = (name == null || name.isEmpty) ? '?' : name;
  return source
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => String.fromCharCodes(w.runes.take(1)))
      .join()
      .toUpperCase();
}

class UserProfile extends Equatable {
  const UserProfile({
    this.id,
    this.name = '',
    this.givenName = '',
    this.familyName = '',
    this.email = '',
    this.mobile = '',
    this.dateOfBirth = '',
    this.sex = '',
    this.address = '',
    this.companyName = '',
    this.userType = '',
    this.picture,
    this.subscriptionPlan = '',
    this.isGoogle = false,
    this.hasPassword = false,
  });

  final int? id;
  final String name;
  final String givenName;
  final String familyName;
  final String email;
  final String mobile;
  final String dateOfBirth;
  final String sex;
  final String address;
  final String companyName;
  final String userType;
  final String? picture;
  final String subscriptionPlan;
  final bool isGoogle;
  final bool hasPassword;

  bool get hasPicture => picture != null && picture!.isNotEmpty;

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
    id: _toInt(j['id']),
    name: _str(j['name']),
    givenName: _str(j['given_name']),
    familyName: _str(j['family_name']),
    email: _str(j['email']),
    mobile: _str(j['mobile']),
    dateOfBirth: _str(j['date_of_birth']),
    sex: _str(j['sex']),
    address: _str(j['address']),
    companyName: _str(j['company_name']),
    userType: _str(j['user_type']),
    picture: j['picture'] == null ? null : _str(j['picture']),
    subscriptionPlan: _str(j['subscription_plan']),
    isGoogle: j['is_google'] == true,
    hasPassword: j['has_password'] == true,
  );

  UserProfile copyWith({
    String? picture,
    bool clearPicture = false,
    bool? hasPassword,
  }) => UserProfile(
    id: id,
    name: name,
    givenName: givenName,
    familyName: familyName,
    email: email,
    mobile: mobile,
    dateOfBirth: dateOfBirth,
    sex: sex,
    address: address,
    companyName: companyName,
    userType: userType,
    picture: clearPicture ? null : (picture ?? this.picture),
    subscriptionPlan: subscriptionPlan,
    isGoogle: isGoogle,
    hasPassword: hasPassword ?? this.hasPassword,
  );

  @override
  List<Object?> get props => [
    id, name, givenName, familyName, email, mobile, dateOfBirth, sex, address,
    companyName, userType, picture, subscriptionPlan, isGoogle, hasPassword,
  ];
}

class TeamMember extends Equatable {
  const TeamMember({
    required this.memberId,
    this.name = '',
    this.email = '',
    this.picture,
    this.sharedCredits,
  });

  final int memberId;
  final String name;
  final String email;
  final String? picture;
  final num? sharedCredits;

  factory TeamMember.fromJson(Map<String, dynamic> j) => TeamMember(
    memberId: _toInt(j['member_id']) ?? 0,
    name: _str(j['name']),
    email: _str(j['email']),
    picture: j['picture'] == null ? null : _str(j['picture']),
    sharedCredits: j['shared_credits'] is num
        ? j['shared_credits'] as num
        : num.tryParse('${j['shared_credits']}'),
  );

  @override
  List<Object?> get props => [memberId, name, email, picture, sharedCredits];
}

class Farm extends Equatable {
  const Farm({
    required this.id,
    this.farmName = '',
    this.address = '',
    this.totalArea,
    this.context = const {},
  });

  final int id;
  final String farmName;
  final String address;
  final dynamic totalArea;
  final Map<String, dynamic> context;

  factory Farm.fromJson(Map<String, dynamic> j) => Farm(
    id: _toInt(j['id']) ?? 0,
    farmName: _str(j['farm_name']),
    address: _str(j['address']),
    totalArea: j['total_area'],
    context: j['context'] is Map
        ? Map<String, dynamic>.from(j['context'] as Map)
        : const {},
  );

  Farm withContext(Map<String, dynamic> ctx) => Farm(
    id: id,
    farmName: farmName,
    address: address,
    totalArea: totalArea,
    context: ctx,
  );

  @override
  List<Object?> get props => [id, farmName, address, totalArea, context];
}

class Crop extends Equatable {
  const Crop({
    required this.id,
    this.cropName = '',
    this.plantedArea,
    this.cropCategory = '',
    this.yieldCapacity,
    this.age,
    this.healthStatus = '',
  });

  final int id;
  final String cropName;
  final dynamic plantedArea;
  final String cropCategory;
  final dynamic yieldCapacity;
  final dynamic age;
  final String healthStatus;

  factory Crop.fromJson(Map<String, dynamic> j) => Crop(
    id: _toInt(j['id']) ?? 0,
    cropName: _str(j['crop_name']),
    plantedArea: j['planted_area'],
    cropCategory: _str(j['crop_category']),
    yieldCapacity: j['yield_capacity'],
    age: j['age'],
    healthStatus: _str(j['health_status']),
  );

  @override
  List<Object?> get props => [
    id, cropName, plantedArea, cropCategory, yieldCapacity, age, healthStatus,
  ];
}

class TreeItem extends Equatable {
  const TreeItem({
    required this.id,
    this.treeName = '',
    this.treeCode = '',
    this.latitude,
    this.longitude,
    this.yieldCapacity,
    this.age,
    this.healthStatus = '',
  });

  final int id;
  final String treeName;
  final String treeCode;
  final dynamic latitude;
  final dynamic longitude;
  final dynamic yieldCapacity;
  final dynamic age;
  final String healthStatus;

  factory TreeItem.fromJson(Map<String, dynamic> j) => TreeItem(
    id: _toInt(j['id']) ?? 0,
    treeName: _str(j['tree_name']),
    treeCode: _str(j['tree_code']),
    latitude: j['latitude'],
    longitude: j['longitude'],
    yieldCapacity: j['yield_capacity'],
    age: j['age'],
    healthStatus: _str(j['health_status']),
  );

  @override
  List<Object?> get props => [
    id, treeName, treeCode, latitude, longitude, yieldCapacity, age, healthStatus,
  ];
}

class AssetMedia extends Equatable {
  const AssetMedia(this.path);

  /// `file_url || file_path`.
  final String path;

  String get url => fullImageUrl(path);

  factory AssetMedia.fromJson(Map<String, dynamic> j) {
    final u = _str(j['file_url']);
    return AssetMedia(u.isNotEmpty ? u : _str(j['file_path']));
  }

  @override
  List<Object?> get props => [path];
}

/// Entity whose media gallery is open (`{ type: 'Farm'|'Crop'|'Tree', id }`).
class MediaEntity extends Equatable {
  const MediaEntity(this.type, this.id);
  final String type;
  final int id;

  @override
  List<Object?> get props => [type, id];
}

String _str(dynamic v) => v == null ? '' : '$v';

int? _toInt(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse('$v');
}
