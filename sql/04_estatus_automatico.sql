-- Script 4: el estatus de morosidad se actualiza solo con el paso del tiempo
USE cobranza_puebla;

INSERT INTO parametros_sistema (clave, valor, descripcion)
VALUES ('ULTIMO_RECALCULO', '', 'Fecha del último recálculo automático de estatus')
ON DUPLICATE KEY UPDATE clave = clave;

DROP EVENT IF EXISTS ev_recalcular_estatus;
CREATE EVENT ev_recalcular_estatus
  ON SCHEDULE EVERY 1 HOUR STARTS NOW()
  DO CALL sp_recalcular_estatus(NULL);

SET GLOBAL event_scheduler = ON;
-- Verifique: SHOW VARIABLES LIKE 'event_scheduler';  y  SHOW EVENTS;
-- (MySQL 8: para que siga encendido tras reiniciar el servidor use además:  SET PERSIST event_scheduler = ON;)
