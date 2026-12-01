import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'core/app_navigator.dart';
import 'services/local_notification_service.dart';

import 'app.dart';
import 'firebase_options.dart';
// Ajusta esta ruta según la ubicación real de tu archivo:
// import 'flows/mental_health_map/screens/firestore_seed_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // funcion que se ejecuta al recibir una notificacion
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  await LocalNotificationService.instance.init(
    onTap: openNotificationsFromTap,
  );

  if (kDebugMode) {
    try {
      // Descomenta cuando se importa firestore_seed_data.dart:
      // await seedJaliscoCareCenters(FirebaseFirestore.instance);
    } catch (e) {
      debugPrint('No se pudo ejecutar seedJaliscoCareCenters: $e');
    }
  }

  runApp(const MareaApp());
}

// muestra en consola la notificacion recibida
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  print("Title del mensaje: ${message.notification?.title}");
  print("Body del mensaje: ${message.notification?.body}");
  print("ID del mensaje: ${message.messageId}");
}