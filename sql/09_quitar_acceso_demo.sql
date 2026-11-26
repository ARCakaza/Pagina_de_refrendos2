-- Script 9: elimina por completo el acceso demo.
-- SOLO para bases de datos que ya se instalaron con los scripts anteriores a este cambio.
-- En una instalación nueva (scripts 01 a 07 de esta versión) NO hace falta ejecutarlo.
-- Ejecutar UNA vez, como administrador (root) en MySQL Workbench.
USE cobranza_puebla;

-- 1) El usuario demo deja de poder entrar y se conserva su historial en la bitácora sin dueño
UPDATE usuarios SET activo = 0 WHERE usuario = 'demo';
UPDATE bitacora SET usuario_id = NULL WHERE usuario_id IN (SELECT id FROM usuarios WHERE usuario = 'demo');

-- 2) Se borra el usuario demo (si registró pagos, recibos o campañas se conserva desactivado para no perder ese historial)
DELETE FROM usuarios
WHERE usuario = 'demo'
  AND NOT EXISTS (SELECT 1 FROM pagos p WHERE p.usuario_id = usuarios.id)
  AND NOT EXISTS (SELECT 1 FROM recibos r WHERE r.emitido_por = usuarios.id OR r.cancelado_por = usuarios.id)
  AND NOT EXISTS (SELECT 1 FROM campanas_envio c WHERE c.usuario_id = usuarios.id)
  AND NOT EXISTS (SELECT 1 FROM plantillas_correo t WHERE t.creada_por = usuarios.id);

-- 3) Rol DEMO, sus permisos y el parámetro que lo habilitaba
DELETE FROM rol_modulo WHERE rol_id IN (SELECT id FROM roles WHERE clave = 'DEMO');
DELETE FROM roles WHERE clave = 'DEMO' AND NOT EXISTS (SELECT 1 FROM usuarios WHERE rol_id = roles.id);
DELETE FROM parametros_sistema WHERE clave = 'ACCESO_DEMO_HABILITADO';

-- 4) Columna es_demo (déjela al final: si ya no existe, MySQL avisa "Unknown column" y no pasa nada)
ALTER TABLE usuarios DROP COLUMN es_demo;
