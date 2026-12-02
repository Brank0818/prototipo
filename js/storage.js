/* Persistencia local del prototipo (LocalStorage). No hay backend. */
(function (App) {
  'use strict';

  const DATA_KEY = 'glp-control:data:v4';
  const SESSION_KEY = 'glp-control:session:v1';
  const VERSION = 4; /* v2: cancelación automática · v3: anulación de movimientos · v4: sin anulación; se modifica el último movimiento */

  function read(key) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(raw) : null;
    } catch (e) {
      return null;
    }
  }

  function write(key, value) {
    try {
      localStorage.setItem(key, JSON.stringify(value));
      return true;
    } catch (e) {
      console.warn('No se pudo guardar en LocalStorage', e);
      return false;
    }
  }

  function remove(key) {
    try { localStorage.removeItem(key); } catch (e) { /* sin acceso */ }
  }

  /*
   * Ajustes de presentación sobre datos guardados antes de las reglas actuales
   * (no cambian la forma de los datos, por eso no hace falta subir VERSION):
   * - nombres de clientes en mayúsculas;
   * - códigos de deuda DE-0001 (antes CT-0001) y textos de auditoría con el término "deuda".
   */
  const OLD_ACTIONS = {
    'Contrato creado': 'Deuda abierta',
    'Contrato cancelado automáticamente': 'Deuda saldada automáticamente'
  };
  const oldCode = (text) => String(text).replace(/\bCT-(\d+)/g, 'DE-$1');

  function upgrade(data) {
    let changed = false;
    const set = (obj, key, value) => { if (obj[key] !== value) { obj[key] = value; changed = true; } };
    data.clients.forEach((c) => {
      set(c, 'name', String(c.name).toLocaleUpperCase('es'));
      (c.contracts || []).forEach((k) => set(k, 'code', oldCode(k.code)));
    });
    (data.audit || []).forEach((a) => {
      set(a, 'description', oldCode(a.description));
      if (OLD_ACTIONS[a.action]) set(a, 'action', OLD_ACTIONS[a.action]);
    });
    return changed;
  }

  const store = {
    VERSION,
    state: null,
    init() {
      remove('glp-control:data:v1'); /* datos de versiones anteriores */
      remove('glp-control:data:v2');
      remove('glp-control:data:v3');
      const data = read(DATA_KEY);
      if (data && data.version === VERSION && Array.isArray(data.clients)) {
        this.state = data;
        if (upgrade(data)) this.save();
      } else {
        this.state = App.seed.build();
        this.save();
      }
    },
    save() {
      return write(DATA_KEY, this.state);
    },
    /* Vuelve a cargar los datos de demostración. */
    reset() {
      this.state = App.seed.build();
      this.save();
    },
    /* Deja el sistema vacío (solo el usuario de prueba). */
    clear() {
      this.state = App.seed.empty();
      this.save();
    }
  };

  const session = {
    get() { return read(SESSION_KEY); },
    set(value) { write(SESSION_KEY, value); },
    clear() { remove(SESSION_KEY); },
    user() {
      const s = this.get();
      if (!s || !store.state) return null;
      return store.state.users.find((u) => u.id === s.userId) || null;
    }
  };

  App.store = store;
  App.session = session;
})(window.App);
