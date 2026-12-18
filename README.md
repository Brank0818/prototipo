# GLP Control · Gestión de deudas

Control de las deudas de dinero y de balones (5 kg, 10 kg y 45 kg) de los clientes de una distribuidora de GLP.

| Carpeta | Qué es |
| --- | --- |
| [`app/`](app/README.md) | **App Android** (Flutter + Dart): funciona sin conexión, roles trabajador y administrador, notificaciones |
| [`servidor/`](servidor/README.md) | **API** (Dart) y **base de datos PostgreSQL**, con Docker |
| `paquetes/glp_dominio/` | Reglas de negocio en Dart, compartidas por la app y el servidor |
| `index.html`, `css/`, `js/` | Prototipo web original (solo navegador) |

## Puesta en marcha rápida (pruebas)

```bash
cd servidor
cp .env.ejemplo .env
```

Pon una contraseña en `DB_CLAVE` y `API_PUERTO=8080` en `servidor/.env`, y luego:

```bash
docker compose up -d --build
```

```bash
docker compose run --rm api /app/sembrar
```

```bash
cd app
GLP_FIRMA_DEPURACION=1 GLP_PERMITIR_HTTP=1 flutter build apk --release --dart-define=GLP_SERVIDOR=http://IP-DE-TU-SERVIDOR:8080
```

Instala `app/build/app/outputs/flutter-apk/app-release.apk` en el celular y entra con `admin` (la contraseña de `ADMIN_CLAVE`, o la que muestra `docker compose logs api`) o `trabajador` / `1234` (datos de demostración).

Para producción (HTTPS, clave de firma propia, respaldos) sigue [`servidor/README.md`](servidor/README.md) y [`app/README.md`](app/README.md).

### Reglas de la versión Android

- Todas las reglas del prototipo (abajo) se mantienen y se validan dos veces: en el celular y en el servidor. PostgreSQL además impide saldos negativos y borrados.
- **Sin conexión** se pueden registrar clientes y movimientos; se envían solos al volver la señal. **Modificar** (clientes, estado, último movimiento) **exige conexión**.
- **Ningún saldo puede quedar negativo**, tampoco por operaciones hechas sin conexión en dos celulares a la vez: el servidor aplica la primera que llega y rechaza la que ya no cabe, y avisa al trabajador y a los administradores.
- **Sesiones** con token por dispositivo (30 días renovables), cierre de sesión, cierre remoto por un administrador y bloqueo tras 5 intentos fallidos.
- **Trabajadores** y **administradores**: los trabajadores no ven la auditoría ni la gestión de usuarios.
- **Notificaciones**: operaciones rechazadas, clientes duplicados, deudas sin movimientos y nuevos inicios de sesión.

---

## Prototipo web

Prototipo web interactivo para controlar las deudas de dinero y de balones (5 kg, 10 kg y 45 kg) de los clientes de una distribuidora de GLP.

Es **solo frontend**: HTML5, CSS3 y JavaScript puro, sin frameworks, sin backend y sin base de datos real. Los datos se guardan en `localStorage` del navegador.

## Cómo abrirlo

Abre `index.html` directamente en el navegador, o sírvelo con cualquier servidor estático:

```bash
python3 -m http.server 8000
```

y entra en <http://localhost:8000>.

Usuario de prueba: **admin** / **1234** (aparece ya escrito en la pantalla de inicio de sesión).

## Pantallas

| Ruta | Pantalla |
| --- | --- |
| `#/login` | Inicio de sesión |
| `#/clientes` | Lista de clientes: con deuda primero y acordeón «Clientes sin deuda». La búsqueda (en el panel superior) muestra una sola lista de resultados y se limpia al salir de la pantalla. Botón (+) para registrar |
| `#/clientes/nuevo` · `#/clientes/:id/editar` | Registro y edición de clientes. Al registrar se abre directamente la pantalla de movimientos del nuevo cliente |
| `#/clientes/:id/movimiento` | Registro de movimientos con varios conceptos y confirmación |
| `#/clientes/:id` | Detalle: resumen compacto de la deuda y un acordeón por deuda (DE-0001…) con su historial. «Ver datos», «Editar» y «Desactivar» están en el menú kebab |
| `#/resumen` | Panel con totales, balones pendientes, semana y mayores deudas |
| `#/auditoria` | Historial de auditoría con búsqueda y filtros |
| `#/ajustes` | Usuario, datos de prueba y cierre de sesión |

## Reglas de negocio implementadas

- **Saldos calculados**, nunca almacenados: se suman los detalles de los movimientos del contrato activo (`+` deuda, `−` pago o entrega), por separado para dinero, 5 kg, 10 kg y 45 kg.
- Un **movimiento** (id, fecha y hora, responsable, observaciones) puede combinar varios conceptos: deuda de dinero, pago de dinero, deuda de balones y entrega de balones.
- No se puede pagar ni devolver más de lo adeudado: ningún saldo puede quedar negativo.
- **Deudas** (internamente, contratos): como máximo una activa por cliente; en pantalla se muestran como «Deuda DE-0001», activa o saldada. Se **cancela automáticamente** en cuanto un movimiento deja todos los saldos en cero (la confirmación lo avisa). Un contrato cancelado no admite movimientos. Si el cliente vuelve a endeudarse, se crea automáticamente un contrato nuevo con su propio historial, y los anteriores se conservan para consulta.
- La **antigüedad** se cuenta desde el último movimiento del cliente (en su contrato activo) («3 días», «2 semanas», «1 mes y 5 días», «1 año y 2 meses») y se actualiza sola cada 30 s.
- Los **clientes** no se eliminan: se desactivan (solo si no tienen deuda pendiente) y pueden reactivarse.
- Cada acción queda registrada en la **auditoría** con el usuario responsable.

## Estructura

```
index.html            Punto de entrada
css/styles.css        Sistema visual completo (tema oscuro, acento lavanda, barra lateral en escritorio y barra inferior en móvil)
js/utils.js           Formato de dinero y fechas, antigüedad, búsqueda
js/icons.js           Iconos SVG lineales con el mismo trazo
js/domain.js          Modelo de datos y reglas de negocio (saldos, contratos, movimientos, clientes)
js/storage.js         Persistencia en LocalStorage y sesión
js/seed.js            Datos de demostración (generados en orden cronológico)
js/ui.js              Estructura de pantalla, barra inferior, menú, modales y notificaciones
js/views/*.js         Una pantalla por archivo
js/app.js             Arranque y enrutador por hash
```

Los scripts son clásicos (sin módulos ES) para que el prototipo funcione también al abrir el archivo directamente con `file://`.

En **Ajustes** puedes restablecer los datos de demostración o empezar con el sistema vacío.
