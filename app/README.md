# GLP Control · App Android (Flutter)

App para los trabajadores y administradores de la distribuidora. Funciona **sin conexión**: los clientes y movimientos nuevos se guardan en el celular y se envían solos al recuperar la señal.

## Compilar el APK

Necesitas Flutter 3.50 o superior con el SDK de Android (Android Studio lo instala).

```bash
cd app
flutter pub get
flutter build apk --release --dart-define=GLP_SERVIDOR=https://glp.tuempresa.pe
```

El APK queda en `build/app/outputs/flutter-apk/app-release.apk`. `GLP_SERVIDOR` es solo el valor por defecto: en la pantalla de inicio de sesión se puede cambiar con el botón «Servidor». Sin `--dart-define` apunta a `http://10.0.2.2:8080`, que es tu computadora vista desde el emulador.

La versión de publicación **solo se conecta por HTTPS** y **exige tu propia clave de firma** (sin ella no compila).

### Firmar el APK

Una sola vez, crea la clave (te pedirá contraseñas):

```bash
keytool -genkeypair -v -keystore ~/glp-publicacion.jks -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias glp
```

Y crea `app/android/key.properties` (está en `.gitignore`, no se sube):

```properties
storeFile=/home/tu-usuario/glp-publicacion.jks
storePassword=la-contraseña-del-almacén
keyAlias=glp
keyPassword=la-contraseña-de-la-clave
```

**Guarda una copia del `.jks` y de sus contraseñas fuera de la computadora.** Android solo instala una actualización si está firmada con la misma clave: si la pierdes, habrá que desinstalar la app en cada celular (y se perdería lo que no se haya enviado).

### Probar sin HTTPS

Contra tu computadora en la red local (por ejemplo `http://192.168.1.20:8080`, con `API_PUERTO=8080` en `servidor/.env`):

- `flutter run` (depuración) permite HTTP.
- Un APK de prueba que permita HTTP y se firme con la clave de depuración:

```bash
GLP_FIRMA_DEPURACION=1 GLP_PERMITIR_HTTP=1 flutter build apk --release --dart-define=GLP_SERVIDOR=http://192.168.1.20:8080
```

No repartas ese APK: no se podrá actualizar con el definitivo.

## Cómo funciona sin conexión

```
Pantallas ──► EstadoApp ──► SQLite del celular
                 │            · copia de los clientes del servidor (con su versión)
                 │            · cola de operaciones sin enviar
                 │            · notificaciones
                 ▼
            API del servidor (cuando hay señal: cada minuto, al volver la red y al abrir la app)
```

- Lo que ve la app = copia del servidor + cola aplicada encima con las mismas reglas (`glp_dominio`). Por eso, sin conexión, los saldos se actualizan al instante y **nunca se puede pagar ni devolver más de lo que se debe**.
- **Con o sin conexión**: registrar clientes y movimientos.
- **Solo con conexión**: modificar o desactivar clientes, modificar el último movimiento, cambiar contraseñas, auditoría y usuarios. Antes de modificar un cliente se envía su cola; si no se puede, no se modifica.
- Al sincronizar, el servidor vuelve a validar todo. Si otro trabajador ya cobró esa deuda, la operación se **rechaza**: aparece en «Avisos» del celular, como notificación de Android y en «Operaciones por revisar» del administrador.
- Las deudas abiertas sin conexión se ven como «Deuda nueva» hasta que el servidor les asigna su código `DE-0001`.
- Cerrar sesión no borra la cola: se envía cuando ese usuario vuelve a entrar. Si la sesión se cierra desde el servidor, la app pide volver a entrar y conserva lo pendiente.

## Roles

| | Trabajador | Administrador |
| --- | --- | --- |
| Clientes, movimientos, resumen, avisos | ✔ | ✔ |
| Auditoría | ✘ (la pestaña no aparece y el servidor responde 403) | ✔ |
| Usuarios y sesiones | ✘ | ✔ |
| Operaciones por revisar | las suyas | todas, y las marca como revisadas |

## Notificaciones

La app descarga los avisos al sincronizar y muestra los nuevos en la barra de Android (pide permiso la primera vez): operaciones rechazadas, clientes registrados sin documento por duplicado, deudas sin movimientos y nuevos inicios de sesión con tu usuario. Con la app cerrada no llegan; para eso haría falta Firebase Cloud Messaging.

## Pruebas

```bash
flutter test                                   # pantallas (sin servidor)
GLP_SERVIDOR_PRUEBAS=http://127.0.0.1:8080 flutter test test/sincronizacion_test.dart
```

La segunda necesita un servidor recién cargado con los datos de demostración (`dart run bin/sembrar.dart` sobre una base vacía).

## Estructura

```
lib/main.dart                     Arranque, sincronización periódica y al volver la red
lib/tema.dart                     Colores del prototipo (claro y oscuro)
lib/datos/estado.dart             EstadoApp: sesión, acciones sobre clientes y cuándo sincronizar
lib/datos/vista_local.dart        Copia del servidor + cola sin enviar (función pura)
lib/datos/intercambio.dart        Enviar la cola y descargar cambios
lib/datos/notificaciones.dart     Descargar y mostrar notificaciones
lib/datos/contador_auditoria.dart Contador de la pestaña Auditoría
lib/datos/registro_push.dart      Token de Firebase en el servidor
lib/datos/push.dart               Firebase Cloud Messaging
lib/datos/segundo_plano.dart      Envío de la cola con la app cerrada (WorkManager)
lib/datos/almacen.dart            SQLite (sqflite)
lib/datos/api.dart                Cliente HTTP
lib/datos/servicios.dart          Token cifrado, notificaciones de Android, nombre del dispositivo
lib/datos/reporte.dart            PDF de deudas
lib/pantallas/                    Una pantalla por archivo
lib/widgets/comunes.dart          Componentes compartidos, un archivo por tema en widgets/comunes/
```
