/// Basic mountain safety guidance stored in the app, for use without
/// internet. Short, conservative and general: it does not replace training,
/// a guide or a doctor. Each answer ends with the emergency number.

class GuideTopic {
  const GuideTopic(this.id, this.keywords, this.ru, this.ky, this.en);
  final String id;

  /// Lower-case word beginnings in all three languages.
  final List<String> keywords;
  final String ru;
  final String ky;
  final String en;

  String of(String lang) => switch (lang) {
        'ky' => ky,
        'en' => en,
        _ => ru,
      };
}

const guideTopics = <GuideTopic>[
  GuideTopic(
    'altitude',
    ['горн', 'высот', 'голов', 'тошн', 'одыш', 'бийик', 'баш оору', 'кусу', 'altitude', 'headache', 'nause', 'ams', 'dizz'],
    'Горная болезнь (обычно выше 2500 м): головная боль, тошнота, слабость, плохой сон.\n'
        '• С симптомами не поднимайтесь выше. Отдохните, пейте воду.\n'
        '• Если хуже: спутанность, шаткая походка, одышка в покое — сразу спускайтесь (хотя бы на 300–500 м) вместе с кем-то и вызывайте помощь.\n'
        '• Не оставляйте заболевшего одного.',
    'Тоо оорусу (адатта 2500 м ден жогору): баш ооруйт, жүрөк айланат, алсыздык, уйку начар.\n'
        '• Белгилер болсо жогору чыкпаңыз. Эс алыңыз, суу ичиңиз.\n'
        '• Абал оорлосо: эс-учу чаташса, басканда чайкалса, тынч турганда деми кысылса — дароо төмөн түшүңүз (жок дегенде 300–500 м) жана жардам чакырыңыз.\n'
        '• Ооруган адамды жалгыз калтырбаңыз.',
    'Altitude sickness (usually above 2500 m): headache, nausea, weakness, poor sleep.\n'
        '• With symptoms, do not go higher. Rest and drink water.\n'
        '• If it gets worse — confusion, unsteady walking, breathlessness at rest — descend at once (at least 300–500 m) with someone and call for help.\n'
        '• Never leave the sick person alone.',
  ),
  GuideTopic(
    'cold',
    ['холод', 'замерз', 'переохл', 'дрож', 'суук', 'үшү', 'тоң', 'калтыр', 'cold', 'hypotherm', 'shiver', 'freez'],
    'Переохлаждение: сильная дрожь, неловкость, спутанность речи.\n'
        '• Уйдите от ветра, снимите мокрое, наденьте сухое и шапку.\n'
        '• Изолируйте от земли (коврик, рюкзак), укройтесь вместе.\n'
        '• Тёплое сладкое питьё — только если человек в сознании. Без алкоголя.\n'
        '• Если дрожь прекратилась, а человек вялый или без сознания — это тяжело: вызывайте помощь.',
    'Үшүү: катуу калтырайт, кыймылы ыңгайсыз, сөзү чаташат.\n'
        '• Шамалдан качыңыз, суу кийимди чечип, кургак кийим жана шапка кийиңиз.\n'
        '• Жерден бөлүңүз (килемче, рюкзак), бирге жабылыңыз.\n'
        '• Жылуу таттуу суусундук — адам эсинде болсо гана. Спирт ичимдиги жок.\n'
        '• Калтырак токтоп, адам алсыз же эси жок болсо — бул оор абал: жардам чакырыңыз.',
    'Hypothermia: strong shivering, clumsiness, slurred speech.\n'
        '• Get out of the wind, remove wet clothes, put on dry clothes and a hat.\n'
        '• Insulate from the ground (mat, backpack) and share warmth.\n'
        '• Warm sweet drinks only if the person is conscious. No alcohol.\n'
        '• If shivering stops and the person is drowsy or unconscious, it is serious: call for help.',
  ),
  GuideTopic(
    'storm',
    ['гроз', 'молни', 'гром', 'чагылган', 'күркүр', 'storm', 'lightning', 'thunder'],
    'Гроза:\n'
        '• Грозы в горах чаще после обеда: выходите рано и уходите с гребней и вершин заранее.\n'
        '• При грозе спускайтесь с гребня, уйдите от одиночных деревьев, воды и металла.\n'
        '• Присядьте на коврик или рюкзак, ноги вместе. Группе — разойтись на 15–20 м друг от друга.',
    'Чагылган:\n'
        '• Тоодо чагылган көбүнчө түштөн кийин болот: эрте чыгып, кырлардан жана чокулардан алдын ала түшүңүз.\n'
        '• Чагылганда кырдан түшүп, жалгыз дарактан, суудан жана темирден алыстаңыз.\n'
        '• Килемчеге же рюкзакка буттарыңызды бириктирип чөккөлөп отуруңуз. Топ бири-биринен 15–20 м алыс туруңуз.',
    'Thunderstorm:\n'
        '• In the mountains storms usually come in the afternoon: start early and leave ridges and summits in time.\n'
        '• In a storm, get off the ridge and away from lone trees, water and metal.\n'
        '• Crouch on a mat or backpack with feet together. A group should spread out 15–20 m apart.',
  ),
  GuideTopic(
    'river',
    ['рек', 'брод', 'переправ', 'дарыя', 'суу кеч', 'кечүү', 'river', 'cross', 'ford', 'stream'],
    'Переправа через реку:\n'
        '• Ледниковые реки ниже всего рано утром; к вечеру вода выше.\n'
        '• Ищите широкое место с медленной водой. Расстегните пояс рюкзака.\n'
        '• Идите лицом против течения, с палками; группой — держась друг за друга.\n'
        '• Если вода выше колена и быстрая — не переходите: ждите утра или возвращайтесь.',
    'Дарыядан кечүү:\n'
        '• Мөңгү дарыялары эртең менен эң тайыз болот; кечке суу көбөйөт.\n'
        '• Кең жана агымы жай жерди издеңиз. Рюкзактын белин чечиңиз.\n'
        '• Агымга бетиңизди каратып, таяк менен басыңыз; топ бири-бирин кармап өтсүн.\n'
        '• Суу тизеден жогору жана тез болсо — өтпөңүз: эртең мененди күтүңүз же артка кайтыңыз.',
    'River crossing:\n'
        '• Glacier rivers are lowest early in the morning; by evening the water is higher.\n'
        '• Find a wide place with slow water. Unbuckle your hip belt.\n'
        '• Face upstream and use poles; a group should hold on to each other.\n'
        '• If the water is above the knee and fast, do not cross: wait for morning or turn back.',
  ),
  GuideTopic(
    'lost',
    ['заблуд', 'потерял', 'где я', 'адаш', 'кайда', 'lost', 'where am', 'way back'],
    'Если заблудились:\n'
        '• Остановитесь. Успокойтесь, не идите наугад.\n'
        '• Посмотрите свои координаты на офлайн-карте SafeToo, сравните с маршрутом.\n'
        '• Если не уверены — оставайтесь на месте, берегите заряд, оденьтесь теплее.\n'
        '• Позвоните 112 и назовите координаты. Включите SafeMesh. Будьте заметны: яркая одежда, фонарь, свисток.',
    'Адашсаңыз:\n'
        '• Токтоңуз. Тынчтаныңыз, туш келди баспаңыз.\n'
        '• SafeToo офлайн картасынан координаттарыңызды карап, жол менен салыштырыңыз.\n'
        '• Ишенбесеңиз — ордуңузда калыңыз, зарядды үнөмдөңүз, жылуу кийиниңиз.\n'
        '• 112ге чалып, координаттарды айтыңыз. SafeMesh күйгүзүңүз. Көрүнүктүү болуңуз: ачык түстүү кийим, фонарь, ышкырык.',
    'If you are lost:\n'
        '• Stop. Calm down and do not walk at random.\n'
        '• Check your coordinates on the SafeToo offline map and compare with the route.\n'
        '• If unsure, stay where you are, save battery and dress warmly.\n'
        '• Call 112 and give your coordinates. Turn on SafeMesh. Be visible: bright clothes, a torch, a whistle.',
  ),
  GuideTopic(
    'injury',
    ['травм', 'кров', 'перелом', 'упал', 'ушиб', 'жаракат', 'кан агы', 'сынык', 'жыгыл', 'injur', 'bleed', 'fractur', 'fell', 'broken'],
    'Травма:\n'
        '• Сначала безопасность: не попадите в ту же опасность (камни, обрыв).\n'
        '• Сильное кровотечение — плотно прижмите рану и держите.\n'
        '• Возможный перелом — не вправляйте, обездвижьте как есть.\n'
        '• При подозрении на травму шеи или спины не перемещайте без крайней нужды.\n'
        '• Держите в тепле, вызывайте 112 с координатами.',
    'Жаракат:\n'
        '• Адегенде коопсуздук: ошол эле коркунучка (таш, жар) кабылбаңыз.\n'
        '• Кан катуу акса — жараны бекем басып кармаңыз.\n'
        '• Сынык болушу мүмкүн болсо — ордуна салбаңыз, ошол бойдон кыймылсыз бекитиңиз.\n'
        '• Моюн же белдин жаракаты болушу мүмкүн болсо, өтө зарыл болбосо жылдырбаңыз.\n'
        '• Жылуу кармап, координаттар менен 112ге чалыңыз.',
    'Injury:\n'
        '• Safety first: do not get caught by the same danger (rocks, drop).\n'
        '• Heavy bleeding — press firmly on the wound and keep pressing.\n'
        '• Possible fracture — do not straighten it, keep it still as it is.\n'
        '• If a neck or back injury is possible, do not move the person unless you must.\n'
        '• Keep them warm and call 112 with your coordinates.',
  ),
  GuideTopic(
    'turnback',
    ['разворот', 'вернуться', 'назад', 'темн', 'кайт', 'караңгы', 'turn back', 'return', 'dark', 'sunset'],
    'Когда поворачивать назад:\n'
        '• Решите время разворота до выхода (SafeReturn считает его по закату) и соблюдайте его, даже если вершина близко.\n'
        '• Поворачивайте раньше при ухудшении погоды, усталости, плохом самочувствии кого-либо из группы.\n'
        '• Спуск требует сил и света: оставляйте запас.',
    'Качан артка кайтуу керек:\n'
        '• Кайтуу убактысын чыгардан мурун чечиңиз (SafeReturn аны күн батышы боюнча эсептейт) жана чоку жакын болсо да сактаңыз.\n'
        '• Аба ырайы бузулса, чарчасаңыз же топтон бирөөнүн абалы начарласа эртерээк кайтыңыз.\n'
        '• Түшүү үчүн күч жана жарык керек: запас калтырыңыз.',
    'When to turn back:\n'
        '• Set your turn-back time before you start (SafeReturn works it out from sunset) and keep to it, even near the summit.\n'
        '• Turn back earlier if the weather gets worse, you are tired or anyone in the group feels unwell.\n'
        '• The descent needs strength and daylight: keep a reserve.',
  ),
  GuideTopic(
    'gear',
    ['снаряж', 'взять', 'рюкзак', 'одежд', 'жабдык', 'кийим', 'эмне ал', 'gear', 'pack', 'bring', 'equipment', 'clothes'],
    'Базовое снаряжение для дня в горах:\n'
        '• Слои одежды, ветро- и дождевик, шапка, перчатки.\n'
        '• Треккинговая обувь, палки.\n'
        '• Вода и еда с запасом, аптечка, фонарь, заряженный телефон и пауэрбанк.\n'
        '• Офлайн-карта, солнцезащитные очки и крем.\n'
        'Что не хватает именно вам — смотрите в «Снаряжение» и SafeRisk.',
    'Тоодо бир күн үчүн негизги жабдык:\n'
        '• Кат-кат кийим, шамал жана жамгырдан куртка, шапка, колкап.\n'
        '• Треккинг бут кийими, таяктар.\n'
        '• Запасы менен суу жана тамак, дары кутуча, фонарь, кубатталган телефон жана пауэрбанк.\n'
        '• Офлайн карта, күндөн көз айнек жана крем.\n'
        'Сизге эмне жетпейт — «Жабдык» жана SafeRisk бөлүмүн караңыз.',
    'Basic gear for a day in the mountains:\n'
        '• Layers, a wind and rain jacket, hat, gloves.\n'
        '• Hiking boots, poles.\n'
        '• Water and food with a reserve, first-aid kit, torch, charged phone and power bank.\n'
        '• Offline map, sunglasses and sunscreen.\n'
        'What you personally are missing is in Gear and SafeRisk.',
  ),
  GuideTopic(
    'weather',
    ['погод', 'ветер', 'дожд', 'снег', 'аба ырай', 'шамал', 'жамгыр', 'кар жаа', 'weather', 'wind', 'rain', 'snow', 'forecast'],
    'Погода в горах:\n'
        '• С каждыми 1000 м подъёма обычно на 6 °C холоднее.\n'
        '• Признаки ухудшения: быстро растущие кучевые облака, смена ветра, резкое похолодание.\n'
        '• Проверяйте прогноз перед выходом; при сомнении — короче маршрут или другой день.',
    'Тоодогу аба ырайы:\n'
        '• Ар 1000 м көтөрүлгөн сайын адатта 6 °C суугураак болот.\n'
        '• Бузулуунун белгилери: тез өскөн булуттар, шамалдын өзгөрүшү, кескин суук.\n'
        '• Чыгардан мурун болжолду текшериңиз; шек болсо — кыскараак жол же башка күн.',
    'Mountain weather:\n'
        '• It is usually about 6 °C colder for every 1000 m of height.\n'
        '• Signs of change: fast-growing clouds, a change of wind, a sudden drop in temperature.\n'
        '• Check the forecast before you go; if in doubt, choose a shorter route or another day.',
  ),
  GuideTopic(
    'numbers',
    ['номер', 'позвон', 'мчс', 'скор', 'спасат', 'чал', 'куткар', 'тез жардам', 'number', 'call', 'rescue', 'ambulance', 'emergency'],
    'Экстренные номера в Кыргызстане:\n'
        '• 112 — единый номер экстренных служб.\n'
        '• 101 — пожарная и спасательная служба, 102 — милиция, 103 — скорая помощь.\n'
        'Назовите: что случилось, сколько людей, координаты (есть в SafeToo), ваш номер.',
    'Кыргызстандагы шашылыш номерлер:\n'
        '• 112 — шашылыш кызматтардын бирдиктүү номери.\n'
        '• 101 — өрт жана куткаруу кызматы, 102 — милиция, 103 — тез жардам.\n'
        'Айтыңыз: эмне болду, канча адам, координаттар (SafeToo\'до бар), номериңиз.',
    'Emergency numbers in Kyrgyzstan:\n'
        '• 112 — the single emergency number.\n'
        '• 101 — fire and rescue, 102 — police, 103 — ambulance.\n'
        'Say: what happened, how many people, your coordinates (in SafeToo), your number.',
  ),
  GuideTopic(
    'water',
    ['вод', 'пить', 'обезвож', 'суусу', 'суу ич', 'ичүү', 'water', 'drink', 'dehydrat', 'thirst'],
    'Вода:\n'
        '• Пейте понемногу и часто, на высоте нужно больше.\n'
        '• Воду из ручьёв кипятите, фильтруйте или обеззараживайте таблетками.\n'
        '• Тёмная моча, головная боль, слабость — признаки обезвоживания.',
    'Суу:\n'
        '• Аз-аздан көп жолу ичиңиз, бийиктикте көбүрөөк керек.\n'
        '• Булак суусун кайнатыңыз, чыпкалаңыз же таблетка менен тазалаңыз.\n'
        '• Заара кочкул, баш ооруйт, алсыздык — суусуздануунун белгилери.',
    'Water:\n'
        '• Drink little and often; at altitude you need more.\n'
        '• Boil, filter or treat stream water with tablets.\n'
        '• Dark urine, headache and weakness are signs of dehydration.',
  ),
  GuideTopic(
    'sun',
    ['солнц', 'ожог', 'очк', 'күндөн', 'күйүп', 'көз айнек', 'sun', 'burn', 'glasses', 'snow blind'],
    'Солнце в горах:\n'
        '• На высоте и на снегу солнце сильнее: крем SPF 30+ и очки с защитой 3–4 категории.\n'
        '• Без очков на снегу можно получить ожог глаз (снежная слепота) — боль, песок в глазах.',
    'Тоодогу күн:\n'
        '• Бийиктикте жана карда күн күчтүүрөөк: SPF 30+ крем жана 3–4-категориядагы көз айнек.\n'
        '• Карда көз айнексиз көз күйүшү мүмкүн (кар сокурдугу) — ооруйт, көзгө кум киргендей.',
    'Sun in the mountains:\n'
        '• At altitude and on snow the sun is stronger: SPF 30+ and category 3–4 sunglasses.\n'
        '• Without sunglasses on snow your eyes can burn (snow blindness): pain, a gritty feeling.',
  ),
  GuideTopic(
    'avalanche',
    ['лавин', 'көчкү', 'avalanch'],
    'Лавины:\n'
        '• Самые опасные склоны — 30–45°, особенно после снегопада, сильного ветра или резкого потепления.\n'
        '• Весной проходите снежные склоны рано утром.\n'
        '• Для лавиноопасных мест нужны датчик, щуп, лопата и обучение — без них идите с гидом или не ходите.',
    'Көчкү:\n'
        '• Эң коркунучтуу беттер — 30–45°, айрыкча кар жааган, катуу шамал же кескин жылыгандан кийин.\n'
        '• Жазында кардуу беттерден эртең менен өтүңүз.\n'
        '• Көчкү коркунучу бар жерлерге датчик, щуп, күрөк жана окуу керек — аларсыз гид менен барыңыз же барбаңыз.',
    'Avalanches:\n'
        '• The most dangerous slopes are 30–45°, especially after snowfall, strong wind or sudden warming.\n'
        '• In spring, cross snow slopes early in the morning.\n'
        '• Avalanche terrain needs a transceiver, probe, shovel and training — without them go with a guide or do not go.',
  ),
];

/// Finds the topic that matches a question best; null if nothing does.
/// One-word keywords must start a word, so that "кар" (snow) does not match
/// "карта".
GuideTopic? findTopic(String question) {
  final q = question.toLowerCase();
  final words = q.split(RegExp(r"[^\p{L}\p{N}']+", unicode: true));
  bool has(String k) => k.contains(' ')
      ? q.contains(k)
      : words.any((w) => w.startsWith(k));
  GuideTopic? best;
  var bestHits = 0;
  for (final topic in guideTopics) {
    final hits = topic.keywords.where(has).length;
    if (hits > bestHits) {
      best = topic;
      bestHits = hits;
    }
  }
  return best;
}
