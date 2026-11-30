# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

GLP Control: frontend-only prototype for an LPG (GLP) distributor to track what each customer owes, both money (soles) and borrowed gas cylinders ("balones" of 5, 10 and 45 kg). UI text, comments and identifiers for domain concepts are in Spanish; keep that convention.

Plain HTML/CSS/JavaScript: no frameworks, no build step, no package manager, no tests, no linter. Data lives in `localStorage`.

## Running

```bash
python3 -m http.server 8000   # then open http://localhost:8000
```

Opening `index.html` via `file://` must also keep working. Test login: `admin` / `1234`.

## Architecture

- **Classic scripts, no ES modules** (required for `file://`). Every file is an IIFE `(function (App) { ... })(window.App)` that attaches to the global `App` namespace: `App.utils`, `App.icon`, `App.domain`, `App.store`/`App.session`, `App.seed`, `App.ui`, `App.views.*`, `App.router`. Load order is fixed by the `<script>` tags in `index.html`; a new file must be added there, after its dependencies and before `js/app.js`.
- **Router** (`js/app.js`): hash routes (`#/clientes/:id/movimiento`, etc.) map to entries in `App.views`. On each `hashchange` the whole screen is re-rendered: `root.innerHTML = view.render(params)`, then `view.mount(root, params)` attaches event listeners. Views without the `public` flag redirect to login; `chromeless` hides the top/bottom bars.
- **View contract** (`js/views/*.js`): `App.views.<name> = { title, render, mount, public?, chromeless? }`. `render` returns an HTML string (built with template literals; always escape user data with `App.utils.escapeHtml`) or `null` for "not found". Screens are composed from helpers in `js/ui.js` (`layout`, `modal`/`confirm`/`alert` returning promises, `toast`, `emptyState`, `cylinderChips`, …).
- **Domain** (`js/domain.js`) holds all business rules. Two layers:
  - Pure builders `buildClient`, `buildContract`, `buildAudit`, `applyMovement`, `applyCancel`, `applyClientStatus` take `(st, …, user, date)` and mutate the given state. `js/seed.js` replays demo data through these same functions in chronological order so contracts and audit stay consistent. Change the rules there and the seed follows.
  - Public operations (`saveClient`, `setClientStatus`, movement registration, `login`, …) validate, call the builders with the current user and time, then call `App.store.save()`. They return `{ ok, errors | message, … }` and don't throw.
- **Store** (`js/storage.js`): one state object `App.store.state` serialized under `glp-control:data:v2`. If the stored `version` doesn't match `VERSION`, the data is discarded and the seed is rebuilt. **Bump `VERSION` (and the key) when the data shape changes.** Changes made in another tab trigger a reload through the `storage` event.

## Business rules to preserve

- Balances are **never stored**. They are always computed by summing the active contract's movement details (`+` debt, `−` payment/return), separately for money and each cylinder size. Money is in **cents** (integers).
- A movement can combine several concepts (`deuda_dinero`, `pago_dinero`, `deuda_balon`, `entrega_balon`). No balance may go negative.
- At most one active contract per client. It auto-cancels when a movement brings all balances to zero, and a cancelled contract accepts no movements. New debt opens a new contract; old ones are kept for history.
- In the UI a contract is called a **deuda** (code `DE-0001`; states shown as «Activa» / «Saldada»). Internal identifiers (`contracts`, `type: 'contrato'`, `status`) keep the contract naming; `upgrade()` in `storage.js` renames old `CT-` codes and audit texts.
- Clients are never deleted, only deactivated (and only with no pending debt).
- Movements are never deleted, only **annulled** (`annulMovement` / `applyAnnulment`), with a required reason. Only the client's **last live movement** can be annulled (`lastLiveMovement`, across all its contracts); after annulling it, the previous one becomes the last. An annulled movement stays in the history (`movement.annulment = { date, by, byId, reason }`) but is excluded from balances, debt age and the summary (`liveMovements`). An annulment is refused if replaying the remaining movements in order would make any balance negative. Annulling can reopen a settled contract (`applyReopen`, refused if the client already has another active one) or settle the active one if it leaves all balances at zero.
- Client names are always stored in uppercase (`toLocaleUpperCase('es')` in `cleanClientData` and `buildClient`; `store.init` upgrades names saved before this rule).
- Every mutating action writes an audit record with the responsible user.
- Debt age counts from the client's **last movement** (`lastMovementAt` in `clientSituation`, via `lastMovementDate`; annulled movements don't count), not from contract creation. `data-since` elements are refreshed every 30 s by `tick()` in `app.js`.
