-- Script 8: recuperación de contraseña por correo ("¿Olvidó su contraseña?").
-- Ejecutar UNA vez, después de los scripts 01 a 07. Funciona con el usuario cobranza_app (ya tiene SELECT, INSERT y UPDATE).
USE cobranza_puebla;

-- Solo se guarda el HASH (SHA-256) del enlace enviado por correo: si alguien leyera la base, no podría usarlo.
CREATE TABLE IF NOT EXISTS recuperacion_password (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  usuario_id  INT UNSIGNED NOT NULL,
  token_hash  CHAR(64)     NOT NULL,
  expira_en   DATETIME     NOT NULL,
  usado_en    DATETIME     NULL,            -- un enlace sirve una sola vez
  ip          VARCHAR(45)  NULL,
  creado_en   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_recup_token (token_hash),
  KEY ix_recup_usuario (usuario_id, creado_en),
  CONSTRAINT fk_recup_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios (id)
) ENGINE=InnoDB;

INSERT INTO parametros_sistema (clave, valor, descripcion) VALUES
  ('RECUP_EXPIRA_MIN', '30', 'Minutos de vigencia del enlace de recuperación de contraseña (5 a 120).')
ON DUPLICATE KEY UPDATE clave = clave;
