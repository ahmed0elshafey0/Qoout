/// Fixed Prophetic remembrances. References were checked against the cited
/// hadith collections; counts mentioned in notes never cap the app counter.
class TasbihEntry {
  const TasbihEntry({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.categoryAr,
    required this.categoryEn,
    required this.text,
    required this.sourceAr,
    required this.sourceEn,
    required this.sourceUrl,
    required this.noteAr,
    required this.noteEn,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final String categoryAr;
  final String categoryEn;
  final String text;
  final String sourceAr;
  final String sourceEn;
  final String sourceUrl;
  final String noteAr;
  final String noteEn;
}

const List<TasbihEntry> propheticTasabih = [
  TasbihEntry(
    id: 'subhan_allah', titleAr: 'سبحان الله', titleEn: 'Subhan Allah',
    categoryAr: 'التسبيح والتحميد', categoryEn: 'Glorification and praise',
    text: 'سُبْحَانَ اللَّهِ',
    sourceAr: 'صحيح مسلم (2698)', sourceEn: 'Sahih Muslim 2698',
    sourceUrl: 'https://sunnah.com/muslim:2698',
    noteAr: 'ورد فضل مائة تسبيحة في اليوم في حديث سعد بن أبي وقاص رضي الله عنه.',
    noteEn: 'The virtue of saying this one hundred times a day is reported from Sa\'d ibn Abi Waqqas.',
  ),
  TasbihEntry(
    id: 'alhamdulillah', titleAr: 'الحمد لله', titleEn: 'Alhamdulillah',
    categoryAr: 'التسبيح والتحميد', categoryEn: 'Glorification and praise',
    text: 'الْحَمْدُ لِلَّهِ',
    sourceAr: 'صحيح مسلم (2137)', sourceEn: 'Sahih Muslim 2137',
    sourceUrl: 'https://sunnah.com/muslim:2137a',
    noteAr: 'من الكلمات الأربع التي أخبر النبي ﷺ بأنها أحب الكلام إلى الله.',
    noteEn: 'One of the four expressions the Prophet described as most beloved to Allah.',
  ),
  TasbihEntry(
    id: 'subhan_bihamdihi', titleAr: 'سبحان الله وبحمده', titleEn: 'Subhan Allah wa bihamdihi',
    categoryAr: 'التسبيح والتحميد', categoryEn: 'Glorification and praise',
    text: 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
    sourceAr: 'صحيح البخاري (6405)', sourceEn: 'Sahih al-Bukhari 6405',
    sourceUrl: 'https://sunnah.com/bukhari:6405',
    noteAr: 'ثبت فضل قولها مائة مرة في اليوم في مغفرة الخطايا.',
    noteEn: 'Its virtue when said one hundred times a day is recorded in Sahih al-Bukhari.',
  ),
  TasbihEntry(
    id: 'two_light_words', titleAr: 'كلمتان خفيفتان', titleEn: 'Two light expressions',
    categoryAr: 'التسبيح والتحميد', categoryEn: 'Glorification and praise',
    text: 'سُبْحَانَ اللَّهِ الْعَظِيمِ، سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
    sourceAr: 'صحيح البخاري (6406)', sourceEn: 'Sahih al-Bukhari 6406',
    sourceUrl: 'https://sunnah.com/bukhari:6406',
    noteAr: 'وصفهما النبي ﷺ بخفتهما على اللسان وثقلهما في الميزان ومحبتهما إلى الرحمن.',
    noteEn: 'The Prophet described these expressions as light on the tongue and weighty in the balance.',
  ),
  TasbihEntry(
    id: 'creation_praise', titleAr: 'سبحان الله وبحمده عدد خلقه', titleEn: 'Praise as numerous as His creation',
    categoryAr: 'التسبيح والتحميد', categoryEn: 'Glorification and praise',
    text: 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ',
    sourceAr: 'صحيح مسلم (2726)', sourceEn: 'Sahih Muslim 2726a',
    sourceUrl: 'https://sunnah.com/muslim:2726a',
    noteAr: 'ثبت في حديث جويرية رضي الله عنها أن النبي ﷺ قال هذا الذكر ثلاث مرات صباحًا.',
    noteEn: 'In the report of Juwayriya, the Prophet said this remembrance three times in the morning.',
  ),
  TasbihEntry(
    id: 'allahu_akbar', titleAr: 'الله أكبر', titleEn: 'Allahu Akbar',
    categoryAr: 'التهليل والتكبير', categoryEn: 'Tahlil and takbir',
    text: 'اللَّهُ أَكْبَرُ',
    sourceAr: 'صحيح مسلم (2137)', sourceEn: 'Sahih Muslim 2137',
    sourceUrl: 'https://sunnah.com/muslim:2137a',
    noteAr: 'من أحب الكلام إلى الله، ولا يشترط ترتيب الكلمات الأربع.',
    noteEn: 'One of the expressions most beloved to Allah; the four expressions have no required order.',
  ),
  TasbihEntry(
    id: 'la_ilaha', titleAr: 'لا إله إلا الله', titleEn: 'La ilaha illallah',
    categoryAr: 'التهليل والتكبير', categoryEn: 'Tahlil and takbir',
    text: 'لَا إِلَهَ إِلَّا اللَّهُ',
    sourceAr: 'صحيح مسلم (2137)', sourceEn: 'Sahih Muslim 2137',
    sourceUrl: 'https://sunnah.com/muslim:2137a',
    noteAr: 'من الكلمات الأربع الواردة في حديث سمرة بن جندب رضي الله عنه.',
    noteEn: 'One of the four expressions reported in the hadith of Samura ibn Jundub.',
  ),
  TasbihEntry(
    id: 'four_words', titleAr: 'الباقيات الصالحات', titleEn: 'Four expressions of remembrance',
    categoryAr: 'التهليل والتكبير', categoryEn: 'Tahlil and takbir',
    text: 'سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ',
    sourceAr: 'صحيح مسلم (2695)', sourceEn: 'Sahih Muslim 2695',
    sourceUrl: 'https://sunnah.com/muslim:2695',
    noteAr: 'أخبر النبي ﷺ بأن قول هذه الكلمات أحب إليه مما طلعت عليه الشمس.',
    noteEn: 'The Prophet said these expressions were dearer to him than all that the sun rises upon.',
  ),
  TasbihEntry(
    id: 'tahlil_complete', titleAr: 'التهليل التام', titleEn: 'Complete tahlil',
    categoryAr: 'التهليل والتكبير', categoryEn: 'Tahlil and takbir',
    text: 'لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ',
    sourceAr: 'صحيح البخاري (6403)', sourceEn: 'Sahih al-Bukhari 6403',
    sourceUrl: 'https://sunnah.com/bukhari:6403',
    noteAr: 'ورد فضل قول هذا الذكر مائة مرة في اليوم في حديث أبي هريرة رضي الله عنه.',
    noteEn: 'The virtue of saying this one hundred times a day is reported from Abu Hurayra.',
  ),
  TasbihEntry(
    id: 'hawqala', titleAr: 'لا حول ولا قوة إلا بالله', titleEn: 'La hawla wa la quwwata illa billah',
    categoryAr: 'الاستغفار والحوقلة', categoryEn: 'Forgiveness and reliance',
    text: 'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
    sourceAr: 'صحيح البخاري (6384)', sourceEn: 'Sahih al-Bukhari 6384',
    sourceUrl: 'https://sunnah.com/bukhari:6384',
    noteAr: 'أرشد النبي ﷺ أبا موسى الأشعري إليها، وأخبر بأنها كنز من كنوز الجنة.',
    noteEn: 'The Prophet taught this to Abu Musa and described it as a treasure of Paradise.',
  ),
  TasbihEntry(
    id: 'istighfar', titleAr: 'أستغفر الله وأتوب إليه', titleEn: 'Seeking forgiveness and repenting',
    categoryAr: 'الاستغفار والحوقلة', categoryEn: 'Forgiveness and reliance',
    text: 'أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ',
    sourceAr: 'صحيح البخاري (6307)', sourceEn: 'Sahih al-Bukhari 6307',
    sourceUrl: 'https://sunnah.com/bukhari:6307',
    noteAr: 'ثبت عن النبي ﷺ أنه كان يستغفر الله ويتوب إليه أكثر من سبعين مرة في اليوم.',
    noteEn: 'The Prophet reported seeking Allah\'s forgiveness and repenting more than seventy times a day.',
  ),
  TasbihEntry(
    id: 'salawat_ibrahim', titleAr: 'الصلاة الإبراهيمية', titleEn: 'The Ibrahimic prayer',
    categoryAr: 'الصلاة على النبي ﷺ', categoryEn: 'Blessings upon the Prophet',
    text: 'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ، وَعَلَى آلِ مُحَمَّدٍ، كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ. اللَّهُمَّ بَارِكْ عَلَى مُحَمَّدٍ، وَعَلَى آلِ مُحَمَّدٍ، كَمَا بَارَكْتَ عَلَى إِبْرَاهِيمَ، وَعَلَى آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ',
    sourceAr: 'صحيح البخاري (3370)', sourceEn: 'Sahih al-Bukhari 3370',
    sourceUrl: 'https://sunnah.com/bukhari:3370',
    noteAr: 'صيغة علّمها النبي ﷺ للصحابة عندما سألوه عن كيفية الصلاة عليه.',
    noteEn: 'A formula the Prophet taught his companions when they asked how to send blessings upon him.',
  ),
];
