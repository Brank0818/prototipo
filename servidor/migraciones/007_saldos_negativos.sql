-- =====================================================================
-- Los saldos pueden quedar negativos (el cliente pagó o devolvió de más:
-- saldo a favor). Se quita el disparador que lo impedía.
--
-- Además cualquier movimiento puede eliminarse (no solo con su deuda o su
-- cliente): no hace falta cambiar el esquema, el disparador que lo impedía
-- ya se quitó en 002.
-- =====================================================================

drop trigger detalles_sin_saldo_negativo on movimiento_detalles;
drop function verificar_saldo_contrato();
