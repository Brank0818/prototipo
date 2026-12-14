import 'almacen.dart';
import 'api.dart';
import 'push.dart';

/// Mantiene registrado en el servidor el token FCM de este celular para la sesión actual.
/// `push_registrado` (en el almacén) guarda el último token enviado.
class RegistroPush {
  final Almacen almacen;
  final Mensajeria mensajeria;
  const RegistroPush(this.almacen, this.mensajeria);

  /// Envía el token si cambió (o si la sesión es nueva). Sin push configurado no hace nada.
  Future<void> registrar(Api api) async {
    final token = await mensajeria.token();
    if (token == null || token == await almacen.leer('push_registrado')) return;
    await api.post('/auth/push', {'token': token});
    await almacen.escribir('push_registrado', token);
  }

  /// Sesión nueva o token renovado: se vuelve a enviar en la próxima sincronización.
  Future<void> olvidar() => almacen.escribir('push_registrado', null);
}
