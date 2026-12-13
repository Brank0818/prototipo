-- =====================================================================
-- Un administrador puede eliminar clientes desactivados (sin deuda).
--
-- * Se borran el cliente, sus deudas, movimientos y detalles. La auditoría,
--   las operaciones recibidas y las notificaciones se conservan: pierden el
--   enlace al cliente (cliente_id queda en null) y su texto conserva el nombre.
-- * clientes_eliminados guarda una marca por cliente borrado con una versión
--   de cambios_seq, para que /sync avise a los dispositivos que lo quiten.
-- =====================================================================

drop trigger clientes_no_se_eliminan on clientes;
drop trigger contratos_no_se_eliminan on contratos;
drop trigger movimientos_no_se_eliminan on movimientos;

alter table auditoria
  drop constraint auditoria_cliente_id_fkey,
  add constraint auditoria_cliente_id_fkey foreign key (cliente_id) references clientes (id) on delete set null;

alter table notificaciones
  drop constraint notificaciones_cliente_id_fkey,
  add constraint notificaciones_cliente_id_fkey foreign key (cliente_id) references clientes (id) on delete set null;

create table clientes_eliminados (
  id             uuid primary key,
  version        bigint not null default nextval('cambios_seq'),
  eliminado_en   timestamptz not null default now(),
  eliminado_por  uuid references usuarios (id)
);

create index clientes_eliminados_version on clientes_eliminados (version);
