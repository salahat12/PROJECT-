import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Address of the backend. Change it when running:
///   flutter run --dart-define=API_URL=http://192.168.1.10:8000/api/v1
/// 10.0.2.2 is the computer itself, seen from the Android emulator.
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000/api/v1');

typedef Json = Map<String, dynamic>;

class ApiError implements Exception {
  ApiError(this.status, this.code, this.message, [this.details]);
  final int status;
  final String code;
  final String message;
  final Json? details;

  bool get offline => code == 'OFFLINE';

  /// The backend answers in English; the app shows its own Arabic text for each known code.
  String get text {
    if (code == 'VALIDATION_ERROR') {
      final fields = (details?.keys ?? const <String>[]).map((k) => _fields[k]).nonNulls.toSet();
      return fields.isEmpty ? 'بعض البيانات غير صحيحة.' : 'تأكّد من: ${fields.join('، ')}.';
    }
    if (code == 'ACCOUNT_RESTRICTED') {
      final reason = details?['reason'];
      final head = details?['status'] == 'blocked' ? 'حسابك محظور.' : 'حسابك موقوف مؤقتاً.';
      return reason == null ? head : '$head السبب: $reason';
    }
    if (code == 'LOGIN_LOCKED') {
      final until = DateTime.tryParse('${details?['until']}')?.toLocal().add(const Duration(minutes: 1));
      const head = 'محاولات خاطئة كثيرة، فأوقفنا الدخول بهذا الرقم مؤقتاً.';
      if (until == null) return '$head حاول لاحقاً.';
      return '$head حاول بعد الساعة ${until.hour}:${'${until.minute}'.padLeft(2, '0')}.';
    }
    return _texts[code] ?? 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  }

  static const _fields = {
    'phone': 'رقم الهاتف',
    'password': 'كلمة المرور (8 خانات على الأقل، أحرف وأرقام)',
    'full_name': 'الاسم الكامل',
    'national_id': 'رقم الهوية (9 أرقام)',
    'license_number': 'رقم الرخصة',
    'license_expiry': 'تاريخ انتهاء الرخصة',
    'plate_number': 'رقم اللوحة',
    'make_model': 'نوع السيارة',
    'quoted_fare': 'السعر',
  };

  static const _texts = {
    'OFFLINE': 'لا يوجد اتصال بالخادم. تأكّد من الإنترنت وحاول مرة أخرى.',
    'INVALID_CREDENTIALS': 'رقم الهاتف أو كلمة المرور غير صحيحة.',
    'NOT_ADMIN': 'هذا الحساب ليس حساب مشرف.',
    'USER_ON_RIDE': 'المستخدم في رحلة الآن. نفّذ الإجراء بعد انتهائها.',
    'ALREADY_DECIDED': 'صدر قرار في هذا الطلب من قبل.',
    'PHOTOS_MISSING': 'لم يرسل السائق كل الصور المطلوبة بعد.',
    'PHOTO_INVALID': 'هذا الملف ليس صورة واضحة الصيغة. التقط صورة جديدة.',
    'PHOTO_TOO_SMALL': 'الصورة صغيرة ولا تُقرأ. التقط صورة أوضح.',
    'PHOTO_TOO_LARGE': 'الصورة كبيرة جداً. التقط صورة جديدة.',
    'NOT_RESTRICTED': 'الحساب غير موقوف.',
    'ADMIN_ON_PHONE': 'حساب المشرف يُستخدم من لوحة التحكم على الويب، وليس من التطبيق.',
    'UNAUTHENTICATED': 'انتهت الجلسة. سجّل الدخول من جديد.',
    'WRONG_PASSWORD': 'كلمة المرور الحالية غير صحيحة.',
    'NOT_ASSIGNED_DRIVER': 'هذه الرحلة ليست معك.',
    'RIDE_NOT_FOUND': 'لم نجد هذه الرحلة.',
    'RIDE_NOT_COMPLETED': 'يمكنك التقييم بعد انتهاء الرحلة.',
    'FORBIDDEN': 'لا تملك صلاحية لهذا الإجراء.',
    'PHONE_TAKEN': 'رقم الهاتف مسجّل من قبل.',
    'NATIONAL_ID_TAKEN': 'يوجد طلب سابق بنفس رقم الهوية.',
    'PLATE_TAKEN': 'رقم اللوحة مسجّل من قبل.',
    'ALREADY_REGISTERED': 'رقم الهاتف أو الهوية أو اللوحة مسجّل من قبل.',
    'OUTSIDE_SERVICE_AREA': 'مشوار يعمل داخل رام الله والبيرة فقط حالياً.',
    'SAME_POINTS': 'نقطة الانطلاق والوجهة متقاربتان جداً.',
    'NO_ROUTE': 'لا يمكن الوصول إلى هذه الوجهة بالسيارة.',
    'ROUTING_UNAVAILABLE': 'الأسعار غير متاحة مؤقتاً. حاول مرة أخرى.',
    'FARES_NOT_SET': 'الأسعار غير متاحة مؤقتاً. حاول مرة أخرى.',
    'ACTIVE_RIDE_EXISTS': 'لديك رحلة جارية.',
    'VEHICLE_TYPE_INVALID': 'نوع السيارة غير متاح.',
    'CANNOT_CANCEL': 'لا يمكن إلغاء الرحلة الآن.',
    'NO_SHOW_TOO_EARLY': 'يمكنك تسجيل عدم حضور الراكب بعد 5 دقائق من وصولك.',
    'OFFER_EXPIRED': 'هذا الطلب لم يعد متاحاً.',
    'DRIVER_BUSY': 'أنهِ رحلتك الحالية أولاً.',
    'DRIVER_NOT_APPROVED': 'طلبك ما زال قيد المراجعة.',
    'LOCATION_REQUIRED': 'فعّل الموقع حتى تتصل.',
    'INVALID_TRANSITION': 'تغيّرت حالة الرحلة. حدّث الشاشة.',
    'RIDE_CLOSED': 'انتهت هذه الرحلة.',
    'CONFLICT': 'تغيّرت حالة الرحلة. حاول مرة أخرى.',
    'ALREADY_RATED': 'قيّمت هذه الرحلة من قبل.',
    'RATING_CLOSED': 'انتهت مدة التقييم (24 ساعة).',
    'ALREADY_PAID': 'تم تأكيد الدفع من قبل.',
  };
}

class Api {
  Api({http.Client? client, this.base = apiUrl}) : _client = client ?? http.Client();
  final http.Client _client;
  final String base;
  String? token;

  /// Called when the server refuses the token, so the app returns to the login screen.
  void Function()? onSessionEnded;

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body);
  Future<dynamic> patch(String path, Object body) => _send('PATCH', path, body);

  Future<dynamic> putBytes(String path, Uint8List body) => _send('PUT', path, body);
  Future<Uint8List> getBytes(String path) async => await _send('GET', path, null, true) as Uint8List;

  Future<dynamic> _send(String method, String path, [Object? body, bool raw = false]) async {
    final request = http.Request(method, Uri.parse('$base$path'))..headers['Accept'] = raw ? '*/*' : 'application/json';
    final sentToken = token;
    if (sentToken != null) request.headers['Authorization'] = 'Bearer $sentToken';
    if (body is Uint8List) {
      request.headers['Content-Type'] = 'application/octet-stream';
      request.bodyBytes = body;
    } else if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(Duration(seconds: body is Uint8List ? 90 : 20)),
      );
    } on TimeoutException {
      throw ApiError(0, 'OFFLINE', 'timeout');
    } on http.ClientException catch (e) {
      throw ApiError(0, 'OFFLINE', e.message);
    }
    if (raw && response.statusCode < 400) return response.bodyBytes;
    dynamic data;
    try {
      data = response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiError(response.statusCode, 'BAD_RESPONSE', 'not JSON');
    }
    if (response.statusCode < 400) return data;
    final error = data is Map ? data['error'] : null;
    final result = error is Map
        ? ApiError(response.statusCode, '${error['code']}', '${error['message']}', error['details'] as Json?)
        : ApiError(response.statusCode, 'UNKNOWN', 'HTTP ${response.statusCode}');
    if (result.status == 401 && sentToken != null && sentToken == token) onSessionEnded?.call();
    throw result;
  }
}
