-- =====================================================================
-- Sistema Integral de Gestión de Clientes, Pagos y Cobranza Masiva
-- Puebla, La Capital Imparable  |  Tech Solutions, S.A. de C.V. / IEU
-- Script 1 de 2: ESTRUCTURA (tablas, vistas, procedimientos, triggers)
-- Compatible con MySQL 8.0.16+ (y MariaDB 10.5+ de XAMPP)
-- Ejecutar primero este script y después 02_datos_prueba_cobranza_puebla.sql
-- ATENCIÓN: borra y recrea la base de datos cobranza_puebla.
-- =====================================================================

DROP DATABASE IF EXISTS cobranza_puebla;
CREATE DATABASE cobranza_puebla CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE cobranza_puebla;
SET NAMES utf8mb4;

-- ---------------------------------------------------------------------
-- 1. SEGURIDAD Y ACCESO (RF-01..05, RS-01..03, RS-09)
-- ---------------------------------------------------------------------
CREATE TABLE roles (
  id          TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
  clave       VARCHAR(20)  NOT NULL,
  nombre      VARCHAR(60)  NOT NULL,
  descripcion VARCHAR(200) NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_roles_clave (clave)
) ENGINE=InnoDB;

CREATE TABLE modulos (
  id     TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
  clave  VARCHAR(20) NOT NULL,
  nombre VARCHAR(60) NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_modulos_clave (clave)
) ENGINE=InnoDB;

-- Control de acceso por perfil (RS-03)
CREATE TABLE rol_modulo (
  rol_id    TINYINT UNSIGNED NOT NULL,
  modulo_id TINYINT UNSIGNED NOT NULL,
  PRIMARY KEY (rol_id, modulo_id),
  CONSTRAINT fk_rolmod_rol    FOREIGN KEY (rol_id)    REFERENCES roles (id),
  CONSTRAINT fk_rolmod_modulo FOREIGN KEY (modulo_id) REFERENCES modulos (id)
) ENGINE=InnoDB;

CREATE TABLE usuarios (
  id                INT UNSIGNED NOT NULL AUTO_INCREMENT,
  usuario           VARCHAR(40)  NOT NULL,
  nombre_completo   VARCHAR(120) NOT NULL,
  correo            VARCHAR(120) NULL,
  password_hash     VARCHAR(255) NOT NULL,              -- nunca texto plano (RS-01)
  rol_id            TINYINT UNSIGNED NOT NULL,
  activo            TINYINT(1)   NOT NULL DEFAULT 1,
  intentos_fallidos TINYINT UNSIGNED NOT NULL DEFAULT 0, -- límite de intentos (RF-05)
  bloqueado_hasta   DATETIME NULL,
  ultimo_acceso     DATETIME NULL,
  creado_en         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_usuarios_usuario (usuario),
  CONSTRAINT fk_usuarios_rol FOREIGN KEY (rol_id) REFERENCES roles (id)
) ENGINE=InnoDB;

-- Parámetros configurables (RN-02 umbral de alerta, RS-02 expiración de sesión, etc.)
CREATE TABLE parametros_sistema (
  clave          VARCHAR(50)  NOT NULL,
  valor          VARCHAR(200) NOT NULL,
  descripcion    VARCHAR(255) NULL,
  actualizado_en TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (clave)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. CATÁLOGOS
-- ---------------------------------------------------------------------
CREATE TABLE estatus_contribuyente (          -- RN-01
  id     TINYINT UNSIGNED NOT NULL,
  clave  VARCHAR(20) NOT NULL,
  nombre VARCHAR(40) NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_estatus_clave (clave)
) ENGINE=InnoDB;

CREATE TABLE colonias (                        -- código tomado del padrón (Excel)
  id     INT UNSIGNED NOT NULL,
  nombre VARCHAR(100) NOT NULL,
  PRIMARY KEY (id)
) ENGINE=InnoDB;

CREATE TABLE giros (
  id          SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  descripcion VARCHAR(120) NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_giros_desc (descripcion)
) ENGINE=InnoDB;

CREATE TABLE conceptos_pago (
  id     TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
  clave  VARCHAR(30)  NOT NULL,
  nombre VARCHAR(100) NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_conceptos_clave (clave)
) ENGINE=InnoDB;

CREATE TABLE formas_pago (
  id     TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
  clave  VARCHAR(30)  NOT NULL,
  nombre VARCHAR(60)  NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_formas_clave (clave)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. PADRÓN: CONTRIBUYENTES Y LICENCIAS (RF-10..14)
-- ---------------------------------------------------------------------
CREATE TABLE contribuyentes (
  id                   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  rfc                  VARCHAR(13)  NOT NULL,
  tipo_persona         ENUM('FISICA','MORAL') NOT NULL,   -- 13 caracteres = física, 12 = moral
  nombre_razon_social  VARCHAR(150) NOT NULL,
  correo               VARCHAR(120) NULL,
  colonia              VARCHAR(100) NULL,
  calle                VARCHAR(120) NULL,
  num_exterior         VARCHAR(30)  NULL,
  num_interior         VARCHAR(30)  NULL,
  estatus_id           TINYINT UNSIGNED NOT NULL DEFAULT 1,
  creado_en            DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  actualizado_en       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_contrib_rfc (rfc),
  KEY ix_contrib_estatus (estatus_id),
  KEY ix_contrib_nombre (nombre_razon_social),
  FULLTEXT KEY ft_contrib_nombre (nombre_razon_social),   -- búsqueda instantánea (RF-12, RNF-06)
  CONSTRAINT fk_contrib_estatus FOREIGN KEY (estatus_id) REFERENCES estatus_contribuyente (id)
) ENGINE=InnoDB;

CREATE TABLE licencias (
  id                      INT UNSIGNED NOT NULL AUTO_INCREMENT,
  registro_municipal      INT UNSIGNED NOT NULL,
  folio_expediente        BIGINT UNSIGNED NOT NULL,
  contribuyente_id        INT UNSIGNED NOT NULL,
  nombre_establecimiento  VARCHAR(100) NOT NULL,
  colonia_id              INT UNSIGNED NOT NULL,
  calle                   VARCHAR(120) NULL,
  num_exterior            VARCHAR(30)  NULL,
  num_interior            VARCHAR(30)  NULL,
  giro_id                 SMALLINT UNSIGNED NOT NULL,
  fecha_registro          DATE NULL,                 -- columna FECHA del reporte
  estatus_licencia        CHAR(1) NOT NULL DEFAULT 'A',   -- A = activa
  clausurada              TINYINT(1) NOT NULL DEFAULT 0,
  suspendida              TINYINT(1) NOT NULL DEFAULT 0,
  fecha_alta              DATE NULL,
  fecha_ultimo_refrendo   DATE NULL,
  fecha_ultimo_movimiento DATE NULL,
  fol_ali                 VARCHAR(30) NULL COMMENT 'Dato tal cual viene del reporte (FOL_ALI)',
  fol_uso                 VARCHAR(30) NULL COMMENT 'Dato tal cual viene del reporte (FOL_USO)',
  sup_terreno             DECIMAL(10,2) NULL,
  observaciones           VARCHAR(150) NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_lic_registro (registro_municipal),
  UNIQUE KEY uq_lic_folio (folio_expediente),
  KEY ix_lic_contrib (contribuyente_id),
  KEY ix_lic_giro (giro_id),
  CONSTRAINT fk_lic_contrib FOREIGN KEY (contribuyente_id) REFERENCES contribuyentes (id),
  CONSTRAINT fk_lic_colonia FOREIGN KEY (colonia_id) REFERENCES colonias (id),
  CONSTRAINT fk_lic_giro    FOREIGN KEY (giro_id)    REFERENCES giros (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. ADEUDOS, PAGOS Y RECIBOS (RF-16..21, RN-04..07, RNF-09)
-- ---------------------------------------------------------------------
CREATE TABLE adeudos (
  id                INT UNSIGNED NOT NULL AUTO_INCREMENT,
  contribuyente_id  INT UNSIGNED NOT NULL,
  licencia_id       INT UNSIGNED NULL,
  concepto_id       TINYINT UNSIGNED NOT NULL,
  linea_captura     CHAR(20) NOT NULL,                    -- única por adeudo (RN-07)
  ejercicio         SMALLINT UNSIGNED NOT NULL,
  monto_original    DECIMAL(12,2) NOT NULL,
  saldo             DECIMAL(12,2) NOT NULL,
  fecha_emision     DATE NOT NULL,
  fecha_vencimiento DATE NOT NULL,
  estado            ENUM('VIGENTE','LIQUIDADO','CANCELADO') NOT NULL DEFAULT 'VIGENTE',
  creado_en         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  actualizado_en    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_adeudos_linea (linea_captura),
  KEY ix_adeudos_contrib (contribuyente_id, estado, fecha_vencimiento),
  KEY ix_adeudos_licencia (licencia_id),
  CONSTRAINT chk_adeudo_montos CHECK (monto_original > 0 AND saldo >= 0 AND saldo <= monto_original),
  CONSTRAINT fk_adeudos_contrib  FOREIGN KEY (contribuyente_id) REFERENCES contribuyentes (id),
  CONSTRAINT fk_adeudos_licencia FOREIGN KEY (licencia_id)      REFERENCES licencias (id),
  CONSTRAINT fk_adeudos_concepto FOREIGN KEY (concepto_id)      REFERENCES conceptos_pago (id)
) ENGINE=InnoDB;

CREATE TABLE pagos (
  id               INT UNSIGNED NOT NULL AUTO_INCREMENT,
  adeudo_id        INT UNSIGNED NOT NULL,
  contribuyente_id INT UNSIGNED NOT NULL,
  forma_pago_id    TINYINT UNSIGNED NOT NULL,
  monto            DECIMAL(12,2) NOT NULL,
  fecha_pago       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  usuario_id       INT UNSIGNED NOT NULL,
  token_operacion  VARCHAR(40) NULL,    -- evita duplicados por recarga o doble clic (RNF-09)
  PRIMARY KEY (id),
  UNIQUE KEY uq_pagos_token (token_operacion),
  KEY ix_pagos_adeudo (adeudo_id),
  KEY ix_pagos_contrib (contribuyente_id, fecha_pago),
  CONSTRAINT chk_pago_monto CHECK (monto > 0),
  CONSTRAINT fk_pagos_adeudo  FOREIGN KEY (adeudo_id)        REFERENCES adeudos (id),
  CONSTRAINT fk_pagos_contrib FOREIGN KEY (contribuyente_id) REFERENCES contribuyentes (id),
  CONSTRAINT fk_pagos_forma   FOREIGN KEY (forma_pago_id)    REFERENCES formas_pago (id),
  CONSTRAINT fk_pagos_usuario FOREIGN KEY (usuario_id)       REFERENCES usuarios (id)
) ENGINE=InnoDB;

-- Folio consecutivo sin reutilización (RN-04)
CREATE TABLE contadores_folio (
  serie  VARCHAR(10) NOT NULL,
  ultimo INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (serie)
) ENGINE=InnoDB;

CREATE TABLE recibos (
  id                  INT UNSIGNED NOT NULL AUTO_INCREMENT,
  pago_id             INT UNSIGNED NOT NULL,
  consecutivo         INT UNSIGNED NOT NULL,
  folio               VARCHAR(20) NOT NULL,
  monto               DECIMAL(12,2) NOT NULL,
  fecha_emision       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  emitido_por         INT UNSIGNED NOT NULL,
  estado              ENUM('EMITIDO','CANCELADO') NOT NULL DEFAULT 'EMITIDO',
  motivo_cancelacion  VARCHAR(255) NULL,
  cancelado_por       INT UNSIGNED NULL,
  fecha_cancelacion   DATETIME NULL,
  reimpresiones       SMALLINT UNSIGNED NOT NULL DEFAULT 0,   -- RF-20
  PRIMARY KEY (id),
  UNIQUE KEY uq_recibos_pago (pago_id),
  UNIQUE KEY uq_recibos_consec (consecutivo),
  UNIQUE KEY uq_recibos_folio (folio),
  CONSTRAINT fk_recibos_pago    FOREIGN KEY (pago_id)       REFERENCES pagos (id),
  CONSTRAINT fk_recibos_emitido FOREIGN KEY (emitido_por)   REFERENCES usuarios (id),
  CONSTRAINT fk_recibos_cancel  FOREIGN KEY (cancelado_por) REFERENCES usuarios (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. NOTIFICACIÓN MASIVA (RF-22..29, RN-08, RN-09)
-- ---------------------------------------------------------------------
CREATE TABLE plantillas_correo (
  id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
  nombre         VARCHAR(100) NOT NULL,
  asunto         VARCHAR(200) NOT NULL,
  cuerpo         TEXT NOT NULL,   -- variables: {nombre} {monto} {dias_vencido} {linea_captura}
  activa         TINYINT(1) NOT NULL DEFAULT 1,
  creada_por     INT UNSIGNED NOT NULL,
  creada_en      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  actualizada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  CONSTRAINT fk_plantilla_usuario FOREIGN KEY (creada_por) REFERENCES usuarios (id)
) ENGINE=InnoDB;

CREATE TABLE campanas_envio (
  id                 INT UNSIGNED NOT NULL AUTO_INCREMENT,
  plantilla_id       INT UNSIGNED NOT NULL,
  usuario_id         INT UNSIGNED NOT NULL,
  segmento           ENUM('VENCIDOS','ALERTA','MANUAL') NOT NULL,
  total_destinatarios INT UNSIGNED NOT NULL DEFAULT 0,
  total_enviados      INT UNSIGNED NOT NULL DEFAULT 0,
  total_fallidos      INT UNSIGNED NOT NULL DEFAULT 0,
  total_omitidos      INT UNSIGNED NOT NULL DEFAULT 0,
  confirmado_en      DATETIME NOT NULL,           -- confirmación explícita (RN-09, RF-26)
  creada_en          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  CONSTRAINT fk_campana_plantilla FOREIGN KEY (plantilla_id) REFERENCES plantillas_correo (id),
  CONSTRAINT fk_campana_usuario   FOREIGN KEY (usuario_id)   REFERENCES usuarios (id)
) ENGINE=InnoDB;

CREATE TABLE envios_correo (
  id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  campana_id       INT UNSIGNED NOT NULL,
  contribuyente_id INT UNSIGNED NOT NULL,
  adeudo_id        INT UNSIGNED NULL,
  correo_destino   VARCHAR(120) NULL,
  estado           ENUM('ENVIADO','FALLIDO','OMITIDO') NOT NULL,
  motivo           VARCHAR(200) NULL,             -- causa de falla u omisión (RF-29)
  fecha_envio      DATETIME NULL,
  PRIMARY KEY (id),
  KEY ix_envios_campana (campana_id, estado),
  KEY ix_envios_contrib (contribuyente_id),
  CONSTRAINT fk_envios_campana FOREIGN KEY (campana_id)       REFERENCES campanas_envio (id),
  CONSTRAINT fk_envios_contrib FOREIGN KEY (contribuyente_id) REFERENCES contribuyentes (id),
  CONSTRAINT fk_envios_adeudo  FOREIGN KEY (adeudo_id)        REFERENCES adeudos (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. BITÁCORA (RS-05)
-- ---------------------------------------------------------------------
CREATE TABLE bitacora (
  id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  usuario_id INT UNSIGNED NULL,
  evento     VARCHAR(30)  NOT NULL,   -- LOGIN_OK, LOGIN_FALLIDO, LOGOUT, PAGO, CANCELACION, ENVIO_MASIVO
  detalle    VARCHAR(500) NULL,
  ip         VARCHAR(45)  NULL,
  fecha      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY ix_bitacora_evento (evento, fecha),
  CONSTRAINT fk_bitacora_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7. VISTAS (dashboard, listado, caja y notificaciones)
-- ---------------------------------------------------------------------
-- KPI del dashboard (RF-06). Los "vencidos" incluyen a los que están en alerta (RN-03).
CREATE VIEW vw_kpi_dashboard AS
SELECT COUNT(*)                          AS total_contribuyentes,
       COALESCE(SUM(estatus_id = 1), 0)  AS al_dia,
       COALESCE(SUM(estatus_id IN (2,3)), 0) AS con_pagos_vencidos,
       COALESCE(SUM(estatus_id = 3), 0)  AS en_alerta
FROM contribuyentes;

-- Listado de contribuyentes (RF-10, RF-11, RF-12)
CREATE VIEW vw_contribuyentes_listado AS
SELECT c.id, c.rfc, c.tipo_persona, c.nombre_razon_social, c.correo,
       c.estatus_id, e.nombre AS estatus,
       COALESCE(d.monto_adeudado, 0)  AS monto_adeudado,
       d.dias_vencido,
       COALESCE(l.num_licencias, 0)   AS num_licencias
FROM contribuyentes c
JOIN estatus_contribuyente e ON e.id = c.estatus_id
LEFT JOIN (
    SELECT contribuyente_id,
           SUM(saldo) AS monto_adeudado,
           MAX(GREATEST(DATEDIFF(CURDATE(), fecha_vencimiento), 0)) AS dias_vencido
    FROM adeudos
    WHERE estado = 'VIGENTE'
    GROUP BY contribuyente_id
) d ON d.contribuyente_id = c.id
LEFT JOIN (
    SELECT contribuyente_id, COUNT(*) AS num_licencias
    FROM licencias
    GROUP BY contribuyente_id
) l ON l.contribuyente_id = c.id;

-- Historial de cobros y recibos (RF-13, RF-20)
CREATE VIEW vw_historial_cobros AS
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
JOIN usuarios u         ON u.id = r.emitido_por;

-- Contribuyentes con adeudo vigente, listos para notificar (RF-25, RF-29, RN-07, RN-08)
-- La columna correo_valido permite omitir y reportar a quienes no tengan correo válido.
CREATE VIEW vw_destinatarios_cobranza AS
SELECT c.id AS contribuyente_id, c.nombre_razon_social, c.correo,
       COALESCE(c.correo REGEXP '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+[.][A-Za-z]{2,}$', 0) AS correo_valido,
       c.estatus_id, e.clave AS estatus,
       d.monto_adeudado, d.dias_vencido, d.adeudo_id, d.linea_captura
FROM contribuyentes c
JOIN estatus_contribuyente e ON e.id = c.estatus_id
JOIN (
    SELECT a.contribuyente_id,
           SUM(a.saldo) AS monto_adeudado,
           MAX(GREATEST(DATEDIFF(CURDATE(), a.fecha_vencimiento), 0)) AS dias_vencido,
           (SELECT a2.id FROM adeudos a2
             WHERE a2.contribuyente_id = a.contribuyente_id AND a2.estado = 'VIGENTE'
             ORDER BY a2.fecha_vencimiento, a2.id LIMIT 1) AS adeudo_id,
           (SELECT a3.linea_captura FROM adeudos a3
             WHERE a3.contribuyente_id = a.contribuyente_id AND a3.estado = 'VIGENTE'
             ORDER BY a3.fecha_vencimiento, a3.id LIMIT 1) AS linea_captura
    FROM adeudos a
    WHERE a.estado = 'VIGENTE'
    GROUP BY a.contribuyente_id
) d ON d.contribuyente_id = c.id;

-- ---------------------------------------------------------------------
-- 8. PROCEDIMIENTOS ALMACENADOS Y TRIGGERS
-- ---------------------------------------------------------------------
DELIMITER $$

-- Recalcula el estatus (RN-01, RN-02, RN-06). p_id NULL = todo el padrón.
CREATE PROCEDURE sp_recalcular_estatus(IN p_id INT UNSIGNED)
BEGIN
  DECLARE v_umbral INT DEFAULT 90;
  SELECT CAST(valor AS UNSIGNED) INTO v_umbral
    FROM parametros_sistema WHERE clave = 'UMBRAL_DIAS_ALERTA';

  UPDATE contribuyentes c
  LEFT JOIN (
      SELECT contribuyente_id, MAX(DATEDIFF(CURDATE(), fecha_vencimiento)) AS dias
      FROM adeudos
      WHERE estado = 'VIGENTE' AND fecha_vencimiento < CURDATE()
      GROUP BY contribuyente_id
  ) x ON x.contribuyente_id = c.id
  SET c.estatus_id = CASE
        WHEN x.dias IS NULL      THEN 1   -- Al día
        WHEN x.dias > v_umbral   THEN 3   -- En alerta de requerimiento
        ELSE 2                            -- Pago vencido
      END
  WHERE c.id > 0 AND (p_id IS NULL OR c.id = p_id);   -- c.id > 0 evita el error 1175 de "Safe Updates"
END$$

-- Registra un pago, genera el recibo con folio único y actualiza adeudo y estatus
-- (RF-16, RF-17, RF-19, RN-04, RNF-09). Todo ocurre en una sola transacción.
CREATE PROCEDURE sp_registrar_pago(
  IN  p_adeudo_id     INT UNSIGNED,
  IN  p_monto         DECIMAL(12,2),
  IN  p_forma_pago_id TINYINT UNSIGNED,
  IN  p_usuario_id    INT UNSIGNED,
  IN  p_token         VARCHAR(40),     -- UUID generado al abrir el formulario (puede ser NULL)
  OUT p_folio         VARCHAR(20)
)
BEGIN
  DECLARE v_contrib INT UNSIGNED DEFAULT NULL;
  DECLARE v_saldo   DECIMAL(12,2);
  DECLARE v_estado  VARCHAR(12);
  DECLARE v_nuevo   DECIMAL(12,2);
  DECLARE v_pago_id INT UNSIGNED;
  DECLARE v_consec  INT UNSIGNED;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT contribuyente_id, saldo, estado INTO v_contrib, v_saldo, v_estado
    FROM adeudos WHERE id = p_adeudo_id FOR UPDATE;

  IF v_contrib IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El adeudo no existe.';
  END IF;
  IF v_estado <> 'VIGENTE' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El adeudo no está vigente.';
  END IF;
  IF p_monto IS NULL OR p_monto <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El monto debe ser mayor a cero.';
  END IF;
  IF p_monto > v_saldo THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El monto excede el saldo del adeudo.';
  END IF;

  INSERT INTO pagos (adeudo_id, contribuyente_id, forma_pago_id, monto, fecha_pago, usuario_id, token_operacion)
  VALUES (p_adeudo_id, v_contrib, p_forma_pago_id, p_monto, NOW(), p_usuario_id, p_token);
  SET v_pago_id = LAST_INSERT_ID();

  UPDATE contadores_folio SET ultimo = ultimo + 1 WHERE serie = 'REC';
  SELECT ultimo INTO v_consec FROM contadores_folio WHERE serie = 'REC';
  SET p_folio = CONCAT('REC-', LPAD(v_consec, 8, '0'));

  INSERT INTO recibos (pago_id, consecutivo, folio, monto, fecha_emision, emitido_por)
  VALUES (v_pago_id, v_consec, p_folio, p_monto, NOW(), p_usuario_id);

  SET v_nuevo = v_saldo - p_monto;
  UPDATE adeudos
     SET saldo = v_nuevo,
         estado = IF(v_nuevo = 0, 'LIQUIDADO', 'VIGENTE')
   WHERE id = p_adeudo_id;

  CALL sp_recalcular_estatus(v_contrib);

  INSERT INTO bitacora (usuario_id, evento, detalle)
  VALUES (p_usuario_id, 'PAGO', CONCAT('Recibo ', p_folio, ' por $', p_monto, ' (adeudo ', p_adeudo_id, ')'));

  COMMIT;
END$$

-- Cancela un recibo con motivo obligatorio y revierte el adeudo (RF-21, RN-05)
CREATE PROCEDURE sp_cancelar_recibo(
  IN p_recibo_id  INT UNSIGNED,
  IN p_motivo     VARCHAR(255),
  IN p_usuario_id INT UNSIGNED
)
BEGIN
  DECLARE v_estado  VARCHAR(12) DEFAULT NULL;
  DECLARE v_monto   DECIMAL(12,2);
  DECLARE v_folio   VARCHAR(20);
  DECLARE v_adeudo  INT UNSIGNED;
  DECLARE v_contrib INT UNSIGNED;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT r.estado, r.monto, r.folio, p.adeudo_id, p.contribuyente_id
    INTO v_estado, v_monto, v_folio, v_adeudo, v_contrib
    FROM recibos r JOIN pagos p ON p.id = r.pago_id
   WHERE r.id = p_recibo_id FOR UPDATE;

  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El recibo no existe.';
  END IF;
  IF v_estado = 'CANCELADO' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El recibo ya está cancelado.';
  END IF;
  IF p_motivo IS NULL OR TRIM(p_motivo) = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El motivo de cancelación es obligatorio.';
  END IF;

  UPDATE recibos
     SET estado = 'CANCELADO', motivo_cancelacion = p_motivo,
         cancelado_por = p_usuario_id, fecha_cancelacion = NOW()
   WHERE id = p_recibo_id;

  UPDATE adeudos
     SET saldo = saldo + v_monto, estado = 'VIGENTE'
   WHERE id = v_adeudo;

  CALL sp_recalcular_estatus(v_contrib);

  INSERT INTO bitacora (usuario_id, evento, detalle)
  VALUES (p_usuario_id, 'CANCELACION', CONCAT('Recibo ', v_folio, ' cancelado: ', p_motivo));

  COMMIT;
END$$

-- Un recibo emitido no se edita; solo puede cancelarse (RN-05)
CREATE TRIGGER trg_recibos_bu BEFORE UPDATE ON recibos
FOR EACH ROW
BEGIN
  IF NOT (NEW.pago_id <=> OLD.pago_id) OR NOT (NEW.consecutivo <=> OLD.consecutivo)
     OR NOT (NEW.folio <=> OLD.folio) OR NOT (NEW.monto <=> OLD.monto)
     OR NOT (NEW.fecha_emision <=> OLD.fecha_emision) OR NOT (NEW.emitido_por <=> OLD.emitido_por) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Un recibo emitido no puede editarse (RN-05).';
  END IF;
  IF OLD.estado = 'CANCELADO' AND (NOT (NEW.estado <=> OLD.estado)
     OR NOT (NEW.motivo_cancelacion <=> OLD.motivo_cancelacion)
     OR NOT (NEW.cancelado_por <=> OLD.cancelado_por)
     OR NOT (NEW.fecha_cancelacion <=> OLD.fecha_cancelacion)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El recibo ya está cancelado.';
  END IF;
  IF NEW.estado = 'CANCELADO' AND OLD.estado = 'EMITIDO'
     AND (NEW.motivo_cancelacion IS NULL OR TRIM(NEW.motivo_cancelacion) = ''
          OR NEW.cancelado_por IS NULL OR NEW.fecha_cancelacion IS NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Para cancelar se requiere motivo, usuario y fecha (RN-05).';
  END IF;
END$$

CREATE TRIGGER trg_recibos_bd BEFORE DELETE ON recibos
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Los recibos no se eliminan; solo se cancelan (RN-05).';
END$$

DELIMITER ;
