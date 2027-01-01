import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mishwar/admin/prices.dart';
import 'package:mishwar/admin/today.dart';
import 'package:mishwar/api.dart';
import 'package:mishwar/models.dart';
import 'package:mishwar/places.dart';
import 'package:mishwar/screens/driver_photos.dart';
import 'package:mishwar/screens/account.dart';
import 'package:mishwar/server.dart';
import 'package:mishwar/session.dart';
import 'package:mishwar/theme.dart';
import 'package:mishwar/widgets.dart';

class MemoryStore implements TokenStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? token) async => value = token;
}

http.Response reply(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

Json error(String code, [Json? details]) => {
  'error': {'code': code, 'message': 'English text', 'details': ?details},
};

Json rideJson(String status, {String? payment}) => {
  'ride_id': 7,
  'status': status,
  'passenger': {'user_id': 1, 'full_name': 'سلمى', 'avg_rating': null},
  'driver': {
    'user_id': 2,
    'full_name': 'خالد',
    'avg_rating': '4.80',
    'plate_number': '0-1201-56',
    'make_model': 'Skoda',
  },
  'pickup': {'lat': 31.9038, 'lng': 35.2034, 'address': 'دوار المنارة'},
  'dropoff': {'lat': 31.91, 'lng': 35.215, 'address': null},
  'distance_km': '3.20',
  'locked_fare': '12.50',
  'requested_at': '2026-12-25T10:00:00Z',
  'completed_at': '2026-12-25T10:20:00Z',
  'payment': payment == null ? null : {'status': payment, 'flagged': false},
};

Widget host(Widget child) => MaterialApp(
  theme: mishwarTheme(),
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

void main() {
  test('a tester can type the server address in any usual form', () {
    expect(serverBase(' 192.168.1.10 '), 'http://192.168.1.10:8000/api/v1');
    expect(serverBase('١٩٢٫١٦٨٫١٫١٠'), 'http://192.168.1.10:8000/api/v1');
    expect(serverBase('192.168.1.10:9000'), 'http://192.168.1.10:9000/api/v1');
    expect(serverBase('https://test.example.com/'), 'https://test.example.com/api/v1');
    expect(serverBase(''), isNull);
    expect(serverBase('السيرفر'), isNull);
  });

  test('a place is shown by its name and street or area', () {
    String short(String name, String full) => shortName({'name': name, 'display_name': full});
    expect(short('بلازا مول', 'بلازا مول, شارع نابلس, البالوع, رام الله'), 'بلازا مول، شارع نابلس');
    expect(short('مطعم', 'مطعم, 60, منطقة ج, رام الله'), 'مطعم، رام الله');
    expect(short('', '12, شارع الإرسال, رام الله'), '12، شارع الإرسال');
  });

  test('errors are shown in Arabic by code, never in the server\'s English', () {
    expect(ApiError(422, 'OUTSIDE_SERVICE_AREA', 'x').text, contains('رام الله والبيرة'));
    expect(ApiError(500, 'SOMETHING_NEW', 'x').text, isNot(contains('x')));
    final until = DateTime(2027, 1, 1, 13, 4, 30).toUtc().toIso8601String();
    expect(ApiError(429, 'LOGIN_LOCKED', 'x', {'until': until}).text, contains('13:05'));
    expect(ApiError(429, 'LOGIN_LOCKED', 'x').text, contains('لاحقاً'));
    expect(ApiError(422, 'VALIDATION_ERROR', 'x', {'phone': 'bad'}).text, contains('رقم الهاتف'));
    expect(
      ApiError(403, 'ACCOUNT_RESTRICTED', 'x', {'status': 'blocked', 'reason': 'مخالفة'}).text,
      contains('مخالفة'),
    );
  });

  test('fare is displayed exactly as the server sent it', () {
    expect(Ride(rideJson('completed')).fare, '12.50 ₪');
  });

  test('an unknown ride status does not crash the app', () {
    expect(Ride(rideJson('teleporting')).status, RideStatus.unknown);
  });

  test('Arabic minutes', () {
    expect(minutes('0.4'), 'دقيقة');
    expect(minutes('1.2'), 'دقيقتين');
    expect(minutes('9'), '9 دقائق');
    expect(minutes('11'), '11 دقيقة');
  });

  test('login keeps the token; a refused token returns to the login screen', () async {
    final store = MemoryStore();
    var valid = true;
    final api = Api(
      base: 'http://test',
      client: MockClient((r) async {
        if (r.url.path == '/auth/login') return reply({'access_token': 'T', 'role': 'passenger', 'user_id': 1});
        if (!valid) return reply(error('UNAUTHENTICATED'), 401);
        expect(r.headers['Authorization'], 'Bearer T');
        return reply({'user_id': 1, 'role': 'passenger', 'full_name': 'سلمى'});
      }),
    );
    final s = Session(api, store, realtime: false);
    await s.login('0591234567', 'secret123');
    expect(s.isPassenger, isTrue);
    expect(store.value, 'T');
    valid = false;
    await expectLater(s.refreshMe(), throwsA(isA<ApiError>()));
    expect(s.me, isNull);
    expect(store.value, isNull);
    expect(s.notice, isNotNull);
  });

  test('starting without a connection keeps the user logged in', () async {
    final store = MemoryStore()..value = 'T';
    final s = Session(
      Api(base: 'http://test', client: MockClient((_) async => throw http.ClientException('down'))),
      store,
      realtime: false,
    );
    await s.start();
    expect(s.startError, isNotNull);
    expect(store.value, 'T');
  });

  test('admins are sent to the web dashboard', () async {
    final s = Session(
      Api(base: 'http://test', client: MockClient((_) async => reply({'access_token': 'T', 'role': 'admin'}))),
      MemoryStore(),
      realtime: false,
    );
    await expectLater(s.login('0591234567', 'x'), throwsA(isA<ApiError>()));
    expect(s.me, isNull);
  });

  testWidgets('login checks the phone before calling the server', (t) async {
    var calls = 0;
    final s = Session(
      Api(
        base: 'http://test',
        client: MockClient((_) async {
          calls++;
          return reply(error('INVALID_CREDENTIALS'), 401);
        }),
      ),
      MemoryStore(),
      realtime: false,
    );
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(host(LoginScreen(session: s)));
    await t.enterText(find.byType(TextFormField).first, '123');
    await t.enterText(find.byType(TextFormField).last, 'secret123');
    await t.tap(find.text('تسجيل الدخول'));
    await t.pump();
    expect(calls, 0);
    expect(find.text('اكتب رقماً مثل 0591234567'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, '059 123 4567');
    await t.tap(find.text('تسجيل الدخول'));
    await t.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('رقم الهاتف أو كلمة المرور غير صحيحة.'), findsOneWidget);
  });

  testWidgets('a button cannot send the same action twice', (t) async {
    var runs = 0;
    await t.pumpWidget(
      host(
        Scaffold(
          body: ActionButton(
            label: 'اطلب',
            onPressed: () async {
              runs++;
              await Future<void>.delayed(const Duration(seconds: 1));
            },
          ),
        ),
      ),
    );
    await t.tap(find.text('اطلب'));
    await t.pump();
    await t.tap(find.byType(ActionButton), warnIfMissed: false);
    await t.pump(const Duration(seconds: 2));
    expect(runs, 1);
  });

  testWidgets('rating needs a star, and sends stars and comment', (t) async {
    Json? sent;
    final s = Session(
      Api(
        base: 'http://test',
        client: MockClient((r) async {
          sent = jsonDecode(r.body) as Json;
          return reply({}, 201);
        }),
      ),
      MemoryStore(),
      realtime: false,
    )..me = {'role': 'passenger'};
    t.view.physicalSize = const Size(1080, 2600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      host(
        RateScreen(
          session: s,
          ride: Ride(rideJson('completed', payment: 'paid')),
        ),
      ),
    );
    expect(find.textContaining('خالد'), findsOneWidget);
    await t.tap(find.text('إرسال التقييم'));
    await t.pump();
    expect(sent, isNull);
    await t.tap(find.byTooltip('4 من 5'));
    await t.enterText(find.byType(TextField), 'ممتاز');
    await t.pump();
    await t.tap(find.text('إرسال التقييم'));
    await t.pump();
    expect(sent, {'stars': 4, 'comment': 'ممتاز'});
    await t.pump(const Duration(seconds: 5));
  });

  test('the dashboard refuses accounts that are not administrators', () async {
    final s = Session(
      Api(base: 'http://test', client: MockClient((_) async => reply({'access_token': 'T', 'role': 'driver'}))),
      MemoryStore(),
      realtime: false,
      forAdmins: true,
    );
    await expectLater(s.login('0591234567', 'x'), throwsA(isA<ApiError>().having((e) => e.code, 'code', 'NOT_ADMIN')));
    expect(s.me, isNull);
  });

  testWidgets('new prices show an example, ask first, and send exact numbers', (t) async {
    Json? sent;
    t.view.physicalSize = const Size(2000, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      host(
        Scaffold(
          body: PriceForm(
            api: Api(
              base: 'http://test',
              client: MockClient((r) async {
                sent = jsonDecode(r.body) as Json;
                return reply({}, 201);
              }),
            ),
            current: const {
              'base_fare': '5.00',
              'price_per_km': '2.50',
              'rounding_step': '0.10',
              'commission_rate': '0.0000',
            },
            saved: () {},
          ),
        ),
      ),
    );
    expect(find.textContaining('12.50 ₪'), findsOneWidget);
    expect(find.textContaining('14.80 ₪'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).at(1), '0');
    await t.tap(find.text('اعتماد أسعار جديدة'));
    await t.pumpAndSettle();
    expect(find.text('رقم أكبر من صفر'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).at(1), '3');
    await t.enterText(find.byType(TextFormField).at(3), '7.5');
    await t.tap(find.text('اعتماد أسعار جديدة'));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(sent, isNull);
    await t.tap(find.text('اعتماد الأسعار'));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(sent, {'base_fare': '5.00', 'price_per_km': '3', 'rounding_step': '0.10', 'commission_rate': '0.0750'});
    await t.pump(const Duration(seconds: 5));
  });

  test('a day of rides adds up by driver and by fare', () {
    Ride ride(int id, String status, String fare, int? driver, {String? completed}) => Ride({
      'ride_id': id,
      'status': status,
      'locked_fare': fare,
      'distance_km': '2.0',
      'pickup': {'lat': 31.9, 'lng': 35.2, 'address': 'أ'},
      'dropoff': {'lat': 31.9, 'lng': 35.2, 'address': 'ب'},
      'passenger': {'user_id': 9, 'full_name': 'سلمى'},
      'driver': driver == null ? null : {'user_id': driver, 'full_name': 'سائق $driver'},
      'requested_at': '2026-12-25T10:00:00Z',
      'completed_at': completed,
      'history': [
        {'to_status': status, 'changed_at': '2026-12-25T10:07:00Z'},
      ],
    });
    final now = DateTime.utc(2026, 12, 25, 11).toLocal();
    final rides = [
      ride(1, 'completed', '8.10', 5, completed: '2026-12-25T10:20:00Z'),
      ride(2, 'completed', '10.2', 5, completed: '2026-12-25T10:30:00Z'),
      ride(3, 'in_progress', '7.00', 6),
      ride(4, 'cancelled', '6.00', null),
    ];
    expect(sumFares(rides.take(2)), '18.30 ₪');
    expect(sumFares(const []), '0.00 ₪');
    expect([for (final d in byDriver(rides)) (d.id, d.rides.length)], [(5, 2), (6, 1)]);
    expect(Stage.of(rides[3].status), isNull);
    expect(endOf(rides[0], now).toUtc().minute, 20);
    expect(endOf(rides[2], now), now);
    expect(endOf(rides[3], now).toUtc().minute, 7);
    expect([1, 2, 3, 11].map(tripsWord), ['رحلة واحدة', 'رحلتان', '3 رحلات', '11 رحلة']);
  });

  testWidgets('a driver sends a missing photo and sees that it arrived', (t) async {
    Json me(List<String> have, List<String> missing) => {
      'role': 'driver',
      'driver': {
        'verification_status': 'pending',
        'photos': [
          for (final k in have) {'kind': k, 'uploaded_at': '2026-12-25T10:00:00Z'},
        ],
        'missing_photos': missing,
      },
    };
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    http.Request? sent;
    var answer = reply(error('PHOTO_TOO_SMALL'), 422);
    final s = Session(
      Api(
        base: 'http://test',
        client: MockClient((r) async {
          sent = r;
          return answer;
        }),
      ),
      MemoryStore(),
      realtime: false,
    )..me = me(['personal'], ['license']);
    await t.pumpWidget(
      host(
        Scaffold(
          body: ListenableBuilder(
            listenable: s,
            builder: (_, _) => DriverPhotos(session: s, pick: (_) async => png),
          ),
        ),
      ),
    );
    expect(find.text('وصلت'), findsOneWidget);
    expect(find.text('بطاقة الهوية'), findsNothing); // the server does not ask for it

    Future<void> choose() async {
      await t.tap(find.text('رخصة القيادة'));
      await t.pumpAndSettle();
      await t.tap(find.text('اختيار من الصور'));
      await t.pumpAndSettle();
    }

    await choose();
    expect(find.textContaining('التقط صورة أوضح'), findsOneWidget);
    expect(find.text('وصلت'), findsOneWidget);
    answer = reply(me(['personal', 'license'], []));
    await choose();
    expect(sent!.method, 'PUT');
    expect(sent!.url.path, '/me/driver/photos/license');
    expect(sent!.bodyBytes, png);
    expect(find.text('وصلت'), findsNWidgets(2));
    await t.pump(const Duration(seconds: 5));
  });
}
