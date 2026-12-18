-- La acción «Deuda saldada automáticamente» pasa a llamarse «Deuda saldada»:
-- los registros ya guardados se renombran para que la auditoría se lea igual.
update auditoria set accion = 'Deuda saldada' where accion = 'Deuda saldada automáticamente';
