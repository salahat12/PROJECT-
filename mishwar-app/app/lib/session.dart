import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'models.dart';

/// Where the token is kept between runs. Replaced by a memory store in tests.
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? token);
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([this._key = 'token']);
  final String _key;
  static const _storage = FlutterSecureStorage();
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String? token) =>
      token == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: token);
}

/// The logged-in account, and the live connection that belongs to it.
class Session extends ChangeNotifier {
  Session(this.api, this._store, {this.realtime = true, this.forAdmins = false}) {
    api.onSessionEnded = () {
      notice = 'انتهت الجلسة. سجّل الدخول من جديد.';
      unawaited(_clear());
    };
  }

  final Api api;
  final TokenStore _store;
  final bool realtime;

  /// The dashboard accepts administrators only (FR-85), and the mobile app everyone else.
  final bool forAdmins;
  Json? me;
  bool starting = true;
  String? startError;
  String? notice;

  bool get isDriver => me?['role'] == 'driver';
  bool get isPassenger => me?['role'] == 'passenger';

  final _events = StreamController<Json>.broadcast();

  /// Messages {channel, event, data} from the server (Appendix 3-A).
  Stream<Json> get events => _events.stream;
  bool live = false;
  WebSocketChannel? _socket;
  Timer? _retry;
  int _failures = 0;

  Future<void> start() async {
    starting = true;
    startError = null;
    notifyListeners();
    try {
      api.token = await _store.read();
      if (api.token != null) await _loadMe();
    } on ApiError catch (e) {
      // A refused token is cleared by onSessionEnded. When offline, keep it and offer a retry.
      if (e.status == 403) {
        notice = e.text;
        await _clear();
      } else if (e.status != 401) {
        startError = e.text;
      }
    }
    starting = false;
    notifyListeners();
  }

  Future<void> login(String phone, String password) => _enter('/auth/login', {'phone': phone, 'password': password});
  Future<void> register(String role, Json body) => _enter('/auth/register/$role', body);

  Future<void> _enter(String path, Json body) async {
    api.token = null;
    final Json r = await api.post(path, body);
    if ((r['role'] == 'admin') != forAdmins) {
      throw ApiError(403, forAdmins ? 'NOT_ADMIN' : 'ADMIN_ON_PHONE', 'Wrong app for this account.');
    }
    api.token = r['access_token'] as String;
    await _store.write(api.token);
    notice = null;
    await _loadMe();
    notifyListeners();
  }

  Future<void> sendDriverPhoto(String kind, Uint8List image) async {
    me = await api.putBytes('/me/driver/photos/$kind', image) as Json;
    notifyListeners();
  }

  Future<void> refreshMe() async {
    await _loadMe();
    notifyListeners();
  }

  Future<void> _loadMe() async {
    me = await api.get('/me') as Json;
    if (realtime && _socket == null) _connect();
  }

  Future<void> logout() async {
    if (isDriver) {
      try {
        await api.post('/driver/availability', {'online': false});
      } on ApiError {
        // Still log out; the server stops sending offers to drivers it cannot reach.
      }
    }
    try {
      await api.post('/auth/logout');
    } on ApiError {
      // The token is dropped here in any case.
    }
    await _clear();
  }

  Future<void> _clear() async {
    api.token = null;
    me = null;
    _retry?.cancel();
    unawaited(_socket?.sink.close());
    _socket = null;
    live = false;
    notifyListeners();
    await _store.write(null);
  }

  void _connect() {
    final token = api.token;
    if (token == null) return;
    final socket = WebSocketChannel.connect(Uri.parse('${api.base.replaceFirst('http', 'ws')}/ws'));
    _socket = socket;
    socket.ready.then((_) => socket.sink.add(jsonEncode({'type': 'auth', 'token': token})), onError: (_) {});
    socket.stream.listen(
      (raw) {
        final message = jsonDecode('$raw') as Json;
        if (message['event'] == 'ready') {
          live = true;
          _failures = 0;
        }
        _events.add(message); // 'ready' also tells screens to read what they missed
      },
      onError: (_) {},
      onDone: () {
        if (!identical(_socket, socket)) return;
        _socket = null;
        live = false;
        final wait = Duration(seconds: [1, 2, 5, 10, 20][_failures.clamp(0, 4)]);
        _failures++;
        _retry = Timer(wait, _connect);
      },
    );
  }
}

/// Follows one ride: live events when connected, and polling as a safety net (every 3 s without
/// the live connection, every 15 s with it).
class RideWatcher extends ChangeNotifier {
  RideWatcher(this.session, this.ride) {
    _sub = session.events.listen((m) {
      final data = m['data'] as Json? ?? const {};
      if (m['event'] == 'ready' || data['ride_id'] == ride.id) {
        if (m['event'] == 'driver.location') {
          driverAt = Place.fromJson(data);
          driverSeenAt = DateTime.now();
          notifyListeners();
        } else {
          refresh();
        }
      }
    });
    _tick = Timer.periodic(const Duration(seconds: 3), (t) {
      if (!session.live || t.tick % 5 == 0) refresh();
    });
    refresh();
  }

  final Session session;
  Ride ride;
  Place? driverAt;
  DateTime? driverSeenAt;
  Json? route;
  bool offline = false;
  late final StreamSubscription<Json> _sub;
  late final Timer _tick;
  bool _busy = false;
  bool _again = false;
  bool _disposed = false;

  Future<void> refresh() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    final api = session.api;
    try {
      final next = Ride(await api.get('/rides/${ride.id}') as Json);
      final changed = next.status != ride.status;
      ride = next;
      offline = false;
      if (ride.status.withDriver) {
        if (session.isPassenger) {
          driverAt = Place.fromJson(await api.get('/rides/${ride.id}/location') as Json);
          driverSeenAt = DateTime.now();
        }
        if (changed || route == null) route = await api.get('/rides/${ride.id}/route') as Json;
      } else {
        driverAt = null;
        route = null;
      }
    } on ApiError catch (e) {
      offline = e.offline;
    }
    _busy = false;
    if (_disposed) return;
    notifyListeners();
    if (_again) {
      _again = false;
      unawaited(refresh());
    }
  }

  void use(dynamic json) {
    ride = Ride(json as Json);
    route = null;
    notifyListeners();
    refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub.cancel();
    _tick.cancel();
    super.dispose();
  }
}
