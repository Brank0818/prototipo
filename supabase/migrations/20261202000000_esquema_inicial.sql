-- =====================================================================
-- GLP Control · Esquema inicial para Supabase (PostgreSQL)
--
-- Traslada al servidor las reglas de js/domain.js:
--   * Los saldos NUNCA se guardan: se calculan sumando los detalles de
--     los movimientos del contrato (+ deuda, − pago / entrega).
--   * Dinero en céntimos (bigint). Ningún saldo puede quedar negativo.
--   * Como máximo un contrato (deuda «DE-0001») activo por cliente; se
--     cancela solo cuando los saldos llegan a cero.
--   * Clientes y movimientos nunca se eliminan.
--   * Solo el último movimiento del cliente puede modificarse (solo con
--     conexión) y el cambio queda únicamente en la auditoría.
--   * Toda acción que modifica datos escribe un registro de auditoría.
--
-- Roles: 'admin' y 'trabajador'. La única diferencia es que el
-- trabajador no puede leer la auditoría (ni gestionar usuarios).
--
-- Las tablas son de solo lectura para la app: toda escritura pasa por
-- las funciones (RPC) de este archivo, que validan y auditan.
--
-- Funciones que la app llama desde la cola sin conexión (devuelven jsonb
-- y NO lanzan errores de negocio, para que la cola de subida no se
-- bloquee): registrar_movimiento, guardar_cliente, cambiar_estado_cliente.
-- Si una operación hecha sin conexión ya no es válida al sincronizar,
-- se guarda en rechazos_sync para que un administrador la revise.
--
-- Funciones solo con conexión (lanzan error con mensaje para la UI):
-- editar_ultimo_movimiento, registrar_sesion, resolver_rechazo,
-- cambiar_rol, cambiar_estado_usuario.
-- =====================================================================

-- ======================= Perfiles (usuarios) =======================

create table public.perfiles (
  id         uuid primary key references auth.users (id) on delete restrict,
  usuario    text not null unique check (usuario ~ '^[a-z0-9._-]{3,30}$'),
  nombre     text not null check (char_length(trim(nombre)) >= 3),
  rol        text not null default 'trabajador' check (rol in ('admin', 'trabajador')),
  activo     boolean not null default true,
  creado_en  timestamptz not null default now()
);

comment on table public.perfiles is 'Usuarios de la app. Se crean solos al dar de alta un usuario en Supabase Auth, siempre como trabajador.';

-- ======================= Clientes =======================

create table public.clientes (
  id              uuid primary key default gen_random_uuid(),  -- generado en el dispositivo
  nombre          text not null check (char_length(nombre) between 3 and 120 and nombre = upper(nombre)),
  tipo_doc        text not null default '' check (tipo_doc in ('', 'DNI', 'RUC', 'CE', 'PAS')),
  num_doc         text not null default '',
  telefono        text not null default '',
  direccion       text not null default '' check (char_length(direccion) <= 160),
  estado          text not null default 'activo' check (estado in ('activo', 'inactivo')),
  creado_en       timestamptz not null default now(),
  creado_por      uuid references public.perfiles (id),
  actualizado_en  timestamptz not null default now(),
  constraint clientes_documento_valido check (
    num_doc = ''
    or (tipo_doc = 'DNI' and num_doc ~ '^[0-9]{8}$')
    or (tipo_doc = 'RUC' and num_doc ~ '^[0-9]{11}$')
    or (tipo_doc = 'CE'  and num_doc ~ '^[A-Z0-9]{8,12}$')
    or (tipo_doc = 'PAS' and num_doc ~ '^[A-Z0-9]{6,12}$')
  ),
  constraint clientes_telefono_valido check (
    telefono = ''
    or (telefono ~ '^[+0-9][0-9 -]*$'
        and char_length(regexp_replace(telefono, '[^0-9]', '', 'g')) between 6 and 15)
  )
);

create unique index clientes_documento_unico on public.clientes (tipo_doc, num_doc) where num_doc <> '';

-- ======================= Contratos (en la UI: «deudas») =======================

create sequence public.contratos_numero_seq;

create table public.contratos (
  id             uuid primary key default gen_random_uuid(),
  cliente_id     uuid not null references public.clientes (id),
  numero         integer not null unique default nextval('public.contratos_numero_seq'),
  codigo         text generated always as (
                   'DE-' || case when numero < 10000 then lpad(numero::text, 4, '0') else numero::text end
                 ) stored,
  estado         text not null default 'activo' check (estado in ('activo', 'cancelado')),
  creado_en      timestamptz not null default now(),
  creado_por     uuid references public.perfiles (id),
  cancelado_en   timestamptz,
  cancelado_por  uuid references public.perfiles (id),
  reabierto_en   timestamptz,
  reabierto_por  uuid references public.perfiles (id)
);

alter sequence public.contratos_numero_seq owned by public.contratos.numero;

-- Como máximo un contrato activo por cliente.
create unique index contratos_un_activo_por_cliente on public.contratos (cliente_id) where estado = 'activo';
create index contratos_cliente on public.contratos (cliente_id);

-- ======================= Movimientos =======================

create table public.movimientos (
  id                  uuid primary key,  -- generado en el dispositivo (idempotencia de la cola sin conexión)
  contrato_id         uuid not null references public.contratos (id),
  cliente_id          uuid not null references public.clientes (id),
  fecha               timestamptz not null,               -- cuándo ocurrió (hora del dispositivo)
  registrado_en       timestamptz not null default now(), -- cuándo llegó al servidor
  responsable_id      uuid not null references public.perfiles (id),
  responsable_nombre  text not null,
  notas               text not null default '' check (char_length(notas) <= 300)
);

create index movimientos_ultimo on public.movimientos (cliente_id, fecha desc, registrado_en desc);
create index movimientos_contrato on public.movimientos (contrato_id);

create table public.movimiento_detalles (
  id             uuid primary key default gen_random_uuid(),
  movimiento_id  uuid not null references public.movimientos (id) on delete cascade,
  orden          smallint not null,
  concepto       text not null check (concepto in ('deuda_dinero', 'pago_dinero', 'deuda_balon', 'entrega_balon')),
  monto          bigint,   -- céntimos (conceptos de dinero)
  balon          text,     -- '5' | '10' | '45' (conceptos de balones)
  cantidad       integer,
  constraint detalle_valido check (
    (concepto in ('deuda_dinero', 'pago_dinero')
      and monto between 1 and 100000000 and balon is null and cantidad is null)
    or (concepto in ('deuda_balon', 'entrega_balon')
      and monto is null and balon in ('5', '10', '45') and cantidad between 1 and 999)
  ),
  unique (movimiento_id, orden)
);

-- ======================= Auditoría =======================

create table public.auditoria (
  id              bigint generated always as identity primary key,
  fecha           timestamptz not null default now(),   -- cuándo ocurrió la acción
  registrado_en   timestamptz not null default now(),   -- cuándo llegó al servidor
  tipo            text not null check (tipo in ('cliente', 'contrato', 'movimiento', 'sesion', 'sincronizacion', 'usuario')),
  accion          text not null,
  descripcion     text not null default '',
  usuario_id      uuid,
  usuario_nombre  text not null default 'Sistema',
  usuario         text not null default '',
  cliente_id      uuid,
  datos           jsonb
);

create index auditoria_fecha on public.auditoria (fecha desc);
create index auditoria_cliente on public.auditoria (cliente_id);

-- ======================= Operaciones sin conexión rechazadas =======================

create table public.rechazos_sync (
  id                 uuid primary key default gen_random_uuid(),
  operacion_id       uuid,  -- id del movimiento (idempotencia)
  tipo               text not null check (tipo in ('movimiento', 'cliente', 'estado_cliente')),
  cliente_id         uuid,
  datos              jsonb not null,
  motivo             text not null,
  usuario_id         uuid,
  usuario_nombre     text not null default '',
  fecha_dispositivo  timestamptz,
  recibido_en        timestamptz not null default now(),
  resuelto_en        timestamptz,
  resuelto_por       uuid references public.perfiles (id),
  nota_resolucion    text
);

create unique index rechazos_sync_operacion on public.rechazos_sync (operacion_id) where operacion_id is not null;
create index rechazos_sync_pendientes on public.rechazos_sync (recibido_en) where resuelto_en is null;

comment on table public.rechazos_sync is
  'Operaciones registradas sin conexión que ya no eran válidas al sincronizar (p. ej. un pago que dejaría el saldo negativo porque otro trabajador cobró antes). Las revisa un administrador.';

-- ======================= Funciones auxiliares =======================

create function public.es_usuario_activo() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from perfiles where id = auth.uid() and activo);
$$;

create function public.es_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from perfiles where id = auth.uid() and activo and rol = 'admin');
$$;

-- Saldo de un contrato, opcionalmente sin contar un movimiento (para editarlo).
create function public.saldo_contrato(p_contrato_id uuid, p_excluir uuid default null)
returns table (dinero bigint, b5 bigint, b10 bigint, b45 bigint)
language sql stable set search_path = public as $$
  select
    coalesce(sum(case d.concepto when 'deuda_dinero' then d.monto when 'pago_dinero' then -d.monto end), 0)::bigint,
    coalesce(sum(case when d.balon = '5'  then case d.concepto when 'deuda_balon' then d.cantidad else -d.cantidad end end), 0)::bigint,
    coalesce(sum(case when d.balon = '10' then case d.concepto when 'deuda_balon' then d.cantidad else -d.cantidad end end), 0)::bigint,
    coalesce(sum(case when d.balon = '45' then case d.concepto when 'deuda_balon' then d.cantidad else -d.cantidad end end), 0)::bigint
  from movimientos m
  join movimiento_detalles d on d.movimiento_id = m.id
  where m.contrato_id = p_contrato_id
    and (p_excluir is null or m.id <> p_excluir);
$$;

create function public._soles(p_centimos bigint) returns text
language sql immutable as $$
  select 'S/ ' || to_char(p_centimos / 100.0, 'FM999,999,990.00');
$$;

-- Valida los conceptos recibidos y los devuelve normalizados.
-- Formato: [{"concepto":"deuda_dinero","monto":1250}, {"concepto":"entrega_balon","balon":"10","cantidad":2}]
create function public._normalizar_detalles(p jsonb, out detalles jsonb, out motivo text)
language plpgsql immutable as $$
declare
  d jsonb;
  c text;
  n bigint;
begin
  detalles := '[]'::jsonb;
  if p is null or jsonb_typeof(p) <> 'array' or jsonb_array_length(p) = 0 then
    motivo := 'Agrega al menos un concepto al movimiento.';
    return;
  end if;
  if jsonb_array_length(p) > 20 then
    motivo := 'El movimiento tiene demasiados conceptos.';
    return;
  end if;
  for d in select value from jsonb_array_elements(p) loop
    c := d ->> 'concepto';
    if c in ('deuda_dinero', 'pago_dinero') then
      if coalesce(d ->> 'monto', '') !~ '^[0-9]{1,12}$' then
        motivo := 'Importe no válido.'; return;
      end if;
      n := (d ->> 'monto')::bigint;
      if n <= 0 then motivo := 'El importe debe ser mayor que cero.'; return; end if;
      if n > 100000000 then motivo := 'El importe es demasiado alto.'; return; end if;
      detalles := detalles || jsonb_build_array(jsonb_build_object('concepto', c, 'monto', n));
    elsif c in ('deuda_balon', 'entrega_balon') then
      if coalesce(d ->> 'balon', '') not in ('5', '10', '45') then
        motivo := 'Selecciona el tipo de balón.'; return;
      end if;
      if coalesce(d ->> 'cantidad', '') !~ '^[0-9]{1,4}$' or (d ->> 'cantidad')::int not between 1 and 999 then
        motivo := 'La cantidad de balones debe ser un número entero entre 1 y 999.'; return;
      end if;
      detalles := detalles || jsonb_build_array(
        jsonb_build_object('concepto', c, 'balon', d ->> 'balon', 'cantidad', (d ->> 'cantidad')::int));
    else
      motivo := 'Concepto no válido.'; return;
    end if;
  end loop;
end;
$$;

-- Ningún saldo puede quedar negativo (equivale a checkLimits de domain.js).
create function public._comprobar_limites(
  p_dinero bigint, p_b5 bigint, p_b10 bigint, p_b45 bigint, p_detalles jsonb,
  out motivo text, out saldara boolean)
language plpgsql immutable as $$
declare
  disponible bigint[] := array[p_dinero, p_b5, p_b10, p_b45];
  salida     bigint[] := array[0, 0, 0, 0];
  etiqueta   text[]   := array['dinero', '5', '10', '45'];
  d jsonb;
  i int;
  v bigint;
begin
  for d in select value from jsonb_array_elements(p_detalles) loop
    if d ->> 'concepto' in ('deuda_dinero', 'pago_dinero') then
      i := 1; v := (d ->> 'monto')::bigint;
    else
      i := array_position(etiqueta, d ->> 'balon'); v := (d ->> 'cantidad')::bigint;
    end if;
    if d ->> 'concepto' in ('deuda_dinero', 'deuda_balon') then
      disponible[i] := disponible[i] + v;
    else
      salida[i] := salida[i] + v;
    end if;
  end loop;

  if salida[1] > disponible[1] then
    motivo := format('El pago (%s) supera la deuda de dinero (%s).', _soles(salida[1]), _soles(disponible[1]));
    return;
  end if;
  for i in 2..4 loop
    if salida[i] > disponible[i] then
      motivo := format('La entrega de balones de %s kg (%s) supera los pendientes (%s).', etiqueta[i], salida[i], disponible[i]);
      return;
    end if;
  end loop;
  saldara := disponible = salida;
end;
$$;

-- Texto legible de unos conceptos (para la auditoría).
create function public._describir_detalles(p jsonb) returns text
language sql immutable as $$
  select coalesce(string_agg(
    case e ->> 'concepto'
      when 'deuda_dinero'  then 'Debe efectivo '     || _soles((e ->> 'monto')::bigint)
      when 'pago_dinero'   then 'Pago efectivo '     || _soles((e ->> 'monto')::bigint)
      when 'deuda_balon'   then 'Debe balon(es) '    || (e ->> 'cantidad') || ' × ' || (e ->> 'balon') || ' kg'
      when 'entrega_balon' then 'Entrega balon(es) ' || (e ->> 'cantidad') || ' × ' || (e ->> 'balon') || ' kg'
    end, ', ' order by o), '')
  from jsonb_array_elements(p) with ordinality as t(e, o);
$$;

create function public._detalles_de(p_movimiento_id uuid) returns jsonb
language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    'concepto', concepto, 'monto', monto, 'balon', balon, 'cantidad', cantidad)) order by orden), '[]'::jsonb)
  from movimiento_detalles where movimiento_id = p_movimiento_id;
$$;

create function public._plural(n int, uno text, varios text) returns text
language sql immutable as $$
  select n || ' ' || case when n = 1 then uno else varios end;
$$;

create function public._auditar(
  p_perfil public.perfiles, p_tipo text, p_accion text, p_descripcion text,
  p_cliente_id uuid default null, p_fecha timestamptz default now(), p_datos jsonb default null)
returns void
language sql set search_path = public as $$
  insert into auditoria (fecha, tipo, accion, descripcion, usuario_id, usuario_nombre, usuario, cliente_id, datos)
  values (p_fecha, p_tipo, p_accion, coalesce(p_descripcion, ''),
          (p_perfil).id, coalesce((p_perfil).nombre, 'Sistema'), coalesce((p_perfil).usuario, ''),
          p_cliente_id, p_datos);
$$;

create function public._rechazar(
  p_tipo text, p_operacion_id uuid, p_cliente_id uuid, p_datos jsonb, p_motivo text, p_fecha timestamptz)
returns jsonb
language plpgsql set search_path = public as $$
declare
  v_nombre text;
begin
  select nombre into v_nombre from perfiles where id = auth.uid();
  insert into rechazos_sync (operacion_id, tipo, cliente_id, datos, motivo, usuario_id, usuario_nombre, fecha_dispositivo)
  values (p_operacion_id, p_tipo, p_cliente_id, p_datos, p_motivo, auth.uid(), coalesce(v_nombre, ''), p_fecha);
  return jsonb_build_object('estado', 'rechazado', 'motivo', p_motivo);
end;
$$;

-- Fecha enviada por el dispositivo: nunca en el futuro (tolera 5 min de desfase).
create function public._fecha_operacion(p timestamptz) returns timestamptz
language sql stable as $$
  select case when p is null or p > now() + interval '5 minutes' then now() else least(p, now()) end;
$$;

-- ======================= Alta automática de perfiles =======================

-- Todo usuario nuevo entra como trabajador; el rol nunca se toma de los
-- metadatos (el propio usuario podría escribirlos). Un admin lo cambia
-- después con cambiar_rol().
create function public._crear_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_usuario text := lower(regexp_replace(
    coalesce(new.raw_user_meta_data ->> 'usuario', split_part(new.email, '@', 1), ''), '[^a-zA-Z0-9._-]', '', 'g'));
begin
  if char_length(v_usuario) < 3 then v_usuario := 'usuario'; end if;
  v_usuario := left(v_usuario, 22);
  if exists (select 1 from perfiles where usuario = v_usuario) then
    v_usuario := v_usuario || '-' || left(replace(new.id::text, '-', ''), 6);
  end if;
  insert into perfiles (id, usuario, nombre)
  values (new.id, v_usuario, coalesce(nullif(trim(new.raw_user_meta_data ->> 'nombre'), ''), v_usuario));
  return new;
end;
$$;

create trigger crear_perfil_al_registrar
  after insert on auth.users
  for each row execute function public._crear_perfil();

-- ======================= Operaciones de la cola sin conexión =======================

/*
 * Registra un movimiento en la deuda activa del cliente; si no hay, abre una nueva.
 * Si los saldos quedan en cero, la deuda se salda automáticamente.
 * Idempotente por p_id: reenviar el mismo movimiento no lo duplica.
 * Devuelve {estado: 'registrado' | 'duplicado' | 'rechazado', ...}.
 */
create function public.registrar_movimiento(
  p_id uuid,
  p_cliente_id uuid,
  p_detalles jsonb,
  p_notas text default '',
  p_fecha timestamptz default null,
  p_contrato_id uuid default null)  -- id propuesto para la deuda nueva (el que usó el dispositivo)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_perfil    perfiles;
  v_cliente   clientes;
  v_contrato  contratos;
  v_detalles  jsonb;
  v_motivo    text;
  v_saldara   boolean;
  v_nueva     boolean := false;
  v_fecha     timestamptz := _fecha_operacion(p_fecha);
  v_notas     text := trim(coalesce(p_notas, ''));
  s           record;
begin
  if auth.uid() is null then raise exception 'Sesión no válida.' using errcode = '28000'; end if;
  if p_id is null then raise exception 'Falta el identificador del movimiento.'; end if;

  if exists (select 1 from movimientos where id = p_id) then
    return jsonb_build_object('estado', 'duplicado');
  end if;
  select motivo into v_motivo from rechazos_sync where operacion_id = p_id;
  if found then
    return jsonb_build_object('estado', 'rechazado', 'motivo', v_motivo);
  end if;

  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then
    v_motivo := 'El usuario está desactivado.';
  else
    -- Bloquea al cliente para que dos sincronizaciones simultáneas no se crucen.
    select * into v_cliente from clientes where id = p_cliente_id for update;
    if not found then
      v_motivo := 'El cliente no existe.';
    elsif v_cliente.estado <> 'activo' then
      v_motivo := 'El cliente está desactivado. Reactívalo para registrar movimientos.';
    elsif char_length(v_notas) > 300 then
      v_motivo := 'Las observaciones no pueden superar 300 caracteres.';
    else
      select n.detalles, n.motivo into v_detalles, v_motivo from _normalizar_detalles(p_detalles) n;
    end if;
  end if;

  if v_motivo is null then
    select * into v_contrato from contratos where cliente_id = p_cliente_id and estado = 'activo';
    if not found then
      if not exists (select 1 from jsonb_array_elements(v_detalles) e
                     where e ->> 'concepto' in ('deuda_dinero', 'deuda_balon')) then
        v_motivo := 'El cliente no tiene una deuda activa. Solo puedes registrar pagos o entregas cuando existe una deuda.';
      else
        select l.motivo, l.saldara into v_motivo, v_saldara from _comprobar_limites(0, 0, 0, 0, v_detalles) l;
        v_nueva := true;
      end if;
    else
      select * into s from saldo_contrato(v_contrato.id);
      select l.motivo, l.saldara into v_motivo, v_saldara
        from _comprobar_limites(s.dinero, s.b5, s.b10, s.b45, v_detalles) l;
    end if;
  end if;

  if v_motivo is not null then
    return _rechazar('movimiento', p_id, p_cliente_id,
      jsonb_build_object('detalles', p_detalles, 'notas', p_notas, 'contrato_id', p_contrato_id),
      v_motivo, p_fecha);
  end if;

  if v_nueva then
    insert into contratos (id, cliente_id, creado_en, creado_por)
    values (case when p_contrato_id is null or exists (select 1 from contratos where id = p_contrato_id)
                 then gen_random_uuid() else p_contrato_id end,
            p_cliente_id, v_fecha, v_perfil.id)
    returning * into v_contrato;
    perform _auditar(v_perfil, 'contrato', 'Deuda abierta', v_contrato.codigo || ' · ' || v_cliente.nombre, p_cliente_id, v_fecha);
  end if;

  insert into movimientos (id, contrato_id, cliente_id, fecha, responsable_id, responsable_nombre, notas)
  values (p_id, v_contrato.id, p_cliente_id, v_fecha, v_perfil.id, v_perfil.nombre, v_notas);

  insert into movimiento_detalles (movimiento_id, orden, concepto, monto, balon, cantidad)
  select p_id, o, e ->> 'concepto', (e ->> 'monto')::bigint, e ->> 'balon', (e ->> 'cantidad')::int
  from jsonb_array_elements(v_detalles) with ordinality as t(e, o);

  perform _auditar(v_perfil, 'movimiento', 'Movimiento registrado',
    v_contrato.codigo || ' · ' || v_cliente.nombre || ' · ' || _plural(jsonb_array_length(v_detalles), 'concepto', 'conceptos'),
    p_cliente_id, v_fecha, jsonb_build_object('movimiento_id', p_id, 'detalles', v_detalles));

  if v_saldara then
    update contratos set estado = 'cancelado', cancelado_en = v_fecha, cancelado_por = v_perfil.id
    where id = v_contrato.id;
    perform _auditar(v_perfil, 'contrato', 'Deuda saldada automáticamente',
      v_contrato.codigo || ' · ' || v_cliente.nombre || ' · saldos en cero', p_cliente_id, v_fecha);
  end if;

  return jsonb_build_object('estado', 'registrado', 'contrato_id', v_contrato.id, 'codigo', v_contrato.codigo,
                            'deuda_nueva', v_nueva, 'saldada', coalesce(v_saldara, false));
end;
$$;

/*
 * Registra o edita un cliente (p_id lo genera el dispositivo).
 * Si el documento ya pertenece a otro cliente (dos trabajadores lo
 * registraron sin conexión), el cliente se guarda sin documento y queda
 * un aviso en rechazos_sync, para no perder los movimientos que dependen de él.
 */
create function public.guardar_cliente(
  p_id uuid,
  p_nombre text,
  p_tipo_doc text default '',
  p_num_doc text default '',
  p_telefono text default '',
  p_direccion text default '',
  p_fecha timestamptz default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_perfil    perfiles;
  v_actual    clientes;
  v_nombre    text := upper(regexp_replace(trim(coalesce(p_nombre, '')), '\s+', ' ', 'g'));
  v_tipo      text := coalesce(p_tipo_doc, '');
  v_doc       text := upper(regexp_replace(coalesce(p_num_doc, ''), '\s', '', 'g'));
  v_tel       text := trim(coalesce(p_telefono, ''));
  v_dir       text := trim(coalesce(p_direccion, ''));
  v_fecha     timestamptz := _fecha_operacion(p_fecha);
  v_motivo    text;
  v_duplicado clientes;
  v_aviso     text;
  v_datos     jsonb := jsonb_build_object('nombre', p_nombre, 'tipo_doc', p_tipo_doc, 'num_doc', p_num_doc,
                                          'telefono', p_telefono, 'direccion', p_direccion);
begin
  if auth.uid() is null then raise exception 'Sesión no válida.' using errcode = '28000'; end if;
  if p_id is null then raise exception 'Falta el identificador del cliente.'; end if;
  if v_tipo = '' then v_doc := ''; end if;

  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then v_motivo := 'El usuario está desactivado.';
  elsif char_length(v_nombre) < 3 then v_motivo := 'El nombre debe tener al menos 3 caracteres.';
  elsif char_length(v_nombre) > 120 then v_motivo := 'El nombre es demasiado largo.';
  elsif v_tipo not in ('', 'DNI', 'RUC', 'CE', 'PAS') then v_motivo := 'Tipo de documento no válido.';
  elsif v_doc <> '' and not (
         (v_tipo = 'DNI' and v_doc ~ '^[0-9]{8}$') or (v_tipo = 'RUC' and v_doc ~ '^[0-9]{11}$')
      or (v_tipo = 'CE' and v_doc ~ '^[A-Z0-9]{8,12}$') or (v_tipo = 'PAS' and v_doc ~ '^[A-Z0-9]{6,12}$')) then
    v_motivo := 'Número de documento no válido para ' || v_tipo || '.';
  elsif v_tel <> '' and not (v_tel ~ '^[+0-9][0-9 -]*$'
        and char_length(regexp_replace(v_tel, '[^0-9]', '', 'g')) between 6 and 15) then
    v_motivo := 'Ingresa un teléfono válido (6 a 15 dígitos).';
  elsif char_length(v_dir) > 160 then v_motivo := 'La dirección es demasiado larga.';
  end if;

  if v_motivo is not null then
    return _rechazar('cliente', null, p_id, v_datos, v_motivo, p_fecha);
  end if;

  select * into v_actual from clientes where id = p_id for update;

  if v_doc <> '' then
    select * into v_duplicado from clientes where tipo_doc = v_tipo and num_doc = v_doc and id <> p_id;
    if found then
      v_aviso := 'El documento ' || v_tipo || ' ' || v_doc || ' ya pertenece a ' || v_duplicado.nombre
                 || '. El cliente se guardó sin documento.';
      perform _rechazar('cliente', null, p_id, v_datos, v_aviso, p_fecha);
      v_doc := '';
    end if;
  end if;

  if v_actual.id is null then
    insert into clientes (id, nombre, tipo_doc, num_doc, telefono, direccion, creado_en, creado_por, actualizado_en)
    values (p_id, v_nombre, v_tipo, v_doc, v_tel, v_dir, v_fecha, v_perfil.id, v_fecha);
    perform _auditar(v_perfil, 'cliente', 'Cliente registrado', v_nombre, p_id, v_fecha);
    return jsonb_build_object('estado', 'registrado', 'aviso', v_aviso);
  end if;

  if (v_actual.nombre, v_actual.tipo_doc, v_actual.num_doc, v_actual.telefono, v_actual.direccion)
     = (v_nombre, v_tipo, v_doc, v_tel, v_dir) then
    return jsonb_build_object('estado', 'sin_cambios', 'aviso', v_aviso);  -- p. ej. un reenvío de la cola
  end if;

  update clientes set nombre = v_nombre, tipo_doc = v_tipo, num_doc = v_doc, telefono = v_tel,
                      direccion = v_dir, actualizado_en = now()
  where id = p_id;
  perform _auditar(v_perfil, 'cliente', 'Cliente editado', v_nombre, p_id, v_fecha);
  return jsonb_build_object('estado', 'actualizado', 'aviso', v_aviso);
end;
$$;

-- Activa o desactiva un cliente (solo sin deuda pendiente). Los clientes nunca se eliminan.
create function public.cambiar_estado_cliente(p_cliente_id uuid, p_estado text, p_fecha timestamptz default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_perfil   perfiles;
  v_cliente  clientes;
  v_motivo   text;
  v_fecha    timestamptz := _fecha_operacion(p_fecha);
  s          record;
begin
  if auth.uid() is null then raise exception 'Sesión no válida.' using errcode = '28000'; end if;

  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then
    v_motivo := 'El usuario está desactivado.';
  elsif p_estado not in ('activo', 'inactivo') then
    v_motivo := 'Estado no válido.';
  else
    select * into v_cliente from clientes where id = p_cliente_id for update;
    if not found then
      v_motivo := 'El cliente no existe.';
    elsif v_cliente.estado = p_estado then
      return jsonb_build_object('estado', 'sin_cambios');
    elsif p_estado = 'inactivo' then
      select sc.* into s from contratos c cross join lateral saldo_contrato(c.id) sc
      where c.cliente_id = p_cliente_id and c.estado = 'activo';
      if found and (s.dinero <> 0 or s.b5 <> 0 or s.b10 <> 0 or s.b45 <> 0) then
        v_motivo := 'No se puede desactivar un cliente con deuda pendiente. Registra los pagos y entregas primero.';
      end if;
    end if;
  end if;

  if v_motivo is not null then
    return _rechazar('estado_cliente', null, p_cliente_id, jsonb_build_object('estado', p_estado), v_motivo, p_fecha);
  end if;

  update clientes set estado = p_estado, actualizado_en = now() where id = p_cliente_id;
  perform _auditar(v_perfil, 'cliente',
    case p_estado when 'activo' then 'Cliente reactivado' else 'Cliente desactivado' end,
    v_cliente.nombre, p_cliente_id, v_fecha);
  return jsonb_build_object('estado', 'actualizado');
end;
$$;

-- ======================= Operaciones solo con conexión =======================

/*
 * Modifica el último movimiento del cliente (en cualquiera de sus deudas).
 * Conserva fecha y responsable. Puede saldar la deuda activa o reabrir
 * una saldada. Solo queda registrado en la auditoría (antes / ahora).
 */
create function public.editar_ultimo_movimiento(p_movimiento_id uuid, p_detalles jsonb, p_notas text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_perfil    perfiles;
  v_mov       movimientos;
  v_cliente   clientes;
  v_contrato  contratos;
  v_ultimo    uuid;
  v_otro      text;
  v_detalles  jsonb;
  v_antes     jsonb;
  v_motivo    text;
  v_saldara   boolean;
  v_reabre    boolean;
  v_salda     boolean;
  v_notas     text := trim(coalesce(p_notas, ''));
  v_desc_antes text;
  v_desc_ahora text;
  s           record;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then raise exception 'Usuario no autorizado.' using errcode = '42501'; end if;

  select * into v_mov from movimientos where id = p_movimiento_id;
  if not found then raise exception 'El movimiento no existe.'; end if;

  select * into v_cliente from clientes where id = v_mov.cliente_id for update;
  if v_cliente.estado <> 'activo' then
    raise exception 'El cliente está desactivado. Reactívalo para modificar movimientos.';
  end if;

  select id into v_ultimo from movimientos where cliente_id = v_mov.cliente_id
  order by fecha desc, registrado_en desc limit 1;
  if v_ultimo <> p_movimiento_id then
    raise exception 'Solo se puede modificar el último movimiento del cliente.';
  end if;

  if char_length(v_notas) > 300 then raise exception 'Las observaciones no pueden superar 300 caracteres.'; end if;
  select n.detalles, n.motivo into v_detalles, v_motivo from _normalizar_detalles(p_detalles) n;
  if v_motivo is not null then raise exception '%', v_motivo; end if;

  select * into v_contrato from contratos where id = v_mov.contrato_id for update;
  select * into s from saldo_contrato(v_contrato.id, p_movimiento_id);
  select l.motivo, l.saldara into v_motivo, v_saldara from _comprobar_limites(s.dinero, s.b5, s.b10, s.b45, v_detalles) l;
  if v_motivo is not null then raise exception '%', v_motivo; end if;

  v_reabre := v_contrato.estado <> 'activo' and not v_saldara;
  v_salda  := v_contrato.estado = 'activo' and v_saldara;
  if v_reabre then
    select codigo into v_otro from contratos
    where cliente_id = v_cliente.id and estado = 'activo' and id <> v_contrato.id;
    if found then
      raise exception 'El cliente ya tiene la deuda activa %; solo puede haber una deuda activa a la vez.', v_otro;
    end if;
  end if;

  v_antes := _detalles_de(p_movimiento_id);
  v_desc_antes := _describir_detalles(v_antes) || case when v_mov.notas <> '' then ' («' || v_mov.notas || '»)' else '' end;
  v_desc_ahora := _describir_detalles(v_detalles) || case when v_notas <> '' then ' («' || v_notas || '»)' else '' end;

  delete from movimiento_detalles where movimiento_id = p_movimiento_id;
  insert into movimiento_detalles (movimiento_id, orden, concepto, monto, balon, cantidad)
  select p_movimiento_id, o, e ->> 'concepto', (e ->> 'monto')::bigint, e ->> 'balon', (e ->> 'cantidad')::int
  from jsonb_array_elements(v_detalles) with ordinality as t(e, o);
  update movimientos set notas = v_notas where id = p_movimiento_id;

  perform _auditar(v_perfil, 'movimiento', 'Movimiento modificado',
    v_contrato.codigo || ' · ' || v_cliente.nombre || ' · antes: ' || v_desc_antes || ' · ahora: ' || v_desc_ahora,
    v_cliente.id, now(),
    jsonb_build_object('movimiento_id', p_movimiento_id,
                       'antes', jsonb_build_object('detalles', v_antes, 'notas', v_mov.notas),
                       'ahora', jsonb_build_object('detalles', v_detalles, 'notas', v_notas)));

  if v_reabre then
    update contratos set estado = 'activo', cancelado_en = null, cancelado_por = null,
                         reabierto_en = now(), reabierto_por = v_perfil.id
    where id = v_contrato.id;
    perform _auditar(v_perfil, 'contrato', 'Deuda reabierta',
      v_contrato.codigo || ' · ' || v_cliente.nombre || ' · por modificación del último movimiento', v_cliente.id);
  elsif v_salda then
    update contratos set estado = 'cancelado', cancelado_en = now(), cancelado_por = v_perfil.id
    where id = v_contrato.id;
    perform _auditar(v_perfil, 'contrato', 'Deuda saldada automáticamente',
      v_contrato.codigo || ' · ' || v_cliente.nombre || ' · saldos en cero', v_cliente.id);
  end if;

  return jsonb_build_object('estado', 'actualizado', 'reabierta', v_reabre, 'saldada', v_salda);
end;
$$;

-- Inicio / cierre de sesión (la app la llama tras signIn y antes de signOut).
create function public.registrar_sesion(p_accion text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_perfil perfiles;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then raise exception 'Usuario no autorizado.' using errcode = '42501'; end if;
  if p_accion not in ('inicio', 'cierre') then raise exception 'Acción no válida.'; end if;
  perform _auditar(v_perfil, 'sesion',
    case p_accion when 'inicio' then 'Inicio de sesión' else 'Cierre de sesión' end, '@' || v_perfil.usuario);
end;
$$;

-- Un administrador marca como revisada una operación rechazada.
create function public.resolver_rechazo(p_id uuid, p_nota text default '') returns void
language plpgsql security definer set search_path = public as $$
declare
  v_perfil  perfiles;
  v_rechazo rechazos_sync;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo and rol = 'admin';
  if not found then raise exception 'Solo un administrador puede resolver rechazos.' using errcode = '42501'; end if;
  update rechazos_sync set resuelto_en = now(), resuelto_por = v_perfil.id, nota_resolucion = trim(coalesce(p_nota, ''))
  where id = p_id and resuelto_en is null
  returning * into v_rechazo;
  if not found then raise exception 'El rechazo no existe o ya fue resuelto.'; end if;
  perform _auditar(v_perfil, 'sincronizacion', 'Rechazo resuelto',
    v_rechazo.motivo || coalesce(' · ' || nullif(trim(p_nota), ''), ''), v_rechazo.cliente_id);
end;
$$;

create function public.cambiar_rol(p_usuario_id uuid, p_rol text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_perfil  perfiles;
  v_destino perfiles;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo and rol = 'admin';
  if not found then raise exception 'Solo un administrador puede cambiar roles.' using errcode = '42501'; end if;
  if p_usuario_id = v_perfil.id then raise exception 'No puedes cambiar tu propio rol.'; end if;
  if p_rol not in ('admin', 'trabajador') then raise exception 'Rol no válido.'; end if;
  update perfiles set rol = p_rol where id = p_usuario_id returning * into v_destino;
  if not found then raise exception 'El usuario no existe.'; end if;
  perform _auditar(v_perfil, 'usuario', 'Rol cambiado', '@' || v_destino.usuario || ' · ' || p_rol);
end;
$$;

create function public.cambiar_estado_usuario(p_usuario_id uuid, p_activo boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_perfil  perfiles;
  v_destino perfiles;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo and rol = 'admin';
  if not found then raise exception 'Solo un administrador puede activar o desactivar usuarios.' using errcode = '42501'; end if;
  if p_usuario_id = v_perfil.id then raise exception 'No puedes desactivarte a ti mismo.'; end if;
  update perfiles set activo = p_activo where id = p_usuario_id returning * into v_destino;
  if not found then raise exception 'El usuario no existe.'; end if;
  perform _auditar(v_perfil, 'usuario', case when p_activo then 'Usuario activado' else 'Usuario desactivado' end,
    '@' || v_destino.usuario);
end;
$$;

-- ======================= Vista de saldos (panel web) =======================

create view public.saldos_contratos with (security_invoker = true) as
select c.id as contrato_id, c.cliente_id, c.codigo, c.estado, s.dinero, s.b5, s.b10, s.b45,
       (select max(m.fecha) from movimientos m where m.contrato_id = c.id) as ultimo_movimiento
from contratos c
cross join lateral saldo_contrato(c.id) s;

-- ======================= Permisos y RLS =======================

alter table public.perfiles            enable row level security;
alter table public.clientes            enable row level security;
alter table public.contratos           enable row level security;
alter table public.movimientos         enable row level security;
alter table public.movimiento_detalles enable row level security;
alter table public.auditoria           enable row level security;
alter table public.rechazos_sync       enable row level security;

-- La app solo lee tablas; escribe a través de las funciones.
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
grant select on public.perfiles, public.clientes, public.contratos, public.movimientos,
                public.movimiento_detalles, public.auditoria, public.rechazos_sync,
                public.saldos_contratos
  to authenticated;

create policy perfiles_lectura on public.perfiles for select to authenticated
  using (id = auth.uid() or public.es_admin());
create policy clientes_lectura on public.clientes for select to authenticated
  using (public.es_usuario_activo());
create policy contratos_lectura on public.contratos for select to authenticated
  using (public.es_usuario_activo());
create policy movimientos_lectura on public.movimientos for select to authenticated
  using (public.es_usuario_activo());
create policy detalles_lectura on public.movimiento_detalles for select to authenticated
  using (public.es_usuario_activo());
-- Los trabajadores no ven la auditoría.
create policy auditoria_lectura on public.auditoria for select to authenticated
  using (public.es_admin());
-- Cada trabajador ve sus propios rechazos; el administrador, todos.
create policy rechazos_lectura on public.rechazos_sync for select to authenticated
  using (public.es_admin() or usuario_id = auth.uid());

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.es_usuario_activo(),
  public.es_admin(),
  public.saldo_contrato(uuid, uuid),
  public.registrar_movimiento(uuid, uuid, jsonb, text, timestamptz, uuid),
  public.guardar_cliente(uuid, text, text, text, text, text, timestamptz),
  public.cambiar_estado_cliente(uuid, text, timestamptz),
  public.editar_ultimo_movimiento(uuid, jsonb, text),
  public.registrar_sesion(text),
  public.resolver_rechazo(uuid, text),
  public.cambiar_rol(uuid, text),
  public.cambiar_estado_usuario(uuid, boolean)
  to authenticated;

-- ======================= Replicación para PowerSync =======================
-- La auditoría no se replica: los administradores la consultan con conexión.

create publication powersync for table
  public.clientes, public.contratos, public.movimientos, public.movimiento_detalles, public.rechazos_sync;
