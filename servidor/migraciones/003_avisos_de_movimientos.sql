-- =====================================================================
-- * auditoria.datos: datos estructurados del registro (p. ej. los conceptos de
--   un movimiento), para mostrarlos en la app sin interpretar el texto.
-- * notificaciones de tipo 'movimiento': cada movimiento registrado se avisa a
--   los demás usuarios. notificaciones.datos lleva cliente, conceptos,
--   responsable y fecha: la app arma el texto con su hora local.
-- =====================================================================

alter table auditoria add column datos jsonb;

alter table notificaciones add column datos jsonb;

alter table notificaciones
  drop constraint notificaciones_tipo_check,
  add constraint notificaciones_tipo_check check (tipo in ('rechazo', 'aviso', 'deuda_antigua', 'usuario', 'sistema', 'movimiento'));
