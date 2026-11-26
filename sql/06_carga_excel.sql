-- Script 6: soporte para cargar el padrón desde Excel
-- Ejecutar UNA vez, después de los scripts 01 a 05.
-- Idea: cada Excel subido es una "carga". Solo se muestra la carga activa (la más reciente);
-- las anteriores se conservan (con sus pagos y recibos) y se pueden restaurar.
USE cobranza_puebla;

CREATE TABLE cargas (
  id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
  nombre_archivo VARCHAR(200) NOT NULL,
  usuario_id     INT UNSIGNED NOT NULL,
  fecha          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  filas_leidas   INT UNSIGNED NOT NULL DEFAULT 0,
  contribuyentes INT UNSIGNED NOT NULL DEFAULT 0,
  licencias      INT UNSIGNED NOT NULL DEFAULT 0,
  rechazadas     INT UNSIGNED NOT NULL DEFAULT 0,
  activa         TINYINT(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (id),
  CONSTRAINT fk_cargas_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios (id)
) ENGINE=InnoDB;

-- Los datos que ya tienes pasan a ser la carga 1
INSERT INTO cargas (id, nombre_archivo, usuario_id, filas_leidas, contribuyentes, licencias, activa)
SELECT 1, 'Datos iniciales de prueba', 1,
       (SELECT COUNT(*) FROM licencias), (SELECT COUNT(*) FROM contribuyentes), (SELECT COUNT(*) FROM licencias), 1;

ALTER TABLE contribuyentes ADD COLUMN activo TINYINT(1) NOT NULL DEFAULT 1, ADD COLUMN carga_id INT UNSIGNED NULL;
ALTER TABLE licencias      ADD COLUMN carga_id INT UNSIGNED NULL;
ALTER TABLE adeudos        ADD COLUMN carga_id INT UNSIGNED NULL;

UPDATE contribuyentes SET carga_id = 1 WHERE id > 0;
UPDATE licencias      SET carga_id = 1 WHERE id > 0;
UPDATE adeudos        SET carga_id = 1 WHERE id > 0;

ALTER TABLE contribuyentes MODIFY carga_id INT UNSIGNED NOT NULL, ADD KEY ix_contrib_activo (activo),
  ADD CONSTRAINT fk_contrib_carga FOREIGN KEY (carga_id) REFERENCES cargas (id);
ALTER TABLE licencias MODIFY carga_id INT UNSIGNED NOT NULL, ADD CONSTRAINT fk_lic_carga FOREIGN KEY (carga_id) REFERENCES cargas (id);
ALTER TABLE adeudos   MODIFY carga_id INT UNSIGNED NOT NULL, ADD CONSTRAINT fk_adeudos_carga FOREIGN KEY (carga_id) REFERENCES cargas (id);

-- Un mismo RFC, registro o folio puede aparecer en cargas distintas, pero no dos veces en la misma carga
ALTER TABLE contribuyentes DROP INDEX uq_contrib_rfc, ADD UNIQUE KEY uq_contrib_rfc (rfc, carga_id);
ALTER TABLE licencias DROP INDEX uq_lic_registro, DROP INDEX uq_lic_folio,
  ADD UNIQUE KEY uq_lic_registro (registro_municipal, carga_id), ADD UNIQUE KEY uq_lic_folio (folio_expediente, carga_id);

-- Módulo "Carga de Excel": jefe y operador
INSERT INTO modulos (id, clave, nombre) VALUES (5, 'CARGA', 'Carga de Excel');
INSERT INTO rol_modulo (rol_id, modulo_id) VALUES (2, 5), (3, 5);

-- El Excel no trae montos: estos valores se usan cuando el archivo no incluye las columnas MONTO ADEUDO y FECHA VENCIMIENTO
INSERT INTO parametros_sistema (clave, valor, descripcion) VALUES
  ('MONTO_REFRENDO_DEFAULT', '5000', 'Monto del adeudo por licencia cuando el Excel no trae la columna MONTO ADEUDO'),
  ('FECHA_VENCIMIENTO_DEFAULT', '2026-03-31', 'Fecha de vencimiento cuando el Excel no trae la columna FECHA VENCIMIENTO');

-- Vistas: solo muestran contribuyentes de la carga activa
CREATE OR REPLACE VIEW vw_kpi_dashboard AS
SELECT COUNT(*) AS total_contribuyentes,
       COALESCE(SUM(estatus_id = 1), 0) AS al_dia,
       COALESCE(SUM(estatus_id IN (2,3)), 0) AS con_pagos_vencidos,
       COALESCE(SUM(estatus_id = 3), 0) AS en_alerta
FROM contribuyentes WHERE activo = 1;

CREATE OR REPLACE VIEW vw_contribuyentes_listado AS
SELECT c.id, c.rfc, c.tipo_persona, c.nombre_razon_social, c.correo,
       c.estatus_id, e.nombre AS estatus,
       COALESCE(d.monto_adeudado, 0) AS monto_adeudado,
       d.dias_vencido,
       COALESCE(l.num_licencias, 0) AS num_licencias
FROM contribuyentes c
JOIN estatus_contribuyente e ON e.id = c.estatus_id
LEFT JOIN (
    SELECT contribuyente_id, SUM(saldo) AS monto_adeudado,
           MAX(GREATEST(DATEDIFF(CURDATE(), fecha_vencimiento), 0)) AS dias_vencido
    FROM adeudos WHERE estado = 'VIGENTE' GROUP BY contribuyente_id
) d ON d.contribuyente_id = c.id
LEFT JOIN (
    SELECT contribuyente_id, COUNT(*) AS num_licencias FROM licencias GROUP BY contribuyente_id
) l ON l.contribuyente_id = c.id
WHERE c.activo = 1;

CREATE OR REPLACE VIEW vw_historial_cobros AS
SELECT r.id AS recibo_id, r.folio, r.estado AS estado_recibo, r.fecha_emision,
       r.motivo_cancelacion, r.reimpresiones,
       c.id AS contribuyente_id, c.rfc, c.nombre_razon_social,
       cp.nombre AS concepto, a.linea_captura,
       fp.nombre AS forma_pago, p.monto,
       u.nombre_completo AS cajero
FROM recibos r
JOIN pagos p            ON p.id = r.pago_id
JOIN adeudos a          ON a.id = p.adeudo_id
JOIN conceptos_pago cp  ON cp.id = a.concepto_id
JOIN contribuyentes c   ON c.id = p.contribuyente_id
JOIN formas_pago fp     ON fp.id = p.forma_pago_id
JOIN usuarios u         ON u.id = r.emitido_por
WHERE c.activo = 1;

CREATE OR REPLACE VIEW vw_destinatarios_cobranza AS
SELECT c.id AS contribuyente_id, c.nombre_razon_social, c.correo,
       COALESCE(c.correo REGEXP '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+[.][A-Za-z]{2,}$', 0) AS correo_valido,
       c.estatus_id, e.clave AS estatus,
       d.monto_adeudado, d.dias_vencido, d.adeudo_id, d.linea_captura
FROM contribuyentes c
JOIN estatus_contribuyente e ON e.id = c.estatus_id
JOIN (
    SELECT a.contribuyente_id, SUM(a.saldo) AS monto_adeudado,
           MAX(GREATEST(DATEDIFF(CURDATE(), a.fecha_vencimiento), 0)) AS dias_vencido,
           (SELECT a2.id FROM adeudos a2 WHERE a2.contribuyente_id = a.contribuyente_id AND a2.estado = 'VIGENTE'
             ORDER BY a2.fecha_vencimiento, a2.id LIMIT 1) AS adeudo_id,
           (SELECT a3.linea_captura FROM adeudos a3 WHERE a3.contribuyente_id = a.contribuyente_id AND a3.estado = 'VIGENTE'
             ORDER BY a3.fecha_vencimiento, a3.id LIMIT 1) AS linea_captura
    FROM adeudos a WHERE a.estado = 'VIGENTE' GROUP BY a.contribuyente_id
) d ON d.contribuyente_id = c.id
WHERE c.activo = 1;
