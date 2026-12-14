import 'package:glp_dominio/glp_dominio.dart';
import 'package:postgres/postgres.dart';

import 'bd.dart';
import 'errores.dart';
import 'sesiones.dart';

final _patronUsuario = RegExp(r'^[a-z0-9._-]{3,30}$');

String? validarClave(String clave) => clave.length < 4 ? 'La contraseña debe tener al menos 4 caracteres.' : null;

/// Gestión de usuarios (solo administradores) y cambio de la propia contraseña.
class ServicioUsuarios {
  final BaseDatos bd;
  ServicioUsuarios(this.bd);

  /// Crea el primer administrador si la tabla de usuarios está vacía.
  Future<bool> asegurarAdministrador({required String usuario, required String clave, required String nombre}) async {
    return bd.pool.runTx((tx) async {
      final hay = await tx.execute('select 1 from usuarios limit 1');
      if (hay.isNotEmpty) return false;
      await tx.execute(
        Sql.named("insert into usuarios (usuario, nombre, rol, clave_hash) values (@u, @n, 'admin', crypt(@c, gen_salt('bf')))"),
        parameters: {'u': usuario, 'n': nombre, 'c': clave},
      );
      await auditar(tx, tipo: 'usuario', accion: 'Usuario creado', descripcion: '@$usuario · Administrador inicial');
      return true;
    });
  }

  /// Usuarios no eliminados con sus sesiones abiertas (solo administradores).
  Future<List<Map<String, Object?>>> listar(Actor actor) async {
    actor.exigirAdmin();
    final filas = await bd.pool.execute(
      'select u.id, u.usuario, u.nombre, u.rol, u.activo, u.creado_en, '
      'count(s.id) filter (where s.cerrada_en is null and s.expira_en > now()) as sesiones, max(s.ultimo_uso) as ultimo_uso '
      'from usuarios u left join sesiones s on s.usuario_id = u.id where u.eliminado_en is null group by u.id order by u.activo desc, u.nombre',
    );
    return [
      for (final r in filas)
        () {
          final f = r.toColumnMap();
          return {
            'id': f['id'], 'usuario': f['usuario'], 'nombre': f['nombre'], 'rol': f['rol'], 'activo': f['activo'], //
            'creado_en': (f['creado_en'] as DateTime).toIso8601String(),
            'sesiones_abiertas': f['sesiones'],
            'ultimo_uso': (f['ultimo_uso'] as DateTime?)?.toIso8601String(),
          };
        }(),
    ];
  }

  Future<Usuario> crear(Actor actor, Map<String, Object?> j) async {
    actor.exigirAdmin();
    final usuario = texto(j, 'usuario').trim().toLowerCase();
    final nombre = texto(j, 'nombre').trim().replaceAll(RegExp(r'\s+'), ' ');
    final rol = texto(j, 'rol');
    final clave = texto(j, 'clave');
    final errores = <String, String>{
      if (!_patronUsuario.hasMatch(usuario)) 'usuario': 'De 3 a 30 caracteres: letras minúsculas, números, punto, guion o guion bajo.',
      if (nombre.length < 3 || nombre.length > 80) 'nombre': 'El nombre debe tener entre 3 y 80 caracteres.',
      if (rol != rolAdmin && rol != rolTrabajador) 'rol': 'Selecciona un rol.',
      if (validarClave(clave) != null) 'clave': validarClave(clave)!,
    };
    if (errores.isNotEmpty) throw ErrorApi.solicitud(errores.values.first, errores: errores);
    try {
      return await bd.pool.runTx((tx) async {
        final r = await tx.execute(
          Sql.named("insert into usuarios (usuario, nombre, rol, clave_hash) values (@u, @n, @r, crypt(@c, gen_salt('bf'))) returning id"),
          parameters: {'u': usuario, 'n': nombre, 'r': rol, 'c': clave},
        );
        final nuevo = Usuario(id: r.first[0] as String, usuario: usuario, nombre: nombre, rol: rol);
        await auditar(tx, tipo: 'usuario', accion: 'Usuario creado', descripcion: '@$usuario · ${nuevo.etiquetaRol}', usuario: actor);
        return nuevo;
      });
    } on ServerException catch (e) {
      if (e.code == '23505') throw const ErrorApi.conflicto('Ese nombre de usuario ya existe.', errores: {'usuario': 'Ese nombre de usuario ya existe.'});
      rethrow;
    }
  }

  /// Cambia nombre, rol, estado o contraseña. Desactivar o cambiar la contraseña cierra sus sesiones.
  Future<void> actualizar(Actor actor, String id, Map<String, Object?> j) async {
    actor.exigirAdmin();
    await bd.pool.runTx((tx) async {
      final filas = await tx.execute(Sql.named('select usuario, nombre, rol, activo from usuarios where id = @id:uuid and eliminado_en is null for update'),
          parameters: {'id': id});
      if (filas.isEmpty) throw const ErrorApi.noEncontrado('El usuario no existe.');
      final f = filas.first.toColumnMap();
      final usuario = f['usuario'] as String;
      final cambios = <String>[];

      if (j['nombre'] is String) {
        final nombre = (j['nombre'] as String).trim().replaceAll(RegExp(r'\s+'), ' ');
        if (nombre.length < 3 || nombre.length > 80) throw const ErrorApi.solicitud('El nombre debe tener entre 3 y 80 caracteres.');
        if (nombre != f['nombre']) {
          await tx.execute(Sql.named('update usuarios set nombre = @n where id = @id:uuid'), parameters: {'n': nombre, 'id': id});
          cambios.add('nombre: $nombre');
        }
      }
      final quitaAdmin = j['rol'] is String && j['rol'] != f['rol'] && f['rol'] == rolAdmin;
      final desactiva = j['activo'] == false && f['activo'] == true;
      if ((quitaAdmin || desactiva) && id == actor.id) {
        throw const ErrorApi.conflicto('No puedes quitarte el rol de administrador ni desactivar tu propio usuario.');
      }
      if (quitaAdmin || (desactiva && f['rol'] == rolAdmin)) {
        final otros = await tx.execute(Sql.named("select count(*) from usuarios where rol = 'admin' and activo and id <> @id:uuid"), parameters: {'id': id});
        if ((otros.first[0] as int) == 0) throw const ErrorApi.conflicto('Debe quedar al menos un administrador activo.');
      }
      if (j['rol'] is String && j['rol'] != f['rol']) {
        final rol = j['rol'] as String;
        if (rol != rolAdmin && rol != rolTrabajador) throw const ErrorApi.solicitud('Rol no válido.');
        await tx.execute(Sql.named('update usuarios set rol = @r where id = @id:uuid'), parameters: {'r': rol, 'id': id});
        cambios.add('rol: ${rol == rolAdmin ? 'Administrador' : 'Trabajador'}');
      }
      var cerrar = false;
      if (j['activo'] is bool && j['activo'] != f['activo']) {
        await tx.execute(Sql.named('update usuarios set activo = @a where id = @id:uuid'), parameters: {'a': j['activo'], 'id': id});
        cambios.add(j['activo'] == true ? 'reactivado' : 'desactivado');
        cerrar = j['activo'] == false;
      }
      if (j['clave'] is String) {
        final error = validarClave(j['clave'] as String);
        if (error != null) throw ErrorApi.solicitud(error, errores: {'clave': error});
        await tx.execute(Sql.named("update usuarios set clave_hash = crypt(@c, gen_salt('bf')) where id = @id:uuid"), parameters: {'c': j['clave'], 'id': id});
        cambios.add('contraseña restablecida');
        cerrar = true;
      }
      if (j['cerrar_sesiones'] == true) {
        cerrar = true;
        cambios.add('sesiones cerradas');
      }
      if (cerrar) {
        await tx.execute(Sql.named('update sesiones set cerrada_en = now() where usuario_id = @id:uuid and cerrada_en is null'), parameters: {'id': id});
      }
      if (cambios.isEmpty) return;
      await tx.execute(Sql.named('update usuarios set actualizado_en = now() where id = @id:uuid'), parameters: {'id': id});
      await auditar(tx, tipo: 'usuario', accion: 'Usuario modificado', descripcion: '@$usuario · ${cambios.join(', ')}', usuario: actor);
    });
  }

  /// Elimina un usuario desactivado. Se conserva la fila (marcada) para el historial.
  Future<void> eliminar(Actor actor, String id) async {
    actor.exigirAdmin();
    await bd.pool.runTx((tx) async {
      final filas = await tx.execute(Sql.named('select usuario, nombre, activo from usuarios where id = @id:uuid and eliminado_en is null for update'),
          parameters: {'id': id});
      if (filas.isEmpty) throw const ErrorApi.noEncontrado('El usuario no existe.');
      final f = filas.first.toColumnMap();
      if (id == actor.id) throw const ErrorApi.conflicto('No puedes eliminar tu propio usuario.');
      if (f['activo'] == true) throw const ErrorApi.conflicto('Solo se pueden eliminar usuarios desactivados. Desactívalo primero.');
      await tx.execute(Sql.named('update usuarios set eliminado_en = now(), actualizado_en = now() where id = @id:uuid'), parameters: {'id': id});
      await tx.execute(Sql.named('update sesiones set cerrada_en = coalesce(cerrada_en, now()), fcm_token = null where usuario_id = @id:uuid'),
          parameters: {'id': id});
      await auditar(tx, tipo: 'usuario', accion: 'Usuario eliminado', descripcion: '@${f['usuario']} · ${f['nombre']}', usuario: actor);
    });
  }

  Future<void> cambiarClavePropia(Actor actor, String actual, String nueva) async {
    final error = validarClave(nueva);
    if (error != null) throw ErrorApi.solicitud(error, errores: {'nueva': error});
    await bd.pool.runTx((tx) async {
      final ok = await tx.execute(Sql.named('select clave_hash = crypt(@c, clave_hash) from usuarios where id = @id:uuid'), parameters: {'c': actual, 'id': actor.id});
      if (ok.isEmpty || ok.first[0] != true) throw const ErrorApi.solicitud('La contraseña actual no es correcta.', errores: {'actual': 'La contraseña actual no es correcta.'});
      await tx.execute(Sql.named("update usuarios set clave_hash = crypt(@c, gen_salt('bf')), actualizado_en = now() where id = @id:uuid"),
          parameters: {'c': nueva, 'id': actor.id});
      // Cierra las demás sesiones (los otros dispositivos tendrán que volver a entrar).
      await tx.execute(Sql.named('update sesiones set cerrada_en = now() where usuario_id = @u:uuid and id <> @s:uuid and cerrada_en is null'),
          parameters: {'u': actor.id, 's': actor.sesionId});
      await auditar(tx, tipo: 'usuario', accion: 'Contraseña cambiada', descripcion: '@${actor.usuario}', usuario: actor);
    });
  }
}
