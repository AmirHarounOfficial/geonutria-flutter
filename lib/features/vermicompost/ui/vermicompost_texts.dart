import 'package:flutter/material.dart';

import '../../../core/localization/web_t.dart';

/// The web view keeps its strings inline (`T` and `GUIDE` in
/// `views/VermicompostView.js`); copied verbatim here.
class VcText {
  VcText._(this._m);

  factory VcText.of(BuildContext context) => VcText._(context.isArabic ? _ar : _en);

  final Map<String, dynamic> _m;

  String operator [](String key) => '${_m[key] ?? key}';
  Map<String, String> get status => Map<String, String>.from(_m['status'] as Map);
  Map<String, String> get log => Map<String, String>.from(_m['log'] as Map);

  static const Map<String, dynamic> _ar = {
    'title': 'السماد الدودي (فيرمي كمبوست)',
    'subtitle': 'اعمل سمادك العضوي بنفسك من مخلفات المزرعة بالدود الأحمر.',
    'tabGuide': 'الدليل',
    'tabBeds': 'أحواضي',
    'newBed': 'حوض جديد',
    'name': 'اسم الحوض',
    'area': 'المساحة (م²)',
    'worms': 'وزن الدود (كجم)',
    'feed': 'التغذية الأسبوعية (كجم)',
    'start': 'تاريخ البدء',
    'notes': 'ملاحظات',
    'save': 'حفظ',
    'cancel': 'إلغاء',
    'noBeds': 'لا توجد أحواض بعد. ابدأ بحوض صغير 1 م² ووزن 1-2 كجم دود.',
    'statusLabel': 'حالة الحوض',
    'status': {'active': 'نشط', 'harvested': 'تم الحصاد', 'paused': 'متوقف'},
    'log': {'feeding': 'تغذية', 'watering': 'ري', 'check': 'فحص', 'harvest': 'حصاد', 'note': 'ملاحظة'},
    'amount': 'الكمية (كجم)',
    'moisture': 'الرطوبة %',
    'temp': 'الحرارة °م',
    'add': 'تسجيل',
    'history': 'السجل',
    'suggestedFeed': 'التغذية المقترحة',
    'perWeek': 'كجم/أسبوع',
    'readyBy': 'الحصاد المتوقع',
    'harvested': 'المحصود',
    'healthy': 'الظروف مناسبة',
    'checkIt': 'راجع الرطوبة/الحرارة',
    'noReading': 'سجّل فحصاً لمعرفة حالة الحوض',
    'density': 'كثافة الدود',
    'perM2': 'كجم/م²',
    'kg': 'كجم',
    'edit': 'تعديل',
    'delete': 'حذف',
    'confirmDelete': 'حذف هذا الحوض وسجله؟',
    'loading': 'جارِ التحميل...',
    'error': 'حدث خطأ، حاول مرة أخرى.',
  };

  static const Map<String, dynamic> _en = {
    'title': 'Vermicompost (worm farm)',
    'subtitle': 'Turn farm waste into rich organic fertilizer with red worms.',
    'tabGuide': 'Guide',
    'tabBeds': 'My beds',
    'newBed': 'New bed',
    'name': 'Bed name',
    'area': 'Area (m²)',
    'worms': 'Worms (kg)',
    'feed': 'Feed per week (kg)',
    'start': 'Start date',
    'notes': 'Notes',
    'save': 'Save',
    'cancel': 'Cancel',
    'noBeds': 'No beds yet. Start small: a 1 m² bed with 1-2 kg of worms.',
    'statusLabel': 'Bed status',
    'status': {'active': 'Active', 'harvested': 'Harvested', 'paused': 'Paused'},
    'log': {'feeding': 'Feeding', 'watering': 'Watering', 'check': 'Check', 'harvest': 'Harvest', 'note': 'Note'},
    'amount': 'Amount (kg)',
    'moisture': 'Moisture %',
    'temp': 'Temp °C',
    'add': 'Log',
    'history': 'History',
    'suggestedFeed': 'Suggested feed',
    'perWeek': 'kg/week',
    'readyBy': 'Expected harvest',
    'harvested': 'Harvested',
    'healthy': 'Conditions are good',
    'checkIt': 'Check moisture/temperature',
    'noReading': 'Log a check to see bed health',
    'density': 'Worm density',
    'perM2': 'kg/m²',
    'kg': 'kg',
    'edit': 'Edit',
    'delete': 'Delete',
    'confirmDelete': 'Delete this bed and its log?',
    'loading': 'Loading...',
    'error': 'Something went wrong, please try again.',
  };
}

class GuideSection {
  const GuideSection(this.icon, this.title, this.body);
  final IconData icon;
  final String title;
  final List<String> body;
}

List<GuideSection> vcGuide(bool ar) => ar ? _guideAr : _guideEn;

const List<GuideSection> _guideAr = [
  GuideSection(Icons.recycling, 'ما هو السماد الدودي؟', [
    'سماد عضوي ناعم داكن ينتجه الدود الأحمر (Eisenia fetida) عند تغذيته على المخلفات العضوية.',
    'غني بالعناصر الصالحة للامتصاص (نيتروجين وفوسفور وبوتاسيوم وعناصر صغرى) وبالكائنات الدقيقة النافعة.',
  ]),
  GuideSection(Icons.spa_outlined, 'الفوائد', [
    'يحسّن بناء التربة وقدرتها على حفظ الماء، خاصة الأراضي الرملية.',
    'يقلل الاحتياج للأسمدة الكيماوية ويحسن نمو الجذور وجودة الثمار.',
    'يحوّل مخلفات المزرعة (سباخ ومخلفات خضار وقش) لسماد بدل حرقها.',
    'دخل إضافي من بيع السماد والدود وشاي الدود (السماد السائل).',
  ]),
  GuideSection(Icons.inventory_2_outlined, 'طريقة العمل خطوة بخطوة', [
    '1) المكان: مظلل وجيد التهوية، الحرارة 15-30°م، بعيد عن الشمس المباشرة والأمطار والنمل والفئران.',
    '2) الحوض: صندوق أو حوض طوب/بلاستيك بعرض حوالي 1 م وعمق 30-45 سم مع فتحات صرف.',
    '3) الفرشة (5-10 سم): كرتون مقطع أو قش أو ورق شجر جاف مبلول ومعصور مع قليل من التربة.',
    '4) الغذاء: روث بقري/جاموسي متخمر 2-3 أسابيع + بقايا خضار. تجنب اللحوم والزيوت والألبان وزرق الدواجن الطازج.',
    '5) أضف الدود بمعدل 1-2 كجم لكل متر مربع.',
    '6) الرطوبة 60-80%: عند عصر حفنة تنزل نقاط قليلة. غطِّ الحوض بالخيش ورشّه بالماء.',
    '7) غذِّ بطبقات رفيعة 2-3 مرات أسبوعياً، حوالي نصف وزن الدود يومياً.',
  ]),
  GuideSection(Icons.verified_user_outlined, 'الإدارة والتشغيل', [
    'افحص الحرارة والرطوبة أسبوعياً وقلّب السطح بخفة.',
    'رائحة كريهة = تغذية زائدة أو بلل زائد: أضف فرشة جافة وقلل الأكل.',
    'هروب الدود = بلل أو حموضة أو حرارة عالية. الحموضة المناسبة 6.5-7.5 (قشر بيض مطحون يعالج الحموضة).',
    'النمل أو الحلم الأبيض = جفاف أو حموضة: زِد الرطوبة واضبط الأكل.',
  ]),
  GuideSection(Icons.event_available_outlined, 'الحصاد', [
    'بعد 60-90 يوماً يصبح السماد داكناً مفككاً برائحة تراب.',
    'أوقف التغذية في نصف الحوض أسبوعين وغذِّ النصف الآخر لينتقل الدود، ثم احصد النصف الأول.',
    'غربل بمنخل 3-5 مم وجفف في الظل لرطوبة حوالي 30% ثم عبّئ في أجولة.',
  ]),
  GuideSection(Icons.eco_outlined, 'معدلات الاستخدام', [
    'المحاصيل الحقلية: 1-2 طن/فدان قبل الزراعة.',
    'الخضر: 2-3 طن/فدان أو حفنة في جورة الشتلة.',
    'الأشجار: 2-5 كجم للشجرة في الحوض حول الجذع.',
    'شاي الدود: يخفف 1:10 بالماء للرش أو مع التنقيط.',
  ]),
];

const List<GuideSection> _guideEn = [
  GuideSection(Icons.recycling, 'What is vermicompost?', [
    'A dark, crumbly organic fertilizer made by red worms (Eisenia fetida) digesting organic waste.',
    'Rich in plant-available N-P-K, micronutrients and beneficial microbes.',
  ]),
  GuideSection(Icons.spa_outlined, 'Benefits', [
    'Improves soil structure and water holding, especially in sandy soils.',
    'Cuts chemical fertilizer needs and improves rooting and fruit quality.',
    'Recycles farm waste (manure, vegetable residue, straw) instead of burning it.',
    'Extra income from selling compost, worms and worm tea (liquid fertilizer).',
  ]),
  GuideSection(Icons.inventory_2_outlined, 'How to make it, step by step', [
    '1) Site: shaded and ventilated, 15-30 °C, away from direct sun, rain, ants and rats.',
    '2) Bed: a box or brick/plastic trough about 1 m wide and 30-45 cm deep with drainage holes.',
    '3) Bedding (5-10 cm): shredded cardboard, straw or dry leaves, soaked and squeezed, plus a little soil.',
    '4) Feed: cow/buffalo manure aged 2-3 weeks + vegetable waste. Avoid meat, oil, dairy and fresh poultry manure.',
    '5) Add worms at 1-2 kg per square metre.',
    '6) Moisture 60-80%: a squeezed handful releases a few drops. Cover with burlap and mist it.',
    "7) Feed thin layers 2-3 times a week, about half the worms' weight per day.",
  ]),
  GuideSection(Icons.verified_user_outlined, 'Management', [
    'Check temperature and moisture weekly; turn the top layer gently.',
    'Bad smell = overfeeding or too wet: add dry bedding and feed less.',
    'Worms escaping = too wet, acidic or hot. Keep pH 6.5-7.5 (crushed eggshells fix acidity).',
    'Ants or white mites = too dry or acidic: add water and adjust feed.',
  ]),
  GuideSection(Icons.event_available_outlined, 'Harvest', [
    'After 60-90 days the compost is dark, loose and smells of earth.',
    'Stop feeding one half for two weeks and feed the other so worms move, then harvest the first half.',
    'Sieve through 3-5 mm, dry in shade to about 30% moisture and bag it.',
  ]),
  GuideSection(Icons.eco_outlined, 'Application rates', [
    'Field crops: 1-2 t/feddan before planting.',
    'Vegetables: 2-3 t/feddan, or a handful in each planting hole.',
    'Trees: 2-5 kg per tree in the basin around the trunk.',
    'Worm tea: dilute 1:10 with water for spraying or drip.',
  ]),
];
