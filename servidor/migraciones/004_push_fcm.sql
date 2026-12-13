-- Notificaciones push con Firebase Cloud Messaging.
-- Cada sesión guarda el token FCM de su celular; cada notificación nueva avisa al
-- repartidor (pg_notify, que solo llega al confirmarse la transacción) y queda
-- marcada con push_en cuando se intentó enviar.
alter table sesiones add column fcm_token text;
create index sesiones_fcm on sesiones (fcm_token) where fcm_token is not null;

alter table notificaciones add column push_en timestamptz;
-- Las que ya existían no se envían.
update notificaciones set push_en = now();

create function notificaciones_push() returns trigger language plpgsql as $$
begin
  perform pg_notify('glp_push', new.id::text);
  return new;
end $$;

create trigger notificaciones_push after insert on notificaciones
  for each row execute function notificaciones_push();
