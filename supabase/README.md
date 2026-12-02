# Backend de GLP Control (Supabase + PowerSync)

Esquema SQL para la versión Flutter (APK y web) del prototipo. Traslada a PostgreSQL las reglas de negocio de `js/domain.js`.

| Archivo | Contenido |
| --- | --- |
| `migrations/20261202000000_esquema_inicial.sql` | Tablas, funciones (RPC), RLS y publicación para PowerSync |
| `../powersync/sync-rules.yaml` | Qué datos baja cada usuario al celular |

## Arquitectura

```
Flutter (APK / web)
  └─ SQLite local (PowerSync)  ← la app lee y escribe aquí, con o sin conexión
        │  cola de subida → llama a las funciones RPC
        ▼
Supabase: Auth · PostgreSQL · RLS
        │  replicación lógica
        ▼
PowerSync → baja los cambios a todos los dispositivos
```

- **La app nunca escribe directamente en las tablas**: RLS solo permite leer. Toda escritura pasa por una función que valida, aplica la regla y escribe la auditoría.
- **Ids generados en el dispositivo** (UUID) para clientes y movimientos: así se pueden crear sin conexión y reenviar sin duplicarse.
- **Los códigos `DE-0001`** los asigna el servidor al sincronizar. Sin conexión, la app muestra la deuda nueva como «pendiente de sincronizar».
- **Saldos**: nunca se guardan. El servidor los calcula con `saldo_contrato()` (y la vista `saldos_contratos` para el panel web). La app los calcula igual sobre su SQLite local.

## Roles

| | Trabajador | Administrador |
| --- | --- | --- |
| Clientes, movimientos, deudas, resumen | ✔ | ✔ |
| Editar el último movimiento (solo con conexión) | ✔ | ✔ |
| Auditoría | ✘ | ✔ (solo con conexión) |
| Revisar rechazos de sincronización | solo los suyos | todos |
| Roles y activación de usuarios | ✘ | ✔ |

Todo usuario nuevo de Supabase Auth entra como **trabajador**: el rol nunca se toma de los metadatos de registro. El primer administrador se asigna a mano en el editor SQL:

```sql
update perfiles set rol = 'admin' where usuario = 'admin';
```

Desactiva el registro público (Authentication → Providers → Email → «Allow new users to sign up» apagado) y crea los usuarios desde el panel o con la API de administración, con `{"usuario": "...", "nombre": "..."}` en `user_metadata`. Para iniciar sesión con usuario en vez de correo, la app puede convertir `juan` en `juan@glp.local`.

## Funciones

**Desde la cola sin conexión** (devuelven `jsonb` con `estado` y nunca lanzan errores de negocio, para que la cola no se atasque):

| Función | Respuestas |
| --- | --- |
| `registrar_movimiento(id, cliente_id, detalles, notas, fecha, contrato_id)` | `registrado` · `duplicado` · `rechazado` |
| `guardar_cliente(id, nombre, tipo_doc, num_doc, telefono, direccion, fecha)` | `registrado` · `actualizado` · `sin_cambios` · `rechazado` (+ `aviso`) |
| `cambiar_estado_cliente(cliente_id, estado, fecha)` | `actualizado` · `sin_cambios` · `rechazado` |

`detalles` usa este formato (dinero en céntimos):

```json
[{"concepto": "deuda_dinero", "monto": 5000},
 {"concepto": "entrega_balon", "balon": "10", "cantidad": 2}]
```

**Solo con conexión** (lanzan un error con el mensaje para la UI): `editar_ultimo_movimiento`, `registrar_sesion('inicio' | 'cierre')`, `resolver_rechazo`, `cambiar_rol`, `cambiar_estado_usuario`.

## Conflictos sin conexión

Cada dispositivo valida contra su copia local, pero al sincronizar el servidor vuelve a validar contra el estado real:

- **Pago o entrega que dejaría un saldo negativo** (p. ej. dos trabajadores cobraron la misma deuda sin conexión): no se aplica y queda en `rechazos_sync` con el motivo. El trabajador lo ve en su app y el administrador lo revisa y lo marca como resuelto (`resolver_rechazo`). Así se respeta la regla «ningún saldo negativo» sin perder el registro de lo que pasó en la calle.
- **Pago cuando la deuda ya se saldó**, cliente desactivado o datos inválidos: igual, va a `rechazos_sync`.
- **Documento duplicado** (dos trabajadores registraron al mismo cliente): el segundo se guarda sin documento y queda un aviso en `rechazos_sync`, para no perder los movimientos que dependen de él.
- **Fecha del movimiento**: es la del dispositivo (cuándo ocurrió), nunca en el futuro. `registrado_en` guarda cuándo llegó al servidor.
- **Editar el último movimiento** solo está permitido con conexión, porque sin ella no se puede saber con certeza cuál es el último.

## Aplicar el esquema

Con la [CLI de Supabase](https://supabase.com/docs/guides/cli):

```bash
supabase link --project-ref <tu-proyecto>
```

```bash
supabase db push
```

O pega el archivo de la migración en el editor SQL del proyecto.
