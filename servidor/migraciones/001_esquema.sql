-- =====================================================================
-- GLP Control · Esquema de PostgreSQL
--
-- Reglas de js/domain.js que también se protegen en la base de datos:
--   * Los saldos NUNCA se guardan: se calculan sumando los detalles de los
--     movimientos del contrato (+ deuda, − pago / entrega). Dinero en céntimos.
--   * Ningún saldo puede quedar negativo: lo comprueba el disparador diferido
--     detalles_sin_saldo_negativo al confirmar cada transacción.
--   * Como máximo un contrato («deuda» DE-0001 en la UI) activo por cliente.
--   * Clientes, contratos, movimientos y auditoría nunca se eliminan.
--   * Toda acción que modifica datos escribe un registro de auditoría (lo
--     hace el servidor en la misma transacción).
--
-- La sincronización usa clientes.version: cada transacción que cambia algo
-- de un cliente (datos, deudas o movimientos) le asigna un valor nuevo de
-- cambios_seq, y la app pide los clientes con versión mayor a la última vista.
-- =====================================================================

create extension if not exists pgcrypto;

create sequence cambios_seq;

-- ======================= Usuarios y sesiones =======================

create table usuarios (
  id              uuid primary key default gen_random_uuid(),
  usuario         text not null unique check (usuario ~ '^[a-z0-9._-]{3,30}$'),
  nombre          text not null check (char_length(btrim(nombre)) between 3 and 80),
  rol             text not null check (rol in ('admin', 'trabajador')),
  clave_hash      text not null,                     -- crypt(clave, gen_salt('bf'))
  activo          boolean not null default true,
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now()
);

create table sesiones (
  id          uuid primary key default gen_random_uuid(),
  usuario_id  uuid not null references usuarios (id),
  token_hash  bytea not null unique,                 -- sha256 del token; el token solo lo tiene el dispositivo
  dispositivo text not null default '',
  creada_en   timestamptz not null default now(),
  ultimo_uso  timestamptz not null default now(),
  expira_en   timestamptz not null,
  cerrada_en  timestamptz
);

create index sesiones_abiertas on sesiones (usuario_id) where cerrada_en is null;

-- ======================= Clientes =======================

create table clientes (
  id              uuid primary key,                  -- generado en el dispositivo (alta sin conexión)
  nombre          text not null check (char_length(nombre) between 3 and 120 and nombre = upper(nombre)),
  tipo_doc        text not null default '' check (tipo_doc in ('', 'DNI', 'RUC', 'CE', 'PAS')),
  num_doc         text not null default '',
  telefono        text not null default '',
  direccion       text not null default '' check (char_length(direccion) <= 160),
  estado          text not null default 'activo' check (estado in ('activo', 'inactivo')),
  creado_en       timestamptz not null default now(),
  creado_por      uuid references usuarios (id),
  actualizado_en  timestamptz not null default now(),
  version         bigint not null default nextval('cambios_seq'),
  constraint clientes_documento_valido check (
    (tipo_doc = '' and num_doc = '')
    or (tipo_doc <> '' and num_doc = '')
    or (tipo_doc = 'DNI' and num_doc ~ '^[0-9]{8}$')
    or (tipo_doc = 'RUC' and num_doc ~ '^[0-9]{11}$')
    or (tipo_doc = 'CE'  and num_doc ~ '^[A-Z0-9]{8,12}$')
    or (tipo_doc = 'PAS' and num_doc ~ '^[A-Z0-9]{6,12}$')
  )
);

create unique index clientes_documento_unico on clientes (tipo_doc, num_doc) where num_doc <> '';
create index clientes_version on clientes (version);

-- ======================= Contratos (en la UI: «deudas») =======================

create sequence contratos_numero_seq;

create table contratos (
  id             uuid primary key,                   -- propuesto por el dispositivo
  cliente_id     uuid not null references clientes (id),
  numero         integer not null unique default nextval('contratos_numero_seq'),
  codigo         text generated always as ('DE-' || lpad(numero::text, 4, '0')) stored,
  estado         text not null default 'activo' check (estado in ('activo', 'cancelado')),
  creado_en      timestamptz not null default now(),
  creado_por     text not null,
  cancelado_en   timestamptz,
  cancelado_por  text,
  reabierto_en   timestamptz,
  reabierto_por  text,
  check ((estado = 'cancelado') = (cancelado_en is not null))
);

alter sequence contratos_numero_seq owned by contratos.numero;

-- Como máximo un contrato activo por cliente.
create unique index contratos_un_activo_por_cliente on contratos (cliente_id) where estado = 'activo';
create index contratos_cliente on contratos (cliente_id);

-- ======================= Movimientos =======================

create table movimientos (
  id                  uuid primary key,              -- generado en el dispositivo (idempotencia)
  orden               bigint generated always as identity unique,  -- orden de aplicación: el mayor es el «último movimiento»
  contrato_id         uuid not null references contratos (id),
  cliente_id          uuid not null references clientes (id),
  fecha               timestamptz not null,          -- cuándo ocurrió (hora del dispositivo)
  registrado_en       timestamptz not null default now(),  -- cuándo llegó al servidor
  responsable_id      uuid not null references usuarios (id),
  responsable_nombre  text not null,
  notas               text not null default '' check (char_length(notas) <= 300),
  modificado_en       timestamptz
);

create index movimientos_cliente on movimientos (cliente_id, orden desc);
create index movimientos_contrato on movimientos (contrato_id);

create table movimiento_detalles (
  movimiento_id  uuid not null references movimientos (id),
  posicion       smallint not null,
  concepto       text not null check (concepto in ('deuda_dinero', 'pago_dinero', 'deuda_balon', 'entrega_balon')),
  monto          bigint,                             -- céntimos (conceptos de dinero)
  balon          text,                               -- '5' | '10' | '45'
  cantidad       integer,
  primary key (movimiento_id, posicion),
  constraint detalle_valido check (
    (concepto in ('deuda_dinero', 'pago_dinero')
      and monto between 1 and 100000000 and balon is null and cantidad is null)
    or (concepto in ('deuda_balon', 'entrega_balon')
      and monto is null and balon in ('5', '10', '45') and cantidad between 1 and 999)
  )
);

-- Ningún saldo de un contrato puede quedar negativo (se comprueba al confirmar).
create function verificar_saldo_contrato() returns trigger
language plpgsql as $$
declare
  v_mov uuid := coalesce(new.movimiento_id, old.movimiento_id);
  v_contrato uuid;
  s record;
begin
  select contrato_id into v_contrato from movimientos where id = v_mov;
  select
    coalesce(sum(case d.concepto when 'deuda_dinero' then d.monto when 'pago_dinero' then -d.monto end), 0) as dinero,
    coalesce(sum(case when d.balon = '5'  then case d.concepto when 'deuda_balon' then d.cantidad else -d.cantidad end end), 0) as b5,
    coalesce(sum(case when d.balon = '10' then case d.concepto when 'deuda_balon' then d.cantidad else -d.cantidad end end), 0) as b10,
    coalesce(sum(case when d.balon = '45' then case d.concepto when 'deuda_balon' then d.cantidad else -d.cantidad end end), 0) as b45
  into s
  from movimientos m join movimiento_detalles d on d.movimiento_id = m.id
  where m.contrato_id = v_contrato;
  if s.dinero < 0 or s.b5 < 0 or s.b10 < 0 or s.b45 < 0 then
    raise exception 'Saldo negativo en el contrato %', v_contrato using errcode = 'check_violation';
  end if;
  return null;
end;
$$;

create constraint trigger detalles_sin_saldo_negativo
  after insert or update or delete on movimiento_detalles
  deferrable initially deferred
  for each row execute function verificar_saldo_contrato();

-- ======================= Auditoría =======================

create table auditoria (
  id              bigint generated always as identity primary key,
  fecha           timestamptz not null default now(),
  tipo            text not null check (tipo in ('cliente', 'contrato', 'movimiento', 'sesion', 'usuario', 'sincronizacion')),
  accion          text not null,
  descripcion     text not null default '',
  usuario_id      uuid references usuarios (id),
  usuario_nombre  text not null default 'Sistema',
  usuario         text not null default '',
  cliente_id      uuid references clientes (id)
);

create index auditoria_fecha on auditoria (fecha desc, id desc);
create index auditoria_cliente on auditoria (cliente_id);

-- ======================= Operaciones recibidas de los dispositivos =======================

-- Cada operación registrada en un dispositivo (con o sin conexión) llega con su
-- id. Guardarla aquí hace que reenviarla no la duplique y conserva las
-- rechazadas (p. ej. un pago que dejaría un saldo negativo porque otro
-- trabajador cobró antes sin conexión) para que un administrador las revise.
create table operaciones (
  id                 uuid primary key,
  usuario_id         uuid not null references usuarios (id),
  tipo               text not null check (tipo in ('crear_cliente', 'registrar_movimiento')),
  cliente_id         uuid,
  datos              jsonb not null,
  fecha_dispositivo  timestamptz,
  recibida_en        timestamptz not null default now(),
  estado             text not null check (estado in ('aplicada', 'rechazada')),
  motivo             text,                           -- por qué se rechazó
  aviso              text,                           -- se aplicó con cambios (p. ej. documento duplicado)
  resuelta_en        timestamptz,
  resuelta_por       uuid references usuarios (id),
  nota_resolucion    text
);

create index operaciones_rechazadas on operaciones (recibida_en desc) where estado = 'rechazada' or aviso is not null;

-- ======================= Notificaciones =======================

create table notificaciones (
  id          bigint generated always as identity primary key,
  usuario_id  uuid not null references usuarios (id),  -- destinatario
  tipo        text not null check (tipo in ('rechazo', 'aviso', 'deuda_antigua', 'usuario', 'sistema')),
  titulo      text not null,
  mensaje     text not null default '',
  cliente_id  uuid references clientes (id),
  clave       text,                                   -- evita repetir la misma notificación
  creada_en   timestamptz not null default now(),
  leida_en    timestamptz,
  unique (usuario_id, clave)
);

create index notificaciones_usuario on notificaciones (usuario_id, id desc);

-- ======================= Nada se elimina =======================

create function impedir_eliminacion() returns trigger
language plpgsql as $$
begin
  raise exception 'Los registros de % no se eliminan', tg_table_name using errcode = 'restrict_violation';
end;
$$;

create trigger clientes_no_se_eliminan before delete on clientes for each row execute function impedir_eliminacion();
create trigger contratos_no_se_eliminan before delete on contratos for each row execute function impedir_eliminacion();
create trigger movimientos_no_se_eliminan before delete on movimientos for each row execute function impedir_eliminacion();
create trigger auditoria_no_se_elimina before delete on auditoria for each row execute function impedir_eliminacion();
create trigger operaciones_no_se_eliminan before delete on operaciones for each row execute function impedir_eliminacion();
