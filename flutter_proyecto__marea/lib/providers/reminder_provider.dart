import 'package:flutter/material.dart';

import '../services/reminder_service.dart';

/// Estado del recordatorio diario. Las pantallas hablan con este provider
/// y él con [ReminderService] (igual que el resto de la app).
///
/// Se engancha solo al ciclo de vida: cada vez que la app vuelve a primer plano
/// reprograma los recordatorios (así se cancela el de hoy si ya escribiste).
class ReminderProvider extends ChangeNotifier with WidgetsBindingObserver {
  ReminderProvider() {
    WidgetsBinding.instance.addObserver(this);
  }

  final ReminderService _service = ReminderService.instance;
  String? _uid;
  ReminderPrefs _prefs = const ReminderPrefs();

  bool get enabled => _prefs.enabled;
  TimeOfDay get time => TimeOfDay(hour: _prefs.hour, minute: _prefs.minute);

  /// Hay sesión iniciada (login o arranque de la app con sesión activa).
  Future<void> attach(String uid) async {
    _uid = uid;
    _prefs = await _service.loadPrefs(uid);
    notifyListeners();
    await _service.sync(uid);
  }

  /// Se cerró la sesión: no debe quedar ningún recordatorio en el teléfono.
  Future<void> detach() async {
    _uid = null;
    _prefs = const ReminderPrefs();
    notifyListeners();
    await _service.cancelAll();
  }

  /// Devuelve false si la persona no concedió el permiso de notificaciones
  /// (en ese caso el switch se queda apagado).
  Future<bool> setEnabled(bool value) async {
    final uid = _uid;
    if (uid == null) return false;
    if (value && !await _service.requestPermission()) return false;

    _prefs = _prefs.copyWith(enabled: value);
    notifyListeners();
    await _service.savePrefs(uid, _prefs);
    await _service.sync(uid);
    return true;
  }

  Future<void> setTime(TimeOfDay t) async {
    final uid = _uid;
    if (uid == null) return;
    _prefs = _prefs.copyWith(hour: t.hour, minute: t.minute);
    notifyListeners();
    await _service.savePrefs(uid, _prefs);
    await _service.sync(uid);
  }

  /// Llamar justo después de guardar el registro de HOY
  /// (no al editar un día anterior). Cancela el recordatorio de hoy.
  Future<void> onRecordSaved() async {
    final uid = _uid;
    if (uid == null) return;
    await _service.sync(uid, wroteToday: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final uid = _uid;
    if (state == AppLifecycleState.resumed && uid != null) {
      _service.sync(uid);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // -------------------------------------------------------------------- debug
  Future<void> debugShowNow() => _service.debugShowNow();
  Future<void> debugScheduleIn(Duration d) => _service.debugScheduleIn(d);
}
