# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

GLP Control: app for an LPG (GLP) distributor to track what each customer owes, both money (soles) and borrowed gas cylinders ("balones" of 5, 10 and 45 kg). UI text, comments and identifiers for domain concepts are in Spanish; keep that convention.

Two generations live in this repo:

- **Android version** (current): `app/` (Flutter, Android only), `servidor/` (Dart API on shelf + PostgreSQL via `package:postgres` 3.x), `paquetes/glp_dominio/` (pure Dart business rules shared by both). See "Android version" below.
- **Web prototype** (original reference): root `index.html`, `css/`, `js/`. Plain HTML/CSS/JavaScript: no frameworks, no build step, no package manager, no tests, no linter. Data lives in `localStorage`. The sections "Running" and "Architecture" describe it.

The business rules section applies to both; when a rule changes, change it in `paquetes/glp_dominio/lib/src/reglas.dart` (and in `js/domain.js` if the prototype must follow).

## Android version

Commands (Flutter 3.50 / Dart 3.14; Flutter now imports Material from `package:material_ui/material_ui.dart`):

```bash
cd paquetes/glp_dominio && dart test                      # domain rules
cd servidor && DATABASE_URL_PRUEBAS='postgresql://postgres@127.0.0.1:5432/glp_pruebas?sslmode=disable' dart test   # drops and recreates that DB
cd servidor && DATABASE_URL=... ADMIN_CLAVE=1234 dart run bin/sembrar.dart && DATABASE_URL=... dart run bin/servidor.dart
cd app && flutter analyze && flutter test                  # widget tests, no server
cd app && GLP_SERVIDOR_PRUEBAS=http://127.0.0.1:8080 flutter test test/sincronizacion_test.dart   # needs a freshly seeded server
cd app && flutter build apk --dart-define=GLP_SERVIDOR=https://...
```

- **Domain** (`glp_dominio`): models with `toJson`/`fromJson` (snake_case Spanish keys), `comprobarMovimiento`/`aplicarMovimiento`, `comprobarEdicion`/`aplicarEdicion`, `comprobarLimites`, `validarCliente`, `leerFilas`, formatting (`formatoSoles`, `antiguedad`). Same messages as `js/domain.js`. Both the app and the server call these; never duplicate a rule elsewhere.
- **Server**: every write runs in a transaction that locks the client row (`cargar(..., bloquear: true)`), checks with the domain, writes, audits (`auditar`) and ends with `marcarCambio` (advisory lock + new `clientes.version`, so `/sync?desde=` never skips a commit). Offline-capable operations (`crear_cliente`, `registrar_movimiento`) only enter through `POST /sync/operaciones`, are idempotent by the device-generated id (table `operaciones`) and never throw business errors: they come back `rechazada` with a `motivo`, plus notifications. Edits are separate online-only endpoints. Admin-only routes call `actor.exigirAdmin()`. Schema changes go in a new `migraciones/NNN_*.sql` (applied at startup, never edit an applied one). With `package:postgres` use typed params: `@id:uuid`, `@ids:_uuid`, `@x:boolean`, `@f:timestamptz`.
- **App**: `EstadoApp` (one `ChangeNotifier`, via `provider`) holds the session and the visible data = server copy (SQLite, JSON per client) + pending queue replayed with the domain (`_reconstruir`; ops already in the copy are skipped by id). `sincronizar()` pushes the queue, pulls by cursor, then deletes sent ops, then downloads notifications and shows new ones with `flutter_local_notifications`. Online-only actions go through `enLineaObligatorio` and first require the client's queue to be empty. A 401 expires the session but keeps the queue. Token in `flutter_secure_storage`. Sending the queue: `sincronizar()` called while one is running sets `_repetir` and runs again afterwards; on connectivity change `redRecuperada()` closes the stale HTTP connections (`Api.reiniciarConexiones`) and syncs; with the app open (`reintentar: true`) a failed send with own ops pending retries with backoff (5 s → 1 min). Background: every enqueue (and every failed send) calls `Planificador.programarEnvio()`, a WorkManager one-off task (`app/lib/datos/segundo_plano.dart`, `NetworkType.connected`, `ExistingWorkPolicy.keep`, exponential backoff) that runs `enviarColaEnSegundoPlano` when the phone has network even with the app closed; it reuses `EstadoApp.principal` if it runs in the app's isolate and returns false (retry) while own ops remain.
- **Light/dark mode**: `Colores` (in `tema.dart`) are getters over the active `Paleta` (`oscura` = the prototype's, `clara`), so they can't go in `const` expressions; widgets with color defaults take a nullable color and resolve it in `build`. `aplicarModo` switches the palette and rebuilds/repaints the whole tree; the choice is saved as `tema` in the local store (`EstadoApp.modoClaro`). The toggle is `InterruptorTema` (sun/moon) in the Ajustes top bar.
- **Notifications**: every registered movement creates a `movimiento` notification for the other active users, with structured `datos` (client, concepts, responsible, date); the app shows the client as title (`tituloNotificacion`) and one concept per line plus the responsible, no date (`cuerpoNotificacion`), and tapping it opens the client detail (`navegador` in `main.dart`). Phones get them when the app syncs (every minute while open, on resume, on reconnect) and, if Firebase is configured, by **FCM push**: migration 004 adds `sesiones.fcm_token`, `notificaciones.push_en` and a trigger that does `pg_notify('glp_push')` on insert; `RepartidorPush` (`servidor/lib/src/push.dart`) listens on that channel (plus a 30 s sweep) and sends data-only messages through the HTTP v1 API (`EnvioFcm`, service account at `FCM_CREDENCIALES`; in Docker `servidor/secretos/firebase.json`, git-ignored). The app (`app/lib/datos/push.dart`) registers the token with `POST /auth/push` during sync (`push_registrado` in the local store, reset on login); a foreground push just triggers `sincronizar()`, a background one is shown by `recibirEnSegundoPlano` (separate isolate) which advances `ultima_notificada` so sync doesn't repeat it. Without `app/android/app/google-services.json` the google-services Gradle plugin is skipped, Firebase doesn't start and only sync delivers notifications. They are only system notifications: the app has no in-app notification list (the old «Avisos» screen is gone) and rejected queue ops are dropped on the next sync after being reported.
- UI: only the client detail has a kebab menu; logout is a loose button at the end of Ajustes. Back from Resumen/Auditoría/Ajustes returns to Clientes (`PopScope` in `inicio.dart`). The Auditoría tab shows a counter of other users' visible audit rows since it was last opened (`GET /auditoria/nuevos?desde=`, `auditoria_vista` in the local store). Every page downloaded from `/auditoria` is kept in the local store (`auditoria_copia`, newest 500, cleared on login/logout via `EstadoApp.guardarAuditoria`); offline the screen shows that copy, filtered on the device by type and search, with a «Sin conexión» note.
- Users: an admin can **delete** a user that is already inactive (not themselves): `DELETE /usuarios/:id` sets `usuarios.eliminado_en` (migration 005; soft delete so movements, sessions and audit keep referencing it), hides it from `/usuarios`, blocks login, and frees the username (unique only among non-deleted).
- Report: admins print a PDF of clients with debt from Ajustes («Imprimir reporte de deudas»: `reporteDeudas` in `glp_dominio/lib/src/resumen.dart` computes rows and totals; `app/lib/datos/reporte.dart` draws it with package `pdf` and the bundled Outfit fonts; `Printing.layoutPdf` from package `printing` opens the Android print dialog, which can also save as PDF). It syncs first and notes unsent ops.
- Client list filters (`FiltrosDeuda` in `reglas.dart`), in the list body above the first section: «Balones» (owes cylinders, with or without money), «Dinero» (owes money, with or without cylinders) and «Más de 3 días»; active filters are OR'ed (a client shows if it matches any of them); any active filter hides clients without debt. While the keyboard is open, `Pantalla` and `PantallaInicio` hide the bottom nav and the FAB (the home `Scaffold` has `resizeToAvoidBottomInset: false` so each tab sees the keyboard inset).
- Calling: «Llamar» (client kebab menu and the «Ver datos» dialog, where the phone is also tappable) opens the dialer with `url_launcher` (`tel:`; `<queries>` in the manifest).
- System bars: edge-to-edge with a transparent navigation bar and contrast enforcement off (`ajustarBarrasDelSistema` plus `styles.xml`), otherwise Android draws a white strip at the bottom.
- Password fields (`Entrada(oculto: true)`) always carry the show/hide eye button.
- Workers see the audit too, limited by the server to `movimiento` and `contrato` records. Audit rows may carry `datos` (the concepts of a movement).
- Widget tests run at phone widths and fail on any `RenderFlex` overflow; keep text in rows `Flexible`/`FittedBox`.

## Running (web prototype)

```bash
python3 -m http.server 8000   # then open http://localhost:8000
```

Opening `index.html` via `file://` must also keep working. Test login: `admin` / `1234`.

## Architecture (web prototype)

- **Classic scripts, no ES modules** (required for `file://`). Every file is an IIFE `(function (App) { ... })(window.App)` that attaches to the global `App` namespace: `App.utils`, `App.icon`, `App.domain`, `App.store`/`App.session`, `App.seed`, `App.ui`, `App.views.*`, `App.router`. Load order is fixed by the `<script>` tags in `index.html`; a new file must be added there, after its dependencies and before `js/app.js`.
- **Router** (`js/app.js`): hash routes (`#/clientes/:id/movimiento`, etc.) map to entries in `App.views`. On each `hashchange` the whole screen is re-rendered: `root.innerHTML = view.render(params)`, then `view.mount(root, params)` attaches event listeners. Views without the `public` flag redirect to login; `chromeless` hides the top/bottom bars.
- **View contract** (`js/views/*.js`): `App.views.<name> = { title, render, mount, public?, chromeless? }`. `render` returns an HTML string (built with template literals; always escape user data with `App.utils.escapeHtml`) or `null` for "not found". Screens are composed from helpers in `js/ui.js` (`layout`, `modal`/`confirm`/`alert` returning promises, `toast`, `emptyState`, `cylinderChips`, …).
- **Domain** (`js/domain.js`) holds all business rules. Two layers:
  - Pure builders `buildClient`, `buildContract`, `buildAudit`, `applyMovement`, `applyCancel`, `applyClientStatus` take `(st, …, user, date)` and mutate the given state. `js/seed.js` replays demo data through these same functions in chronological order so contracts and audit stay consistent. Change the rules there and the seed follows.
  - Public operations (`saveClient`, `setClientStatus`, movement registration, `login`, …) validate, call the builders with the current user and time, then call `App.store.save()`. They return `{ ok, errors | message, … }` and don't throw.
- **Store** (`js/storage.js`): one state object `App.store.state` serialized under `glp-control:data:v4`. If the stored `version` doesn't match `VERSION`, the data is discarded and the seed is rebuilt. **Bump `VERSION` (and the key) when the data shape changes.** Changes made in another tab trigger a reload through the `storage` event.

## Business rules to preserve

- Balances are **never stored**. They are always computed by summing the active contract's movement details (`+` debt, `−` payment/return), separately for money and each cylinder size. Money is in **cents** (integers).
- A movement has one or two concepts, distinct and from the same side: `deuda_dinero` + `deuda_balon`, or `pago_dinero` + `entrega_balon` (`validarDetalles`, `maxConceptos = 2` in the Android version; the web prototype still allows any combination). No balance may go negative.
- At most one active contract per client. It auto-cancels when a movement brings all balances to zero, and a cancelled contract accepts no movements. New debt opens a new contract; old ones are kept for history.
- In the UI a contract is called a **deuda** (code `DE-0001`; states shown as «Activa» / «Saldada»). Internal identifiers (`contracts`, `type: 'contrato'`, `status`) keep the contract naming; `upgrade()` in `storage.js` renames old `CT-` codes and audit texts.
- Clients are deactivated (only with no pending debt). In the Android version an admin can then **delete** a deactivated client by typing its name (`comprobarEliminacion`, `nombreConfirmado`; `DELETE /clientes/:id`): its debts and movements are erased, audit rows keep the text with `cliente_id` null, and `clientes_eliminados` carries the deletion to devices through `/sync` (`eliminados`). An admin can also delete a **settled** debt with its movements by long-pressing its header in the detail (`comprobarEliminacionContrato`; `DELETE /clientes/:id/contratos/:contratoId`, audited «Deuda eliminada»); the active one never.
- Movements are never deleted or annulled individually (only with their settled debt or their client, above). Only the client's **last movement** (`lastMovement`, across all its contracts) can be **modified** (`checkEdit` / `editMovement` / `applyEdit`; route `#/clientes/:id/movimiento/:movementId`, same form as a new movement). Its date and responsible are kept; the new concepts must pass the same limits as a new movement (`checkLimits`). Editing can settle the active contract (balances at zero) or reopen a settled one (`applyReopen`). The change is recorded **only in the audit** ("Movimiento modificado", before/after); the UI shows no edited mark or notification.
- Client names are always stored in uppercase (`toLocaleUpperCase('es')` in `cleanClientData` and `buildClient`; `store.init` upgrades names saved before this rule).
- Every mutating action writes an audit record with the responsible user.
- Debt age counts from the client's **last movement** (`lastMovementAt` in `clientSituation`, via `lastMovementDate`), not from contract creation. `data-since` elements are refreshed every 30 s by `tick()` in `app.js`.
