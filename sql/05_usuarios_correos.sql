-- Script 5: correos de los usuarios (el login acepta usuario o correo). Cambie los correos por los reales.
USE cobranza_puebla;

ALTER TABLE usuarios ADD UNIQUE KEY uq_usuarios_correo (correo);

UPDATE usuarios SET correo = 'jefe@puebla.gob.mx'     WHERE id = 2;
UPDATE usuarios SET correo = 'operador@puebla.gob.mx' WHERE id = 3;
UPDATE usuarios SET correo = 'cajero@puebla.gob.mx'   WHERE id = 4;

-- Crear un usuario nuevo copiando la contraseña del cajero (Cajero2026!). rol_id: 2 jefe, 3 operador, 4 cajero
-- INSERT INTO usuarios (usuario, nombre_completo, correo, password_hash, rol_id)
-- SELECT 'maria', 'María Pérez López', 'maria@puebla.gob.mx', password_hash, 4 FROM usuarios WHERE usuario = 'cajero';

-- Desbloquear cuentas tras intentos fallidos
-- UPDATE usuarios SET intentos_fallidos = 0, bloqueado_hasta = NULL WHERE id > 0;
