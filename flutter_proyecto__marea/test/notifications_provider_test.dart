import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_proyecto_marea/models/app_notification.dart';
import 'package:flutter_proyecto_marea/providers/notifications_provider.dart';
import 'package:flutter_proyecto_marea/services/local_notification_service.dart';
import 'package:flutter_proyecto_marea/services/notification_service.dart';
import 'package:flutter_proyecto_marea/widgets/notification_bell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

// Repositorio falso: la prueba decide cuándo "llega" una lista de Firestore.
class _FakeRepository implements NotificationRepository {
  final controller = StreamController<List<AppNotification>>.broadcast();
  final markedRead = <String>[];

  @override
  Future<List<AppNotification>> fetch(String uid) async => [];

  @override
  Stream<List<AppNotification>> watch(String uid) => controller.stream;

  @override
  Future<void> markAsRead(String uid, String id) async => markedRead.add(id);

  @override
  Future<void> markAllAsRead(String uid, List<String> ids) async =>
      markedRead.addAll(ids);
}

// Anota lo que se mostraría en la barra del celular.
class _FakePresenter implements NotificationPresenter {
  int permissionRequests = 0;
  final shown = <String>[];

  @override
  Future<void> requestPermission() async => permissionRequests++;

  @override
  Future<void> show(AppNotification notification) async =>
      shown.add(notification.id);
}

AppNotification _n(String id, {bool read = false}) => AppNotification(
  id: id,
  title: 'Título $id',
  body: 'Texto $id',
  type: 'mensajes',
  read: read,
  createdAt: DateTime(2026, 12, 1),
);

void main() {
  late _FakeRepository repo;
  late _FakePresenter presenter;
  late NotificationsProvider provider;
  String? uid;

  setUp(() {
    repo = _FakeRepository();
    presenter = _FakePresenter();
    uid = 'u1';
    provider = NotificationsProvider(
      repository: repo,
      currentUid: () => uid,
      presenter: presenter,
    );
  });

  tearDown(() async {
    provider.dispose();
    await repo.controller.close();
  });

  group('NotificationsProvider en tiempo real', () {
    test('la primera lista solo marca pendientes, no llena la barra', () async {
      provider.start();
      repo.controller.add([_n('a'), _n('b')]);
      await pumpEventQueue();

      expect(provider.unreadCount, 2);
      expect(provider.hasUnread, isTrue);
      expect(presenter.shown, isEmpty);
    });

    test('una notificación nueva sin leer se muestra una sola vez', () async {
      provider.start();
      repo.controller.add([_n('a')]);
      await pumpEventQueue();

      repo.controller.add([_n('b'), _n('a')]);
      await pumpEventQueue();
      expect(presenter.shown, ['b']);

      // Misma lista otra vez (por ejemplo, un cambio de metadatos).
      repo.controller.add([_n('b'), _n('a')]);
      await pumpEventQueue();
      expect(presenter.shown, ['b']);
      expect(provider.unreadCount, 2);
    });

    test('lo que llega ya leído no se muestra', () async {
      provider.start();
      repo.controller.add([]);
      await pumpEventQueue();

      repo.controller.add([_n('x', read: true)]);
      await pumpEventQueue();

      expect(presenter.shown, isEmpty);
      expect(provider.hasUnread, isFalse);
    });

    test('pide el permiso una sola vez', () {
      provider.start();
      provider.start();
      provider.stop();
      provider.start();

      expect(presenter.permissionRequests, 1);
    });

    test('marcar como leída baja el contador y guarda en Firestore', () async {
      provider.start();
      repo.controller.add([_n('a'), _n('b')]);
      await pumpEventQueue();

      await provider.markAsRead('a');

      expect(provider.unreadCount, 1);
      expect(repo.markedRead, ['a']);
    });

    test('stop deja de escuchar y borra la lista', () async {
      provider.start();
      repo.controller.add([_n('a')]);
      await pumpEventQueue();
      expect(provider.listening, isTrue);

      provider.stop();
      repo.controller.add([_n('a'), _n('z')]);
      await pumpEventQueue();

      expect(provider.listening, isFalse);
      expect(provider.items, isEmpty);
      expect(presenter.shown, isEmpty);
    });

    test('sin sesión no escucha nada', () {
      uid = null;
      provider.start();

      expect(provider.listening, isFalse);
      expect(provider.unreadCount, 0);
    });

    test('al volver a entrar, lo que ya existía no se vuelve a avisar', () async {
      provider.start();
      repo.controller.add([_n('a')]);
      await pumpEventQueue();
      provider.stop();

      provider.start();
      repo.controller.add([_n('a')]);
      await pumpEventQueue();

      expect(presenter.shown, isEmpty);
      expect(provider.unreadCount, 1);
    });
  });

  group('LocalNotificationService', () {
    test('el id del sistema es estable y no negativo', () {
      final first = LocalNotificationService.notificationIdFor('abc123');
      final second = LocalNotificationService.notificationIdFor('abc123');

      expect(first, second);
      expect(first, greaterThanOrEqualTo(0));
      expect(first, lessThanOrEqualTo(0x7fffffff));
      expect(
        LocalNotificationService.notificationIdFor('abc124'),
        isNot(first),
      );
    });
  });

  group('NotificationBell', () {
    testWidgets('muestra el punto rojo solo si hay pendientes', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<NotificationsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: Scaffold(body: Center(child: NotificationBell())),
          ),
        ),
      );
      expect(find.byKey(NotificationDot.dotKey), findsNothing);

      provider.start();
      repo.controller.add([_n('a')]);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(NotificationDot.dotKey), findsOneWidget);

      await provider.markAsRead('a');
      await tester.pump();
      expect(find.byKey(NotificationDot.dotKey), findsNothing);
    });
  });
}
