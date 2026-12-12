import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdatos;
import 'package:timezone/timezone.dart' as tz;

/// Recordatorio diario «Tu conjunto de hoy»: una notificación programada EN el celular
/// (sin servidor, gratis). Sólo Android; la preferencia se guarda en el dispositivo.
class Recordatorio {
  Recordatorio._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _id = 1;
  static const _claveActivo = 'recordatorio_activo';
  static const _claveMinutos = 'recordatorio_minutos';
  static bool _iniciado = false;

  static bool get disponible => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> iniciar() async {
    if (!disponible || _iniciado) return;
    tzdatos.initializeTimeZones();
    try {
      final zona = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zona.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Bogota'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher_foreground')),
    );
    _iniciado = true;
  }

  /// (activo, hora) guardados en este dispositivo. Por defecto 7:00 a. m.
  static Future<(bool, TimeOfDay)> leer() async {
    final prefs = await SharedPreferences.getInstance();
    final minutos = prefs.getInt(_claveMinutos) ?? 7 * 60;
    return (prefs.getBool(_claveActivo) ?? false, TimeOfDay(hour: minutos ~/ 60, minute: minutos % 60));
  }

  /// Programa el aviso diario. Devuelve false si el usuario no dio permiso de notificaciones.
  static Future<bool> activar(TimeOfDay hora) async {
    await iniciar();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final permitido = await android?.requestNotificationsPermission() ?? true;
    if (!permitido) return false;

    final ahora = tz.TZDateTime.now(tz.local);
    var cuando = tz.TZDateTime(tz.local, ahora.year, ahora.month, ahora.day, hora.hour, hora.minute);
    if (!cuando.isAfter(ahora)) cuando = cuando.add(const Duration(days: 1));

    await _plugin.cancel(id: _id);
    await _plugin.zonedSchedule(
      id: _id,
      scheduledDate: cuando,
      title: 'Tu conjunto de hoy',
      body: 'Mira qué te sugiere DRESSIA según el clima de hoy.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'conjunto_hoy',
          'Conjunto del día',
          channelDescription: 'Recordatorio diario con un conjunto sugerido según el clima.',
          color: Color(0xFF6B3FA0),
        ),
      ),
      // Inexacto: Android puede correrlo unos minutos para ahorrar batería (no pide permisos especiales).
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time, // se repite todos los días a esa hora
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_claveActivo, true);
    await prefs.setInt(_claveMinutos, hora.hour * 60 + hora.minute);
    return true;
  }

  static Future<void> desactivar() async {
    await iniciar();
    await _plugin.cancel(id: _id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_claveActivo, false);
  }
}
