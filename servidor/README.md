# Servidor de GLP Control (Dart + PostgreSQL)

API REST que usa la app Android. Valida todas las reglas de negocio con el mismo paquete que la app (`../paquetes/glp_dominio`) y PostgreSQL las vuelve a proteger con restricciones y disparadores.

## Arrancar

### Con Docker (recomendado)

Primero crea `servidor/.env` (no se sube al repositorio) y pon una contraseña para la base de datos:

```bash
cd servidor
cp .env.ejemplo .env
```

Para **probar** (API en `http://127.0.0.1:8080`, solo en esta máquina):

```bash
docker compose up -d --build
```

El primer arranque crea las tablas y el administrador `admin`. Si dejas `ADMIN_CLAVE` vacía, se genera una contraseña aleatoria; la ves con `docker compose logs api`. Cámbiala al entrar.

Datos de demostración (los mismos clientes del prototipo y el usuario `trabajador` / `1234`), **solo para pruebas**:

```bash
docker compose run --rm api /app/sembrar
```

Para probar desde un celular en la red local, pon `API_PUERTO=8080` en `.env` y compila la app de prueba con HTTP (ver `app/README.md`).

### En producción

Necesitas un dominio (por ejemplo `glp.tuempresa.pe`) que apunte a la IP del servidor y los puertos 80 y 443 abiertos. En `.env` pon `DOMINIO`, una `DB_CLAVE` larga y, si quieres, `ADMIN_CLAVE`. Luego:

```bash
docker compose --profile produccion up -d --build
```

El servicio `proxy` (Caddy) obtiene y renueva solo el certificado de Let's Encrypt, redirige HTTP a HTTPS y rechaza peticiones de más de 2 MB. La API queda accesible solo a través de él. En la app usa `https://tu-dominio`.

Si ya tenías una base creada con la contraseña anterior (`glp_cambiar`), cámbiala antes de poner la nueva en `.env`:

```bash
docker compose exec db psql -U glp -d glp -c "alter user glp password 'la-nueva-clave'"
```

### Respaldos

El servicio `respaldo` guarda una copia de la base cada 24 horas (y al arrancar) en `servidor/respaldos/glp-AAAA-MM-DD_HHMM.dump` y borra las de más de `RESPALDO_DIAS` días. **Copia esa carpeta fuera del servidor** (otro disco, Google Drive, etc.): si se daña la máquina, se pierde con ella.

Para restaurar un respaldo en una base nueva y revisarla:

```bash
docker compose cp respaldos/glp-2026-12-14_2325.dump db:/tmp/respaldo.dump
docker compose exec db createdb -U glp glp_restaurada
docker compose exec db pg_restore -U glp -d glp_restaurada --no-owner /tmp/respaldo.dump
```

Para reemplazar la base en uso: detén la API (`docker compose stop api`), borra y crea `glp` con `dropdb`/`createdb`, restaura igual que arriba y vuelve a arrancar la API.

### Sin Docker

Con un PostgreSQL 14 o superior ya instalado y el SDK de Dart 3.8+:

```bash
cd servidor
dart pub get
DATABASE_URL='postgresql://usuario:clave@localhost:5432/glp?sslmode=disable' ADMIN_CLAVE=1234 dart run bin/servidor.dart
```

| Variable | Por defecto | Uso |
| --- | --- | --- |
| `DATABASE_URL` | (obligatoria) | `postgresql://usuario:clave@host:5432/base?sslmode=disable` (`sslmode=require` para una base remota) |
| `PORT` | `8080` | Puerto HTTP |
| `ADMIN_USUARIO` / `ADMIN_CLAVE` / `ADMIN_NOMBRE` | `admin` / (aleatoria) / `Administrador` | Primer administrador, solo si no hay usuarios. Si no indicas la clave, se genera una y se muestra en el registro. |
| `DIAS_DEUDA_ANTIGUA` | `30` | Días sin movimientos para avisar de una deuda (`0` lo desactiva) |
| `DIAS_SESION` | `30` | Días que dura una sesión sin usarse |
| `MIGRACIONES` | `migraciones` | Carpeta con los `.sql` (se aplican solos al arrancar) |

Sin Docker, en producción pon la API detrás de HTTPS (Caddy, Nginx, Cloud Run…) y no abras su puerto a internet: la versión de publicación de la app solo acepta `https://`.

## Pruebas

Necesitan un PostgreSQL al que se pueda conectar el usuario indicado; **la base de la URL se borra y se vuelve a crear**:

```bash
DATABASE_URL_PRUEBAS='postgresql://postgres@127.0.0.1:5432/glp_pruebas?sslmode=disable' dart test
```

## Esquema (`migraciones/001_esquema.sql`)

| Tabla | Contenido |
| --- | --- |
| `usuarios` | `admin` o `trabajador`; contraseña con `crypt()` (bcrypt) |
| `sesiones` | Un token por dispositivo (solo se guarda su SHA-256), con expiración renovable y cierre |
| `clientes` | Id generado en el celular (alta sin conexión). `version` sube con cada cambio del cliente, sus deudas o movimientos: es lo que usa la sincronización |
| `contratos` | Las «deudas» `DE-0001`. Índice único: una activa por cliente |
| `movimientos`, `movimiento_detalles` | Id generado en el celular. `orden` (identidad) decide cuál es el último movimiento |
| `auditoria` | Toda acción que modifica datos, con su responsable |
| `operaciones` | Cada operación recibida de un celular: evita duplicados al reenviar y guarda las rechazadas para revisión |
| `notificaciones` | Avisos por usuario |

Protecciones en la base, además de las del servidor:

- Disparador diferido `detalles_sin_saldo_negativo`: ninguna transacción puede dejar un saldo negativo.
- Disparadores que impiden borrar clientes, deudas, movimientos, auditoría y operaciones.
- `check` de documentos, nombres en mayúsculas, conceptos e importes.

## API

Todas las rutas, salvo `GET /salud` y `POST /auth/login`, exigen `Authorization: Bearer <token>`. Los errores responden `{"error": "mensaje", "errores": {"campo": "mensaje"}}`.

| Ruta | Quién | Descripción |
| --- | --- | --- |
| `POST /auth/login` | todos | `{usuario, clave, dispositivo}` → `{token, usuario}`. 5 intentos fallidos bloquean 5 minutos |
| `POST /auth/logout` · `GET /auth/yo` · `POST /auth/clave` | todos | Cerrar sesión, perfil, cambiar la propia contraseña (cierra las demás sesiones) |
| `GET /sync?desde=N` | todos | Clientes completos (deudas, movimientos y detalles) con `version > N`, de 200 en 200 (`cursor`, `hay_mas`) |
| `POST /sync/operaciones` | todos | Cola del celular: `crear_cliente` y `registrar_movimiento`. Responde una por una `aplicada` o `rechazada` (+`motivo`), sin duplicar si se reenvían |
| `GET /clientes/:id` | todos | Un cliente completo |
| `PUT /clientes/:id` · `POST /clientes/:id/estado` | todos | Editar datos; activar o desactivar (no con deuda) |
| `PUT /clientes/:id/movimientos/:mid` | todos | Modificar el **último** movimiento; puede saldar o reabrir la deuda |
| `GET /notificaciones` · `POST /notificaciones/leidas` | todos | Avisos del usuario; marcar leídas (`{ids}` o todas) |
| `GET /operaciones/revision` | todos | Operaciones rechazadas o con aviso (el trabajador ve solo las suyas) |
| `POST /operaciones/:id/resolver` | admin | Marcar como revisada, con nota |
| `GET /auditoria?q=&tipo=&antes=` | admin | Historial de auditoría, paginado |
| `GET /usuarios` · `POST /usuarios` · `PUT /usuarios/:id` | admin | Usuarios y sesiones abiertas; crear; cambiar nombre, rol, estado, contraseña o `cerrar_sesiones`. Siempre queda al menos un administrador activo |

## Notificaciones que genera

| Tipo | Para | Cuándo |
| --- | --- | --- |
| `rechazo` | autor y administradores | Una operación hecha sin conexión ya no era válida al llegar (p. ej. dos trabajadores cobraron la misma deuda) |
| `aviso` | autor y administradores | Cliente registrado sin conexión con un documento que ya tenía otro cliente: se guarda sin documento para no perder sus movimientos |
| `deuda_antigua` | todos los usuarios | Deuda activa sin movimientos hace `DIAS_DEUDA_ANTIGUA` días (se revisa cada hora; una vez por periodo de inactividad) |
| `usuario` | el propio usuario | Se inició sesión con su cuenta en un dispositivo |
