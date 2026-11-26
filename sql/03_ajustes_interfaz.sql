-- Script 3: ajustes para conectar la interfaz y usuario de la aplicación
-- Ejecutar UNA vez, después de los scripts 01 y 02 (si vuelve a correr el 02, corra este otra vez).
USE cobranza_puebla;

-- Segmentos de envío que ofrece la interfaz
ALTER TABLE campanas_envio MODIFY segmento ENUM('VENCIDOS','CRITICA_60','ALERTA','PREVENTIVO','MANUAL') NOT NULL;

-- Plantillas que ya traía la interfaz
INSERT INTO plantillas_correo (nombre, asunto, cuerpo, activa, creada_por) VALUES
  ('Aviso Oficial de Requerimiento de Pago', 'URGENTE: Requerimiento Oficial de Pago de Contribución Municipal - Puebla', 'Estimado(a) {nombre},

Por medio de la presente, la Tesorería del Ayuntamiento de Puebla le notifica que mantiene un saldo adeudado de {monto} con un retraso registrado de {dias_vencido}.

Le invitamos a realizar su pago utilizando su Línea de Captura Oficial {linea_captura} para evitar recargos adicionales.', 1, 2),
  ('Recordatorio Amigable de Vencimiento Próximo', 'Aviso Preventivo: Próximo Vencimiento de Contribución Municipal', 'Estimado(a) {nombre},

Le recordamos amablemente que su período de pago regular por un monto de {monto} está próximo a vencer. Su línea de captura asignada es {linea_captura}.

Agradecemos su compromiso con Puebla La Capital Imparable.', 1, 2),
  ('Invitación a Programa de Regularización y Descuentos', 'Oportunidad de Regularización: 50% de Descuento en Recargos', 'Estimado(a) {nombre},

Aproveche el Programa Municipal de Regularización. Registra un adeudo de {monto} ({dias_vencido} de retraso). Realice su pago con la línea de captura {linea_captura} y obtenga beneficios inmediatos.', 1, 2);

-- La interfaz ya da formato al monto ($ y MXN) y a los días: se quitan de las plantillas para que no salgan duplicados
UPDATE plantillas_correo
SET cuerpo = REPLACE(REPLACE(REPLACE(cuerpo, '${monto} MXN', '{monto}'), '${monto}', '{monto}'), '{dias_vencido} días', '{dias_vencido}')
WHERE id > 0;

-- Usuario con privilegios mínimos para PHP (RS-08). CAMBIE la contraseña y use la misma en .env
CREATE USER IF NOT EXISTS 'cobranza_app'@'localhost'  IDENTIFIED BY 'CambiaEstaClave_2026';
CREATE USER IF NOT EXISTS 'cobranza_app'@'127.0.0.1' IDENTIFIED BY 'CambiaEstaClave_2026';
GRANT SELECT, INSERT, UPDATE, EXECUTE ON cobranza_puebla.* TO 'cobranza_app'@'localhost';
GRANT SELECT, INSERT, UPDATE, EXECUTE ON cobranza_puebla.* TO 'cobranza_app'@'127.0.0.1';
-- Si al conectar sale "Access denied for user 'cobranza_app'@'NOMBRE-DE-SU-PC'", repita las 2 líneas CREATE USER y GRANT cambiando el host por ese nombre.
FLUSH PRIVILEGES;
