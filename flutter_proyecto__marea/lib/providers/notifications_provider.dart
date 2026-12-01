import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
import '../services/auth_service.dart';
import '../services/local_notification_service.dart';
import '../services/notification_service.dart';

// Lista de notificaciones del usuario con sesión iniciada.
//
// Con start() escucha Firestore en tiempo real: la lista y el punto rojo del
// icono se actualizan solos, y cada notificación nueva sin leer también se
// muestra en la barra de notificaciones del celular.
class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider({
    NotificationRepository? repository,
    String? Function()? currentUid,
    NotificationPresenter? presenter,
  }) : _repository = repository ?? const FirestoreNotificationRepository(),
       _currentUid = currentUid ?? (() => AuthService.currentUser?.uid),
       _presenter = presenter ?? LocalNotificationService.instance;

  final NotificationRepository _repository;
  final String? Function() _currentUid;
  final NotificationPresenter _presenter;

  List<AppNotification> _items = [];
  bool _loading = false;
  String? _error;
  String? _loadedUid;

  StreamSubscription<List<AppNotification>>? _subscription;
  String? _watchedUid;
  // Falso hasta recibir la primera lista: lo que ya existía al abrir la app
  // solo marca el punto rojo, no llena la barra del celular de avisos viejos.
  bool _initialSnapshotSeen = false;
  // Ids ya vistos, para avisar una sola vez por notificación.
  final Set<String> _knownIds = {};
  bool _permissionRequested = false;

  List<AppNotification> get items => List.unmodifiable(_items);
  bool get loading => _loading;
  String? get error => _error;
  int get unreadCount => _items.where((n) => !n.read).length;
  bool get hasUnread => _items.any((n) => !n.read);
  bool get listening => _subscription != null;

  // Empieza a escuchar las notificaciones del usuario actual. Es seguro
  // llamarlo varias veces: si ya escucha al mismo usuario, no hace nada.
  void start() {
    final uid = _currentUid();
    if (uid == null) {
      stop();
      return;
    }
    if (_subscription != null && _watchedUid == uid) return;

    stop();
    _watchedUid = uid;
    _loadedUid = uid;
    _error = null;
    _loading = true;
    notifyListeners();

    if (!_permissionRequested) {
      _permissionRequested = true;
      unawaited(_presenter.requestPermission());
    }

    _subscription = _repository
        .watch(uid)
        .listen(
          _onSnapshot,
          onError: (Object e) {
            debugPrint('No se pudieron escuchar las notificaciones: $e');
            _error = 'No se pudieron cargar las notificaciones.';
            _loading = false;
            notifyListeners();
          },
        );
  }

  // Deja de escuchar y borra la lista (por ejemplo al cerrar sesión).
  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _watchedUid = null;
    _initialSnapshotSeen = false;
    _knownIds.clear();
    if (_items.isNotEmpty || _loading) {
      _items = [];
      _loading = false;
      notifyListeners();
    }
  }

  void _onSnapshot(List<AppNotification> items) {
    final fresh = <AppNotification>[
      if (_initialSnapshotSeen)
        for (final n in items)
          if (!n.read && !_knownIds.contains(n.id)) n,
    ];
    _knownIds.addAll(items.map((n) => n.id));
    _initialSnapshotSeen = true;

    _items = items;
    _loading = false;
    _error = null;
    notifyListeners();

    // De la más vieja a la más nueva, para que la última quede arriba.
    for (final n in fresh.reversed) {
      unawaited(_presenter.show(n));
    }
  }

  // Carga (o recarga, al deslizar hacia abajo) desde Firestore.
  Future<void> load() async {
    final uid = _currentUid();
    if (uid != _loadedUid) _items = [];
    _loadedUid = uid;
    _error = null;

    if (uid == null) {
      notifyListeners();
      return;
    }

    _loading = true;
    notifyListeners();
    try {
      final fetched = await _repository.fetch(uid);
      // Lo recién leído ya no cuenta como "nuevo" para la barra del celular.
      _knownIds.addAll(fetched.map((n) => n.id));
      _items = fetched;
    } catch (e) {
      debugPrint('No se pudieron cargar las notificaciones: $e');
      _error = 'No se pudieron cargar las notificaciones.';
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> markAsRead(String id) async {
    final uid = _currentUid();
    final index = _items.indexWhere((n) => n.id == id);
    if (uid == null || index < 0 || _items[index].read) return;

    _setRead({id}, true);
    try {
      await _repository.markAsRead(uid, id);
    } catch (e) {
      _setRead({id}, false);
      rethrow;
    }
  }

  Future<void> markAllAsRead() async {
    final uid = _currentUid();
    final ids = _items.where((n) => !n.read).map((n) => n.id).toSet();
    if (uid == null || ids.isEmpty) return;

    _setRead(ids, true);
    try {
      await _repository.markAllAsRead(uid, ids.toList());
    } catch (e) {
      _setRead(ids, false);
      rethrow;
    }
  }

  void _setRead(Set<String> ids, bool read) {
    _items = [
      for (final n in _items) ids.contains(n.id) ? n.copyWith(read: read) : n,
    ];
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
