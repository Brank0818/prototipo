import 'dart:io';

/// Configuración del servidor (variables de entorno).
class Config {
  /// postgresql://usuario:clave@host:5432/base?sslmode=disable
  final String urlBaseDatos;
  final int puerto;

  /// Primer administrador: se crea solo si no existe ningún usuario.
  final String adminUsuario;
  final String? adminClave;
  final String adminNombre;

  /// Días sin movimientos a partir de los cuales una deuda activa genera una notificación.
  final int diasDeudaAntigua;

  /// Duración de una sesión sin uso (se renueva al usarla).
  final int diasSesion;

  /// Ruta del JSON de la cuenta de servicio de Firebase (push con FCM). Sin él no se envían push.
  final String? fcmCredenciales;

  const Config({
    required this.urlBaseDatos,
    this.puerto = 8080,
    this.adminUsuario = 'admin',
    this.adminClave,
    this.adminNombre = 'Administrador',
    this.diasDeudaAntigua = 30,
    this.diasSesion = 30,
    this.fcmCredenciales,
  });

  factory Config.desdeEntorno([Map<String, String>? entorno]) {
    final e = entorno ?? Platform.environment;
    int numero(String clave, int defecto) => int.tryParse(e[clave] ?? '') ?? defecto;
    final url = e['DATABASE_URL'];
    if (url == null || url.isEmpty) {
      throw StateError('Falta la variable DATABASE_URL (postgresql://usuario:clave@host:5432/base?sslmode=disable).');
    }
    return Config(
      urlBaseDatos: url,
      puerto: numero('PORT', 8080),
      adminUsuario: (e['ADMIN_USUARIO'] ?? 'admin').trim().toLowerCase(),
      adminClave: e['ADMIN_CLAVE'],
      adminNombre: e['ADMIN_NOMBRE'] ?? 'Administrador',
      diasDeudaAntigua: numero('DIAS_DEUDA_ANTIGUA', 30),
      diasSesion: numero('DIAS_SESION', 30),
      fcmCredenciales: (e['FCM_CREDENCIALES'] ?? '').trim().isEmpty ? null : e['FCM_CREDENCIALES']!.trim(),
    );
  }
}
