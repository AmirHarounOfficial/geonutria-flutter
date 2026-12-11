import 'package:flutter/widgets.dart';

import '../../../core/localization/web_t.dart';

/// The web `ProfileView.js` inline dictionary `P` (ar / en), verbatim.
class ProfileText {
  ProfileText(this.c);
  final BuildContext c;

  String _(String en, String ar) => c.l(en, ar);

  String get tabProfile => _('Profile settings', 'الملف الشخصي');
  String get tabAssets => _('Farms & assets', 'المزارع والأصول');
  String get loading => _('Loading...', 'جارِ التحميل...');
  String get firstName => _('First name', 'الاسم الأول');
  String get lastName => _('Last name', 'اسم العائلة');
  String get address => _('Address', 'العنوان');
  String get company => _('Company name', 'اسم الشركة');
  String get accountType => _('Account type', 'نوع الحساب');
  String get individual => _('Individual', 'فرد');
  String get companyType => _('Company', 'شركة');
  String get male => _('Male', 'ذكر');
  String get female => _('Female', 'أنثى');
  String get other => _('Other', 'آخر');
  String get saved => _('Changes saved', 'تم حفظ التغييرات');
  String get saveFailed => _('Could not save', 'تعذر الحفظ');
  String get createPassword => _('Create a password', 'إنشاء كلمة مرور');
  String get googleNote => _(
    'Your account uses Google sign-in. Create a password to also sign in with your e-mail (optional).',
    'حسابك مرتبط بجوجل. أنشئ كلمة مرور لتسجيل الدخول بالبريد أيضاً (اختياري).',
  );
  String get pwRules => _(
    'Requirements: at least 8 characters with letters and numbers',
    'المتطلبات: 8 أحرف على الأقل وتحتوي حروفاً وأرقاماً',
  );
  String get pwDone => _('Password saved', 'تم حفظ كلمة المرور');
  String get changePhoto => _('Change photo', 'تغيير الصورة');
  String get removePhoto => _('Remove photo', 'إزالة الصورة');
  String get photoSaved => _('Photo updated', 'تم تحديث الصورة');
  String get noTeam => _('No team members yet.', 'لا يوجد أعضاء في الفريق بعد.');
  String get sharedHint => _(
    'Leave blank to share your entire available balance with this member.',
    'اتركه فارغاً لمشاركة رصيدك المتاح كله مع هذا العضو.',
  );
  String get myFarms => _('My farms', 'مزارعي');
  String get addFarm => _('Add a new farm', 'إضافة مزرعة جديدة');
  String get farmName => _('Farm name', 'اسم المزرعة');
  String get farmAddress => _('Address', 'العنوان');
  String get area => _('Area (feddan)', 'المساحة (فدان)');
  String get addFarmBtn => _('Add farm', 'إضافة المزرعة');
  String get unnamed => _('Unnamed farm', 'مزرعة بدون اسم');
  String get feddan => _('feddan', 'فدان');
  String get lat => _('Latitude', 'خط العرض');
  String get lng => _('Longitude', 'خط الطول');
  String get farmContext => _('Farm details for the AI', 'بيانات المزرعة للذكاء الاصطناعي');
  String get saveContext => _('Save farm details', 'حفظ بيانات المزرعة');
  String get defaultFarm => _('Default farm', 'المزرعة الافتراضية');
  String get makeDefault => _('Make default', 'اجعلها الافتراضية');
  String get cropsIn => _('Crops in', 'المحاصيل في');
  String get crops => _('Crops', 'المحاصيل');
  String get pickFarm => _('Select a farm to see its crops.', 'اختر مزرعة لعرض محاصيلها.');
  String get addCrop => _('Add a crop', 'إضافة محصول');
  String get cropName => _('Crop name (e.g. Wheat)', 'اسم المحصول (مثال: قمح)');
  String get plantedArea => _('Area', 'المساحة');
  String get yieldCap => _('Yield capacity', 'الإنتاجية');
  String get age => _('Age', 'العمر');
  String get addCropBtn => _('Add crop', 'إضافة المحصول');
  String get category => _('Category', 'الفئة');
  String get healthy => _('Healthy', 'سليم');
  String get stress => _('Stress detected', 'إجهاد');
  String get diseased => _('Diseased', 'مصاب');
  String get health => _('Health', 'الحالة');
  String get treesIn => _('Trees in', 'الأشجار في');
  String get trees => _('Trees', 'الأشجار');
  String get pickCrop => _('Select a crop to see its trees.', 'اختر محصولاً لعرض أشجاره.');
  String get addTree => _('Add a tree', 'إضافة شجرة');
  String get treeName => _('Name', 'الاسم');
  String get treeCode => _('Code', 'الكود');
  String get addTreeBtn => _('Add tree', 'إضافة الشجرة');
  String get gallery => _('Media gallery', 'معرض الصور');
  String get noMedia => _('No media uploaded yet.', 'لا توجد صور بعد.');
  String get uploadPhotos => _('Upload photos', 'رفع صور');
  String get confirmDelete => _('Delete this item?', 'هل تريد الحذف؟');
  String get remove => _('Delete', 'حذف');
  String get error => _('Something went wrong, please try again.', 'حدث خطأ، حاول مرة أخرى.');
  String get appearance => _('Appearance', 'المظهر');
  String get appearanceHint => _(
    'Pick a theme that suits you; it is saved to your account on every device.',
    'اختر الثيم المريح لعينك، وبيتحفظ على حسابك في كل الأجهزة.',
  );

  String entity(String type) => switch (type) {
    'Farm' => _('Farm', 'المزرعة'),
    'Crop' => _('Crop', 'المحصول'),
    'Tree' => _('Tree', 'الشجرة'),
    _ => type,
  };

  /// Health is stored in English; show it in the user's language.
  String healthLabel(String v) => switch (v) {
    'Healthy' => healthy,
    'Stress Detected' => stress,
    'Diseased' => diseased,
    _ => v,
  };

  // Not in `P`; inline in the web component / browser defaults.
  String get freePlan => _('Free plan', 'الخطة المجانية');
  String get close => _('Close', 'إغلاق');
  String get cancel => _('Cancel', 'إلغاء');
  String get ok => _('OK', 'حسناً');
  String get required => _('Please fill out this field.', 'يرجى ملء هذا الحقل.');
  String get invalidEmail => _('Please enter an email address.', 'يرجى إدخال عنوان بريد إلكتروني.');
  String ageYears(int? a) => _('Age: $a years', 'العمر: $a سنة');

  // Web translation table (`t.profile.*`).
  String get personalInfo => c.wt('profile.personalInfo');
  String get mobile => c.wt('profile.mobile');
  String get dateOfBirth => c.wt('profile.dateOfBirth');
  String get gender => c.wt('profile.gender');
  String get saveChanges => c.wt('profile.saveChanges');
  String get updatePassword => c.wt('profile.updatePassword');
  String get oldPassword => c.wt('profile.oldPassword');
  String get newPassword => c.wt('profile.newPassword');
  String get teamManagement => c.wt('profile.teamManagement');
  String get memberEmail => c.wt('profile.memberEmail');
  String get sharedCredits => c.wt('profile.sharedCredits');
  String get addMember => c.wt('profile.addMember');
}

extension ProfileTextX on BuildContext {
  ProfileText get pt => ProfileText(this);
}
