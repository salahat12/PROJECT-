# خطة اختبار 10 رحلات في رام الله والبيرة: OSM/OSRM مقابل Google

| | |
|---|---|
| المنفّذ | مازن — باحث خرائط وتوجيه ميداني لمشروع مشوار |
| الحالة | مكتملة (جودة 7/10) |
| التاريخ | 2027-01-01 |
| الملف الأصلي | Mishwar 10-Trip Routing Test Protocol and Results Template R.md |

## المطلوب
نفّذ خطة الاختبار المعتمدة لمزود الخرائط: 10 رحلات في رام الله والبيرة، مقارنة مسار OSRM ببيانات Geofabrik مع Google من حيث المسافة والمسار الواقعي للفلسطينيين والأجرة الناتجة. وثّق المنهجية والنتائج والحدود. تنبيه: لا مزود يعرف الحواجز والإغلاقات لحظياً. إن لم تكتمل البيانات الميدانية فاذكر ذلك صراحة ولا تخترع أرقاماً.

## الملخص
سلّمتُ بروتوكول اختبار 10 رحلات في رام الله والبيرة (OSRM/OSM مقابل Google) مع المنهجية وجدول نتائج جاهز للتعبئة وتقييم البحث وحدود الاختبار وتوصية مشروطة. لم تُجمع بيانات ميدانية في النظام، فلم أكتب أي رقم مسافة أو زمن؛ خانات القياس فارغة عمداً وموسومة [مصدر مطلوب].

## المحتوى
# Mishwar: 10-Trip Routing Test Protocol and Results Template, Ramallah and Al-Bireh (OSM/OSRM vs Google)

**ملخص عربي:** هذا بروتوكول تنفيذي لاختبار 10 رحلات في رام الله والبيرة لمقارنة OSRM (بيانات Geofabrik/OSM) مع Google من حيث المسافة والزمن وملاءمة المسار للفلسطينيين والأجرة بالشيكل. **لا تتوفر في النظام قياسات ميدانية فعلية**، لذلك تُركت خانات النتائج فارغة وموسومة ولم تُخترع أي أرقام. التوصية النهائية مشروطة بإكمال القياس.

---

# 1. Purpose and Status

Mishwar (مشوار) charges a fixed fare computed from road distance, so distance accuracy directly determines price. This test decides the map and routing provider (open decision ED-49 in *القرارات المعتمدة.md*; audit item F-8 in *تقرير تدقيق المشروع.md*).

**Status (as of 1 Jan 2027):**
- The proposed stack is approved for the report: OpenStreetMap with flutter_map, self-hosted OSRM on Docker with Geofabrik data, and Nominatim/Photon plus a local PostGIS points table (owner decision, system brief).
- Final adoption depends on this 10-trip test. If it is not executed, it becomes the first GP2 task (owner decision, system brief).
- **No measured results exist in the knowledge files.** `كود مشوار` mentions only one live quote against the public OSRM demo server (25 Dec 2026), with no figures given. The public demo server is for development only; the pilot needs the team's own OSRM with the Palestine extract (same file).
- A task in the system lists a 20-trip field test as complete, but its data is **not in the current knowledge base**, so it is not used here. [مصدر مطلوب: ملف نتائج تلك الرحلات]

# 2. Method

## 2.1 Trip selection (10 trips)
Covering Ramallah and Al-Bireh only (constraint C-9, *الفصل 3*). Suggested mix [افتراض: the team may change it]:

| Group | Trips | Purpose |
|---|---|---|
| Short urban (under ~3 km) | 3 | Fare sensitivity at small distances |
| Medium cross-city (Ramallah to Al-Bireh) | 3 | Typical pilot trip |
| Local destinations (university, school, tourist office) | 2 | Tests local points table |
| Edge-of-service-area | 2 | Tests area boundaries and one-way streets |

The specific origin/destination pairs are [مصدر مطلوب: تختارها سما وتولين]; the audit assigns the spike to Sama, with Toleen for search (*تقرير تدقيق المشروع.md*).

## 2.2 Procedure per trip
1. Fix origin and destination as coordinates (same for both providers).
2. Query the team's OSRM instance (Geofabrik extract) for road distance (km) and duration (min); record the route geometry.
3. Query Google Routes for the same pair, same day and similar time of day; record distance, duration and route.
4. Have a local team member drive or review each route and judge suitability for Palestinians (see 2.3).
5. Compute the fare for both distances with the pilot formula.

## 2.3 Metrics
- **Distance (km)** and **duration (min)** from each provider.
- **Distance difference %** = (Google − OSRM) / OSRM. [افتراض: OSRM as baseline]
- **Route suitability** (Suitable / Partly / Unsuitable): does the route use roads and crossings Palestinians can actually use? Judged by a local reviewer. Background: the owner decision excluded Google as the primary source because it routes West Bank trips through roads and checkpoints unsuitable for Palestinians, and the audit cites a 2024 investigation (*تقرير تدقيق المشروع.md* F-8; OCHA 2026 cited in *الفصل 2*).
- **Fare (₪)**: base ₪5.00 + ₪2.50 per km, rounded to ₪0.10, no commission. These are pilot estimates without a market source, approved 25 Dec 2026 for the closed pilot only (*كود مشوار*). Example from the same file: 3 km gives ₪12.50.
- **Fare difference (₪)** between the two distances.

# 3. Results Table (to be filled from field measurement)

Fare = 5.00 + 2.50 × km, rounded to 0.10.

| # | Origin → Destination | OSRM km | OSRM min | Google km | Google min | Δ distance % | Route suitability (OSRM / Google) | Fare OSRM ₪ | Fare Google ₪ | Δ fare ₪ |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 2 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 3 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 4 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 5 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 6 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 7 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 8 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 9 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |
| 10 | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] | — | — | — | — | — |

*Why the cells are empty:* distances and times come only from running the two routers on real coordinates; the system holds no such output, and inventing values would corrupt a decision that sets fares.

# 4. Search Accuracy (Nominatim/Photon and PostGIS local points)

The audit plans 10 Arabic/English place searches (*تقرير تدقيق المشروع.md*); Google Places is considered only if OSM search is too weak (F-8). The local points table (universities, schools, tourist offices) is assigned to Jood and not yet started (system task list).

| # | Query (AR/EN) | Expected place | Nominatim top-1 correct? | Photon top-1 correct? | PostGIS local table found? | Google found? |
|---|---|---|---|---|---|---|
| 1–10 | [مصدر مطلوب: تحددها تولين] | [مصدر مطلوب] | [قياس] | [قياس] | [قياس] | [قياس] |

Metric: top-1 hit rate and top-3 hit rate per tool out of 10 [افتراض: thresholds to be agreed with Omar].

# 5. Decision Rule [افتراض: proposed, for Sama's approval]
- **Adopt OSM + OSRM** if, across the 10 trips, no trip is judged Unsuitable for OSRM, distance differences from Google do not produce fare gaps the team considers unacceptable, and at least the local points table covers the pilot's key destinations.
- **Reconsider** (GraphHopper or Google for specific functions) if OSRM routes are judged unsuitable on any trip or the extract has coverage gaps.
- The threshold for an acceptable fare gap is an **open question** [مصدر مطلوب: قرار سما].

# 6. Limits of the Test
1. **No provider knows checkpoints and closures in real time** (owner decision; *الفصل 2* risk R-06; *القرارات المعتمدة.md* §4.5). Neither OSRM nor Google can be claimed to do so.
2. Ten trips in one area is a small sample; results are indicative, not statistical.
3. Google results vary with time of day and traffic; the public OSRM demo server must not be used for the decision, only the team's own instance with the Palestine extract.
4. Google free caps (10,000 route calls per month; *الفصل 2*) are far above test needs.
5. Pilot fare values are estimates without a market source; real taxi fares in Ramallah must be collected before any public use (task assigned to Tala, not started).
6. The closed pilot uses volunteer drivers with no real money; legal opinion is still required before any public operation (decision OQ-09).

# 7. Recommendation to the Owner (conditional)
**Proceed with OSM + OSRM (self-hosted on Docker, Geofabrik data) with flutter_map as the working plan, as already proposed**, and treat it as final only after the Section 3 and 4 tables are completed and meet the Section 5 rule. This recommendation rests on the documented reasons (Google's routing in the West Bank, fare computed from distance) and not on measured results, which do not yet exist. If the test is not run before 30 Dec 2026's report freeze, record it as the first GP2 task.

# 8. Responsibilities
- **Mazen:** protocol, analysis, final table.
- **Omar (CTO):** stand up own OSRM with the Palestine extract; approve thresholds.
- **Yasser (developer):** script to batch-query both routers and compute fares.
- **Sama and Toleen:** choose trips and searches; field review.

# 9. To Complete Later
- Trip and query lists; run both routers; fill Sections 3 and 4.
- Local reviewer judgments of route suitability.
- Final recommendation update and a paragraph for Chapters 2/3 (decision D-10).

Sources: *القرارات المعتمدة.md*, *تقرير تدقيق المشروع.md*, *التقرير — الفصل 2*, *التقرير — الفصل 3 (جزء 1)*, *كود مشوار — الحالة الحالية*, and the owner decisions in the system brief.

## ملاحظات الجودة
التقييم: المخرج صالح للاستخدام كبروتوكول اختبار وقالب نتائج، ويستحق 7/10 (حد الاعتماد 6). المنفّذ لم يخترع أي رقم مسافة أو زمن، ووسم الخانات الفارغة بوضوح، وذكر حدود الاختبار، وأكد أن لا مزود يعرف الحواجز والإغلاقات لحظياً. تنبيه مهم: المهمة طلبت (تنفيذ) الاختبار، والمسلَّم بروتوكول وقالب دون نتائج. هذا مقبول لأن البيانات الميدانية غير متوفرة، وقد صرّح به المنفّذ، لكن لا يجوز اعتباره إغلاقاً للبند OQ/ED-49 أو F-8؛ يبقى الاختبار مفتوحاً ويُسجَّل كأول مهمة في GP2 إن لم يُنفَّذ.

الملاحظات القابلة للتنفيذ:
1. التناقض في التاريخ: القسم 7 يقول 'قبل تجميد التقرير في 30 ديسمبر 2026'، بينما تاريخ اليوم 1 يناير 2027، أي أن الموعد مضى. عدّل الصياغة إلى: 'لم يُنفَّذ الاختبار قبل 30 ديسمبر 2026، ولذلك يُسجَّل كأول مهمة في GP2' بدل الصياغة الشرطية. وكذلك عبارة 'Status (as of 1 Jan 2027)' تحتاج جملة صريحة بأن الموعد فات.
2. مرجع 'مهمة تذكر اختبار 20 رحلة مكتملاً': أحسن المنفّذ بعدم استخدامها، لكن ذكرها في وثيقة رسمية قد يربك. انقلها إلى ملاحظة داخلية للفريق أو اطلب ملف نتائجها من فهد/ريم، فإن توفر أمكن اعتماده بدل البدء من الصفر.
3. أرقام الأجرة (₪5.00 + ₪2.50/كم): موسومة بأنها تقديرات معتمدة في 25 ديسمبر 2026 للتجربة المغلقة فقط، وهذا جيد. أضف وسم [افتراض/قيمة مثال] بجانب الصيغة في رأس جدول النتائج ليتسق مع قاعدة 'القيم أمثلة'. وتحقق من أن مثال '3 كم = 12.50' يطابق الصيغة (5 + 7.5 = 12.5)، وهو صحيح.
4. حد 10,000 استدعاء شهرياً لـ Google (البند 4 في الحدود): ادّعاء رقمي منسوب إلى الفصل 2؛ راجع مطابقته للنص الأصلي قبل الإدراج النهائي، ولا يُعتمد دون التحقق لأن سياسات التسعير تتغير.
5. صيغة فرق المسافة: (Google − OSRM)/OSRM معرّفة جيداً، لكن أضف وحدة وإشارة التفسير (موجب = Google أطول) وعدد المنازل العشرية، وقاعدة تقريب الأجرة (لأقرب 0.10 صعوداً أم أقرب قيمة).
6. قاعدة القرار (القسم 5): تفتقر إلى عتبة رقمية لفرق الأجرة المقبول؛ وُسمت سؤالاً مفتوحاً وهذا صحيح، لكن اقترح قيمة مرشحة للنقاش (موسومة افتراضاً) ليسهل على الملكة سما الحسم.
7. جدول البحث (القسم 4): صف واحد مجمّع '1–10'. فصّله إلى 10 صفوف فارغة ليكون جاهزاً للتعبئة كجدول الرحلات.
8. المنهجية: أضف خطوة لتوثيق إصدار ملف Geofab

---
أُنشئ في شركة «سما» (AI Company OS).
