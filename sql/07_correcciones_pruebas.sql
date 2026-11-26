-- Script 7: correcciones derivadas de la fase de pruebas (BUG-02, 03, 04, 09, 10, 12)
-- Ejecutar UNA vez, después de los scripts 01 a 06.
USE cobranza_puebla;

-- BUG-03/04/09: envío por lotes con estados reales (PENDIENTE y SIMULADO) y registro del mensaje enviado
ALTER TABLE envios_correo MODIFY estado ENUM('PENDIENTE','ENVIADO','SIMULADO','FALLIDO','OMITIDO') NOT NULL;
ALTER TABLE campanas_envio
  ADD COLUMN asunto VARCHAR(200) NULL,
  ADD COLUMN cuerpo TEXT NULL,
  ADD COLUMN modo VARCHAR(10) NOT NULL DEFAULT 'SIMULADO',
  ADD COLUMN total_simulados INT UNSIGNED NOT NULL DEFAULT 0,
  ADD COLUMN estado ENUM('EN_PROCESO','COMPLETADA') NOT NULL DEFAULT 'COMPLETADA';
UPDATE campanas_envio SET estado = 'COMPLETADA' WHERE id > 0;

-- BUG-02: gestión de usuarios (módulo nuevo para el Jefe de Departamento)
INSERT INTO modulos (id, clave, nombre) VALUES (6, 'USUARIOS', 'Gestión de usuarios');
INSERT INTO rol_modulo (rol_id, modulo_id) VALUES (2, 6);

-- BUG-10: configuración segura por defecto (el acceso demo se eliminó del sistema)
ALTER TABLE usuarios ADD COLUMN debe_cambiar_password TINYINT(1) NOT NULL DEFAULT 0;
UPDATE usuarios SET debe_cambiar_password = 1 WHERE id > 0;   -- las contraseñas de ejemplo se cambian en el primer acceso

-- BUG-12: el umbral del grupo "crítica" ya no está escrito en el código; es un parámetro visible y configurable
INSERT INTO parametros_sistema (clave, valor, descripcion) VALUES
  ('UMBRAL_DIAS_CRITICA', '60', 'Días de atraso del grupo de envío "Morosidad crítica". Validar con el cliente junto con UMBRAL_DIAS_ALERTA (90).'),
  ('ENVIO_LOTE', '25', 'Correos que se procesan por petición en el envío masivo (evita el tiempo de espera).')
ON DUPLICATE KEY UPDATE clave = clave;
