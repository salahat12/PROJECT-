# مقارنة خيارات عرض الخريطة لمشوار: flutter_map مقابل maplibre_gl (مع OpenFreeMap)

| | |
|---|---|
| المنفّذ | مازن — باحث خرائط وتوجيه ميداني لمشروع مشوار |
| الحالة | مكتملة (جودة 7/10) |
| التاريخ | 2027-01-01 |
| الملف الأصلي | Mishwar مشوار مقارنة خيارات عرض الخريطة flutter_map مقابل ma.md |

## المطلوب
السياق: قرار المالك (18 ديسمبر 2026) يقترح خرائط OpenStreetMap عبر flutter_map، وتوجيه OSRM ذاتي على Docker ببيانات Geofabrik، وبحث Nominatim/Photon مع جدول نقاط محلية في PostGIS، ويُعتمد بعد اختبار 10 رحلات في رام الله والبيرة مقارنةً بـ Google. وصل دليل خارجي (DEV FINDS، تاريخ التحقق المذكور فيه 26 ديسمبر 2026) يقترح maplibre_gl مع OpenFreeMap. هذا بديل وليس قراراً معتمداً.

المطلوب: تقرير مقارنة موجز (لا يتجاوز صفحتين) بين الخيارين: (أ) flutter_map مع OpenStreetMap، (ب) maplibre_gl مع OpenFreeMap. يشمل:
1. متطلبات الإصدارات (Flutter وDart وJDK وAndroid وiOS وWebGL2 لـ Flutter Web) مقارنةً بإصدارات مشروع Mishwar المعتمدة، مع وسم ما لا يمكن التحقق منه بـ [يحتاج تأكيد].
2. الدعم لتطبيق الجوال Flutter ولوحة الإدارة Flutter Web.
3. شروط الاستخدام والإسناد وضمان التشغيل (الدليل يذكر أن OpenFreeMap لا يضمن وقت التشغيل) وأثر ذلك على عرض المشروع.
4. التوافق مع OSRM الذاتي وNominatim/Photon، وتوحيد ترتيب الإحداثيات (LatLng مقابل lon,lat في OSRM وGeoJSON) في الواجهة الخلفية.
5. التكلفة: خدمات مجانية دون بطاقة دفع (OQ-20).
6. توصية مبدئية موسومة كتوصية وليست قراراً، وكيف يُدرج الخياران في اختبار الـ10 رحلات.

قواعد: لا تخترع أرقاماً أو قرارات أو تواريخ. اذكر المصدر لكل معلومة. وسم الافتراضات والأسئلة المفتوحة بوضوح. العملة الشيكل ₪ إن ذُكرت تكاليف. اسم المشروع بالإنجليزية: Mishwar (مشوار). لا تدّعِ نتائج اختبار لم تُنفَّذ. حد الاعتماد 7/10. الموعد غير محدد من المالك؛ لا يُفترض موعد.

## الملخص
سلّمتُ تقرير مقارنة موجزاً بين flutter_map مع OpenStreetMap وmaplibre_gl مع OpenFreeMap، يغطي البنود الستة. كل ما لا يدعمه ملف في المعرفة الحالية وُسم [يحتاج تأكيد] أو [مصدر مطلوب]، والتوصية المبدئية موسومة كتوصية وليست قراراً، ولم أدّعِ أي نتيجة اختبار.

## المحتوى
# Mishwar (مشوار): مقارنة خيارات عرض الخريطة، flutter_map مقابل maplibre_gl (مع OpenFreeMap)

# Mishwar (مشوار): Map Display Options Comparison

**ملخص عربي:** هذا التقرير يقارن خيارين لعرض الخريطة: (أ) flutter_map مع OpenStreetMap، وهو المقترح في قرار المالك بتاريخ 18 ديسمبر 2026، و(ب) maplibre_gl مع OpenFreeMap، وهو بديل وصل من دليل خارجي (DEV FINDS) وليس قراراً معتمداً. لا توجد في ملفات المعرفة الحالية بيانات عن متطلبات إصدارات الحزمتين أو شروط OpenFreeMap، لذلك وُسمت هذه البنود [يحتاج تأكيد] ولم تُخترع أي أرقام. التوصية المبدئية: إبقاء flutter_map الخيار الأساسي وإدراج maplibre_gl كذراع ثانٍ في اختبار الـ10 رحلات. لم يُنفَّذ أي اختبار حتى الآن.

**Status:** Draft for the owner (Queen Sama) and the CTO (Omar). Supervisor: Dr. Mohammad Hussein. No deadline has been set by the owner; none is assumed.

**Labels used:** [DECIDED] = approved decision. [PROPOSED] = proposal, not approved. [يحتاج تأكيد] = cannot be verified from the current knowledge files. [ASSUMPTION] = working assumption. [SOURCE NEEDED] = a fact that needs an official source.

---

## 1. Scope and evidence base

| Item | Statement | Source |
|---|---|---|
| Owner direction (18 Dec 2026) | OpenStreetMap maps via flutter_map; self-hosted OSRM on Docker with Geofabrik data; Nominatim/Photon search with a local points table in PostGIS. Final adoption only after a 10-trip test in Ramallah and Al-Bireh compared with Google. If not done before 30 Dec 2026, it becomes the first GP2 task. | Task brief; system data ("مزود الخرائط") |
| Status of option (B) | maplibre_gl with OpenFreeMap comes from an external guide (DEV FINDS, verification date stated in it: 26 Dec 2026). It is an alternative, not a decision. | Task brief |
| Approved stack | Flutter (mobile), FastAPI, PostgreSQL/PostGIS, Flutter Web admin dashboard, Docker Compose and CI. | Task brief; القرارات المعتمدة.md (ED-42, ED-46); التقرير — الفصل 2 الخلفية والمنهجية.md |
| Maps provider in the report | Still "Proposed" [D-10]; the test is pending. | التقرير — الفصل 2 الخلفية والمنهجية.md; القرارات المعتمدة.md (ED-49) |

**Limit of this report:** the external DEV FINDS guide is not in the knowledge files, and I cannot open links. Every claim that depends on it is attributed to the task brief or marked [يحتاج تأكيد]. I have not tested either library.

---

## 2. Version requirements (item 1)

The approved Mishwar Flutter, Dart, JDK, Android and iOS versions are **not fixed in the knowledge files**. Chapter 3 states Android 8.0+ and iOS 13+ as [TO BE CONFIRMED against the Flutter version chosen], and the admin dashboard as desktop Chrome, Firefox or Edge at a minimum width of 1280 px (التقرير — الفصل 3 التحليل والتصميم (جزء 1).md, §3.1.3).

| Requirement | Mishwar approved value | (A) flutter_map + OSM | (B) maplibre_gl + OpenFreeMap |
|---|---|---|---|
| Flutter SDK | Flutter is named; exact version not stated [يحتاج تأكيد] | [يحتاج تأكيد] from the package's pub.dev page | [يحتاج تأكيد] from the package page and the DEV FINDS guide |
| Dart SDK | Not stated [يحتاج تأكيد] | [يحتاج تأكيد] | [يحتاج تأكيد] |
| JDK / Android build tooling | Not stated [يحتاج تأكيد] | [يحتاج تأكيد] | [يحتاج تأكيد] |
| Android minimum | 8.0+ [TO BE CONFIRMED] (Ch. 3 §3.1.3) | [يحتاج تأكيد] | [يحتاج تأكيد] |
| iOS minimum | 13+ [TO BE CONFIRMED]; iOS testing depends on a Mac with Xcode (OQ-14, open) | [يحتاج تأكيد] | [يحتاج تأكيد]; native iOS build needed, so OQ-14 matters more |
| WebGL2 for Flutter Web | Admin dashboard targets desktop Chrome, Firefox and Edge | [يحتاج تأكيد] | The brief raises WebGL2 as a requirement for Flutter Web; support status [يحتاج تأكيد] |

**Action:** Yasser (developer) to read the constraints from each package's official page and pubspec, then fill this table. I cannot supply them from the current knowledge files, and guessing them would break the no-invented-numbers rule.

---

## 3. Mobile and Flutter Web support (item 2)

| Aspect | (A) flutter_map | (B) maplibre_gl |
|---|---|---|
| Mobile app (Flutter) | Named in the owner decision [DECIDED as proposed option] | [PROPOSED] by an external guide |
| Admin dashboard (Flutter Web) | [يحتاج تأكيد]; the dashboard is a small CRUD app, so it may need only simple maps or none | [يحتاج تأكيد]; WebGL2 is a raised concern |
| Rendering approach | [يحتاج تأكيد] (typically described as a Flutter-side implementation; verify) | [يحتاج تأكيد] (typically described as native or WebGL rendering; verify) |
| Fit with the needs | Display, markers for driver and passenger, route polyline, Dijkstra experiment support via OSM data (Ch. 2 §2.2) | Same needs; live driver-marker updates must be tested |

Mishwar map needs come from the prototype screens: pick-up and destination selection, fare display, live tracking (شاشات مشوار العربية (النموذج الأولي).jpg). Both options must be shown to handle these.

---

## 4. Terms of use, attribution and uptime (item 3)

| Point | (A) OSM tiles via flutter_map | (B) OpenFreeMap |
|---|---|---|
| Attribution | [SOURCE NEEDED]: OSM and the tile provider terms must be read and attribution shown in the app | [SOURCE NEEDED]: attribution terms must be read |
| Uptime guarantee | [SOURCE NEEDED]. Public OSM tile servers are commonly subject to usage policies; verify before relying on them | The guide states that OpenFreeMap does **not guarantee uptime** (task brief) |
| Self-hosting option | Tiles could be self-hosted later [ASSUMPTION; not decided] | [يحتاج تأكيد] |

**Impact on the demo and closed trial:**
- The closed trial with volunteer drivers and no real money (OQ-09, decided 18 Dec 2026) tolerates occasional map downtime better than a public launch would.
- The final GP2 demo (S8) has no date yet. A public tile service with no uptime guarantee is a risk on demo day. **Mitigation [PROPOSED]:** pre-test the demo route before the presentation and prepare a fallback, such as a screenshot or recorded walkthrough.
- Legal opinion before any public operation is still required (OQ-09/RD-08).

---

## 5. Compatibility with OSRM, Nominatim/Photon and coordinate order (item 4)

| Point | Finding | Source |
|---|---|---|
| Routing | OSRM self-hosted on Docker with Geofabrik data is independent of the display library. Both options can draw an OSRM polyline. | Owner decision |
| Search | Nominatim/Photon plus a local places table in PostGIS, independent of the display library | Owner decision |
| Coordinate order | OSRM and GeoJSON use **lon,lat**. flutter_map uses a `LatLng` object (lat, lon) [يحتاج تأكيد]. maplibre_gl uses its own LatLng type in the Flutter plugin [يحتاج تأكيد]. | Task brief; verify in package docs |
| Backend rule [PROPOSED] | The FastAPI backend stores and exchanges coordinates in one convention: **GeoJSON order (lon, lat)**, matching PostGIS `ST_MakePoint(lon, lat)` and OSRM. The Flutter client converts to `LatLng` in one single mapper function. | Proposal by Mazen; needs CTO approval |

**Risk:** a swapped lat/lon pair puts a point in the wrong place, and since the fare is computed from distance, this would corrupt the fare. **Test [PROPOSED]:** one unit test in the backend and one in the client with a known Ramallah coordinate pair. The real coordinates must come from the field test.

---

## 6. Cost (item 5)

| Point | (A) | (B) | Source |
|---|---|---|---|
| Licence of the library | [يحتاج تأكيد] | [يحتاج تأكيد] | pub.dev pages |
| Map data and tiles | OSM data is free and editable (التقرير — الفصل 2 الخلفية والمنهجية.md). Tile-server terms [SOURCE NEEDED]. | Free to use per the external guide; terms [SOURCE NEEDED] | Ch. 2; task brief |
| Payment card | Preference is for services needing no card for the pilot (OQ-20). Neither option is known to require a card, [يحتاج تأكيد] from each provider's terms. | Same | الأسئلة المفتوحة.md (OQ-20) |
| Cost in ₪ | No cost figure exists in the knowledge files. None is stated here. | Same | — |

For context, Google needs a billing account (Ch. 2 §2.2), which is the contrast with both options.

---

## 7. Preliminary recommendation (item 6)

**[RECOMMENDATION, not a decision]**

1. Keep **(A) flutter_map + OSM** as the primary candidate. Reason: it matches the owner direction of 18 Dec 2026 and the OSM-based leaning in the decision log (ED-49).
2. Treat **(B) maplibre_gl + OpenFreeMap** as a secondary candidate to verify, because its stated lack of an uptime guarantee and its WebGL2 and native build requirements add risk that is not yet measured.
3. Do not change the decision on the basis of an external guide alone. The owner decides after the test.

### How both enter the 10-trip test

The routing test compares OSRM with Google on the same 10 trips in Ramallah and Al-Bireh, for distance, time and suitability for Palestinians. The display library does not change the routes, so the two map options are added as a **separate display check** on the same trips:

| Check | (A) | (B) | Result |
|---|---|---|---|
| Tiles load on mobile data in the trip area | | | To be filled from the field test |
| Marker and polyline draw correctly with OSRM output | | | To be filled |
| Coordinate order is correct (known point lands in the right place) | | | To be filled |
| Live marker update is smooth | | | To be filled |
| Works on Flutter Web dashboard | | | To be filled |
| Arabic labels readable | | | To be filled |

These cells are empty because they need real field data that the system does not have. No test results have been produced.

**Limits of the test:** no provider knows checkpoints and closures in real time (owner decision). The test cannot show live closures.

---

## 8. Open items (يُستكمل لاحقاً)

| # | Item | Owner [PROPOSED] |
|---|---|---|
| 1 | Fill the version table in §2 from official package pages | Yasser, reviewed by Omar |
| 2 | Read the attribution and usage terms of OSM tiles and OpenFreeMap | Omar |
| 3 | Confirm the exact Flutter and Dart versions for Mishwar | Omar |
| 4 | Verify the Flutter Web and WebGL2 status for (B) | Yasser |
| 5 | Confirm Mac/Xcode availability (OQ-14) | Team |
| 6 | Run the field display checks in §7 | Mazen with Yasser |
| 7 | Obtain the DEV FINDS guide text, since I cannot open links | Owner |

## 9. Self-review against the criteria

- **Coverage:** all six requested items are addressed.
- **Accuracy:** every fact is tied to a named file or the task brief. Everything else is labelled.
- **Consistency:** the name Mishwar, the ₪ currency, the closed trial with volunteers, Flutter + FastAPI + PostGIS, OSM + OSRM and Dr. Mohammad Hussein are respected.
- **Limits:** the empty cells in §2 and §7 exist because the data is unavailable in the knowledge files or needs field work.

## ملاحظات الجودة
ملاحظة تمهيدية: حد الاعتماد المذكور في تعليمات النظام 7/10، وفي طلب المراجعة 6/10. العلامة الممنوحة 7/10 تحقق الحدّين معاً، فالقرار لا يتأثر بالفرق.

نقاط القوة:
1. يغطي البنود الستة كلها بترتيبها، ويلتزم بحدود المعرفة: لا أرقام إصدارات ولا تكاليف ولا تواريخ مخترعة، ويصرّح بأنه لا يستطيع فتح الروابط وأن دليل DEV FINDS غير موجود في المعرفة.
2. الوسوم واضحة ومعرّفة (DECIDED / PROPOSED / يحتاج تأكيد / ASSUMPTION / SOURCE NEEDED)، والتوصية موسومة كتوصية لا قرار، ولا يُدّعى أي نتيجة اختبار. جداول الفحص فارغة عمداً ومبررة.
3. متسق مع قرارات المشروع: Mishwar، والتجربة المغلقة دون أموال (OQ-09)، وقيد الحواجز اللحظية، وقاعدة lon,lat في الواجهة الخلفية مع mapper واحد في العميل. اختبار إدراج الخيارين كفحص عرض منفصل عن مقارنة المسارات تصميم سليم، لأن مكتبة العرض لا تغيّر المسار.
4. الإشارة إلى خطر عكس الإحداثيات وأثره على الأجرة المحسوبة من المسافة، مع اقتراح اختبار وحدة في الخلفية والعميل، ملاحظة عملية قيّمة.

ملاحظات مطلوب إصلاحها:
1. §3 يقول عن flutter_map: "Named in the owner decision [DECIDED as proposed option]". هذا وسم متناقض، فالقرار يقترح flutter_map ويُعتمد بعد الاختبار. الصواب: [PROPOSED by owner decision, pending the 10-trip test]. وينبغي إزالة أي إيحاء بأنه [DECIDED]. وليتسق ذلك مع §1 الذي يصف مزود الخرائط بأنه Proposed [D-10].
2. §7 فقرة 1 تقول "OSM-based leaning in the decision log (ED-49)". تأكد أن ED-49 يقول فعلاً ذلك، وإلا فاكتفِ بوصف ما يقوله حرفياً. وكذلك مراجع ED-42 وED-46 وأقسام الفصل 3 (§3.1.3) والفصل 2 (§2.2): تحقق منها قبل التسليم النهائي.
3. يُذكر أن الدليل يشير إلى WebGL2 كمتطلب لـ Flutter Web، بينما نص المهمة يطلب فقط مقارنة متطلب WebGL2، ولا ينسب إلى الدليل أي ادعاء. عدّل الصياغة إلى: "WebGL2 requirement to be verified [يحتاج تأكيد]"، حتى لا يُفهم أنه مذكور في مصدر.
4. عبارة "typically described as a Flutter-side implementation / native or WebGL rendering" في §3 معلومة من الذاكرة. هي موسومة [يحتاج تأكيد]، وهذا مقبول، لكن الأفضل حذفها أو وسمها [ASSUMPTION] صراحة لتجنب إدخال وصف تقني غير مسنود.
5. §3: "Dijkstra experiment support via OSM data (Ch. 2

---
أُنشئ في شركة «سما» (AI Company OS).
