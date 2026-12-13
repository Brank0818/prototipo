-- Eliminar usuarios desactivados (solo administradores).
-- La fila se conserva marcada con eliminado_en: sus movimientos, sesiones y la
-- auditoría la siguen referenciando (y guardan su nombre). Deja de aparecer en la
-- lista, no puede entrar y su nombre de usuario queda libre para uno nuevo.
alter table usuarios add column eliminado_en timestamptz;
alter table usuarios drop constraint usuarios_usuario_key;
create unique index usuarios_usuario_vigente on usuarios (usuario) where eliminado_en is null;
alter table usuarios add constraint usuarios_eliminado_inactivo check (eliminado_en is null or not activo);
