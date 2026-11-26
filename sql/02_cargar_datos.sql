-- =====================================================================
-- CARGA DE DATOS LIMPIA (re-ejecutable: vacía las tablas antes de insertar)
-- Script 2: CATÁLOGOS + 4 USUARIOS INVENTADOS (incluye el usuario demo). SIN datos de contribuyentes.
-- Se eliminaron contribuyentes, licencias, adeudos, pagos, recibos, envíos y bitácora de la versión anterior.
-- Se conservan solo los catálogos (colonias, giros, conceptos, formas de pago, estatus).
-- Ejecutar DESPUÉS de 01_estructura_cobranza_puebla.sql
-- =====================================================================
USE cobranza_puebla;
SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- Vacía las tablas para poder correr este script las veces que haga falta sin duplicados
TRUNCATE TABLE bitacora;
TRUNCATE TABLE envios_correo;
TRUNCATE TABLE campanas_envio;
TRUNCATE TABLE plantillas_correo;
TRUNCATE TABLE recibos;
TRUNCATE TABLE contadores_folio;
TRUNCATE TABLE pagos;
TRUNCATE TABLE adeudos;
TRUNCATE TABLE licencias;
TRUNCATE TABLE contribuyentes;
TRUNCATE TABLE giros;
TRUNCATE TABLE colonias;
TRUNCATE TABLE formas_pago;
TRUNCATE TABLE conceptos_pago;
TRUNCATE TABLE estatus_contribuyente;
TRUNCATE TABLE parametros_sistema;
TRUNCATE TABLE usuarios;
TRUNCATE TABLE rol_modulo;
TRUNCATE TABLE modulos;
TRUNCATE TABLE roles;


-- Roles, módulos y permisos por perfil (RS-03)
INSERT INTO roles (id, clave, nombre, descripcion) VALUES
  (2, 'JEFE', 'Jefe de Departamento', 'Dashboard, clientes y notificación masiva'),
  (3, 'OPERADOR', 'Operador de padrón', 'Consulta y gestión de contribuyentes'),
  (4, 'CAJERO', 'Cajero', 'Registro de pagos y recibos');

INSERT INTO modulos (id, clave, nombre) VALUES
  (1, 'DASHBOARD', 'Dashboard'),
  (2, 'CLIENTES', 'Clientes'),
  (3, 'CAJA', 'Caja'),
  (4, 'NOTIFICACIONES', 'Notificaciones');

INSERT INTO rol_modulo (rol_id, modulo_id) VALUES
  (2, 1),
  (2, 2),
  (2, 4),
  (3, 2),
  (4, 3);

-- Usuarios inventados (4). Contraseñas iniciales (el sistema obliga a cambiarlas en el primer acceso, script 07):
--   demo=DemoPuebla2026!  jefe=JefeNuevo2026!  operador=Operador2026!Pue  cajero=CajeroNuevo2026!
-- Hash SHA-512 crypt ($6$): se verifica con password_verify() de PHP.
INSERT INTO usuarios (id, usuario, nombre_completo, correo, password_hash, rol_id) VALUES
  (1, 'demo',     'Usuario Demo',               'demo@puebla.gob.mx',     '$6$SaBYkAewlH5kVnlT$Jb1u3fSLngpGvjfkqQ5mG8eOVbVj.QO86fNfbP4HYNrZ2aMLzVlwr05888TuKTMuskqz7CeWgZaOSmgjsKjYx1', 2),
  (2, 'jefe',     'Mariana López Rivera',       'jefe@puebla.gob.mx',     '$6$hVYo5pPY/r/rcKDy$NabrNqnLRw44oXIHen3NOp7ls0hS6gMenEfUQ5vBIsNFf6iQpS5pY7qFf3Z3Z4CTDXxB2Rk9E2wEe.cokEZLO.', 2),
  (3, 'operador', 'Carlos Méndez Ortega',       'operador@puebla.gob.mx', '$6$gcHhYVkiui652SAr$phy7D8SHMNIBzuoNe6RflK1YBaL346NC4t6eOidlLe2.Z/WQcKJFqEzDjAKd4QFRJf59LRPIT78S4Rejn/nLT0', 3),
  (4, 'cajero',   'Ana Sofía Vázquez Pérez',    'cajero@puebla.gob.mx',   '$6$qH.7QbPVl3rZGKug$wAZh8zjcQb0zjeAboOxqMJLX7Uc4XxRh9tmE25nQTay5CMJForxp5H2PIXElQpkd4wFNZcOjMqOCumufOeqI1/', 4);

-- Parámetros configurables
INSERT INTO parametros_sistema (clave, valor, descripcion) VALUES
  ('UMBRAL_DIAS_ALERTA', '90', 'Días de atraso para pasar a En alerta de requerimiento (RN-02). Valor propuesto, a validar con el cliente.'),
  ('SESION_EXPIRA_MIN', '15', 'Minutos de inactividad para expirar la sesión (RS-02). A validar.'),
  ('MAX_INTENTOS_LOGIN', '5', 'Intentos fallidos consecutivos antes de bloquear (RF-05). A validar.'),
  ('BLOQUEO_MINUTOS', '15', 'Minutos de bloqueo tras exceder los intentos fallidos.'),
  ('MODO_ENVIO_CORREO', 'SIMULADO', 'SIMULADO = no se envían correos reales. Cambiar solo con el servicio transaccional del cliente.');

INSERT INTO estatus_contribuyente (id, clave, nombre) VALUES
  (1, 'AL_DIA', 'Al día'),
  (2, 'PAGO_VENCIDO', 'Pago vencido'),
  (3, 'EN_ALERTA', 'En alerta de requerimiento');

INSERT INTO conceptos_pago (id, clave, nombre) VALUES
  (1, 'REFRENDO', 'Refrendo anual de licencia de funcionamiento'),
  (2, 'RECARGOS', 'Recargos por pago extemporáneo'),
  (3, 'MULTA', 'Multa administrativa');

INSERT INTO formas_pago (id, clave, nombre) VALUES
  (1, 'EFECTIVO', 'Efectivo'),
  (2, 'TARJETA_DEBITO', 'Tarjeta de débito'),
  (3, 'TARJETA_CREDITO', 'Tarjeta de crédito'),
  (4, 'TRANSFERENCIA', 'Transferencia electrónica'),
  (5, 'CHEQUE', 'Cheque');

INSERT INTO contadores_folio (serie, ultimo) VALUES
  ('REC', 0);

-- Colonias (147) y giros (24) tomados del reporte
INSERT INTO colonias (id, nombre) VALUES
  (3, 'DIEZ DE MAYO'),
  (4, '16 DE SEPTIEMBRE SUR'),
  (12, 'ANZURES (FRACTO.)'),
  (13, 'AQUILES SERDAN'),
  (17, 'NUEVA AURORA POPULAR'),
  (18, 'RANCHO AZCARATE'),
  (19, 'AZTECA'),
  (25, 'BUGAMBILIAS'),
  (28, 'CHULA VISTA'),
  (29, 'CLEOTILDE TORRES'),
  (31, 'CRISTOBAL COLON'),
  (37, 'CARMEN, EL'),
  (38, 'CHAMIZAL, EL'),
  (40, 'MIRADOR (FRACTO.), EL'),
  (42, 'ALAMOS TOLTEPEC, LOS'),
  (44, 'FRANCISCO VILLA'),
  (49, 'GABRIEL PASTOR 1RA. SECCION'),
  (51, 'GRANJAS DEL SUR'),
  (53, 'GUADALUPE CALERAS'),
  (54, 'GUADALUPE VICTORIA NORTE'),
  (55, 'HEROES DEL 5 DE MAYO'),
  (58, 'HUMBOLDT SUR'),
  (64, 'JARDINES DE SAN MANUEL'),
  (66, 'JOAQUIN COLOMBRES'),
  (67, 'SAN FELIPE HUEYOTLIPAN (58)'),
  (68, 'IGNACIO ROMERO VARGAS (51)'),
  (69, 'SAN JERONIMO CALERAS (60)'),
  (74, 'LIBERTAD, LA (53)'),
  (75, 'LOMA NORTE, LA'),
  (76, 'PAZ A, LA'),
  (78, 'LADRILLERA DE BENITEZ'),
  (83, 'LEOBARDO COCA CABRERA'),
  (87, 'VILLA ENCANTADA'),
  (88, 'HEROES DE PUEBLA'),
  (89, 'ADOLFO LOPEZ MATEOS'),
  (90, 'ANGELES MAYORAZGO, LOS'),
  (92, 'VOLCANES, LOS'),
  (96, 'FRANCISCO I. MADERO'),
  (99, 'MALINTZI'),
  (106, 'NUEVA ANTEQUERA'),
  (107, 'PATRIMONIO, EL'),
  (110, 'PORVENIR, EL'),
  (111, 'PRADOS AGUA AZUL'),
  (120, 'REFORMA AGUA AZUL'),
  (121, 'CLUB DE GOLF LAS FUENTES'),
  (131, 'SAN JOSE MAYORAZGO'),
  (133, 'SAN MIGUEL HUEYOTLIPAN'),
  (134, 'SAN PEDRO'),
  (142, 'AGRICOLA RESURGIMIENTO'),
  (146, 'VICENTE GUERRERO'),
  (147, 'VILLA SAN ALEJANDRO'),
  (152, 'XONACA'),
  (153, 'IGNACIO ZARAGOZA (52)'),
  (154, 'ZAVALETA'),
  (160, 'RESURGIMIENTO CD. NORTE'),
  (166, 'SANTA MARIA'),
  (171, 'INSURGENTES ORIENTE'),
  (174, 'BARRIO DE ANALCO'),
  (177, 'CHAPULTEPEC'),
  (182, 'SAN BALTAZAR CAMPECHE (56)'),
  (187, 'LOMAS DE CASTILLOTLA'),
  (192, 'BARRIO DE SANTIAGO'),
  (217, 'CIUDAD SATELITE'),
  (220, 'CONCEPCION LA CRUZ'),
  (224, 'FRANCISCO JAVIER CLAVIJERO'),
  (228, 'GUADALUPE HIDALGO'),
  (236, 'LOMA LINDA'),
  (241, 'MOLINO DE ENMEDIO'),
  (250, 'SAN SEBASTIAN DE APARICIO (64)'),
  (259, 'SAN RAMON'),
  (260, 'SANTA CRUZ BUENA VISTA'),
  (262, 'SANTA MARIA LA RIVERA'),
  (276, 'HADAS MUNDIAL 86 LAS'),
  (278, 'POPULAR COATEPEC'),
  (284, 'INFONAVIT LA ROSA'),
  (291, 'VILLA CARMEL'),
  (309, 'RESIDENCIAL BOULEVARES'),
  (325, 'BOSQUES SAN SEBASTIAN'),
  (336, 'GRANJAS PUEBLA'),
  (350, 'PARAISO DEL ANGEL'),
  (359, 'ARBOLEDAS DE LOMA BELLA'),
  (363, 'CENTROS COMERCIALES DESARROLLO ATLIXCAYOTL'),
  (366, 'UNIVERSIDADES'),
  (372, 'TRES DE MAYO'),
  (380, 'BARRIO DE SAN JUAN (SAN FRANCISCO TOTIMEHUACAN)'),
  (381, 'SAN PABLO XOCHIMEHUACAN (62)'),
  (386, 'BALCONES DEL SUR'),
  (402, 'NORIA, LA'),
  (403, 'CENTRO C'),
  (404, 'BARRIO DEL ALTO'),
  (408, 'CENTRAL DE ABASTOS'),
  (412, 'SAN CRISTOBAL TULCINGO (CALERAS)'),
  (416, 'MIGUEL HIDALGO (RESURRECCION)'),
  (425, 'ANIMAS FRACTO LAS'),
  (426, 'CENTRO A'),
  (427, 'CENTRO B'),
  (431, 'LOMAS DEL SUR'),
  (436, 'BOSQUES DE SANTA ANITA'),
  (441, 'JARDINES DE BUGAMBILIAS'),
  (465, 'SAN FRANCISCO TOTIMEHUACAN (59)');

INSERT INTO colonias (id, nombre) VALUES
  (474, 'SAN ISIDRO CASTILLOTLA (FRACTO.)'),
  (475, 'S.N.T.E.'),
  (476, 'SAN ALEJANDRO (FRACTO.)'),
  (477, 'GONZALO BAUTISTA'),
  (481, 'POPULAR CASTILLOTLA'),
  (494, 'SAN JOSE LOS PINOS'),
  (499, 'MAYORAZGO'),
  (512, 'SANTA ROSA'),
  (522, 'LOMAS SAN MIGUEL'),
  (535, 'INFONAVIT SAN JOSE XILOTZINGO'),
  (550, 'LOMAS DE CHAPULTEPEC'),
  (553, 'AMPLIACION REFORMA'),
  (565, 'SAN BALTAZAR LINDA VISTA'),
  (570, 'TRES CRUCES'),
  (571, 'HISTORIADORES'),
  (572, 'SALVADOR, EL'),
  (573, 'SAN RAFAEL ORIENTE'),
  (575, 'BOSQUES DE MANZANILLA'),
  (584, 'PINOS MAYORAZGO, LOS'),
  (608, 'GRANJAS SAN ISIDRO'),
  (626, 'SAN ANTONIO ABAD'),
  (669, 'SAN FRANCISCO MAYORAZGO'),
  (680, 'SAN ISIDRO CASTILLOTLA'),
  (684, 'SAN JOSE CHAPULCO'),
  (697, 'INFONAVIT MANUEL RIVERA ANAYA'),
  (704, 'JARDINES DE SANTIAGO'),
  (729, 'INFONAVIT VILLA FRONTERA'),
  (746, 'VIVEROS DEL VALLE'),
  (749, 'EX-RANCHO COLORADO'),
  (763, 'SAN RAFAEL PONIENTE'),
  (775, '16 DE SEPTIEMBRE NORTE'),
  (777, 'ZONA INDUSTRIAL ANEXA A LA LOMA'),
  (782, 'MINERALES DE GUADALUPE SUR'),
  (801, 'CORREDOR INDUSTRIAL LA CIENEGA'),
  (803, 'CONSTITUCION MEXICANA'),
  (806, 'JARDINES DE JUAN BOSCO'),
  (808, 'SAN BERNABE TEMOXTITLA'),
  (809, 'JOYA (ANEXO LOMAS SAN MIGUEL), LA'),
  (810, 'RANCHO SAN JOSE XILOTZINGO'),
  (822, 'SAN JUAN FLOR DEL BOSQUE'),
  (891, 'ZONA INDUSTRIAL CAMINO A MANZANILLA'),
  (900, 'SANTA CATARINA'),
  (907, 'SAN CRISTOBAL LA CALERA (CERRO )'),
  (929, 'CENTRO COMERCIAL ANGELOPOLIS'),
  (5106, '20 DE NOVIEMBRE'),
  (5256, 'LA PAZ'),
  (5262, 'LAS ANIMAS 2 SANTA ANITA');

INSERT INTO giros (id, descripcion) VALUES
  (1, 'ALIMENTOS EN GENERAL C/VTA DE'),
  (2, 'ALIMENTOS EN GENERAL C/VTA DE CERVEZA EN BOTELLA ABIERTA'),
  (3, 'BAR'),
  (4, 'BAÑOS PUBLICOS CON VENTA DE CE'),
  (5, 'BILLARES CON VENTA DE BEBIDAS ALCOHÓLICAS'),
  (6, 'CABARET'),
  (7, 'CENTRO BOTANERO'),
  (8, 'DEPOSITO DE CERVEZA'),
  (9, 'HOTEL RESTAURANTE BAR'),
  (10, 'MISCELANEA C/VTA DE CERVEZA Y'),
  (11, 'MISCELANEA CON VTA DE BEBIDAS'),
  (12, 'MISCELÁNEA C/VTA DE CERVEZA Y BEBIDAS REFRESCANTES HASTA 6ºGL EN ENVASE CERRADO'),
  (13, 'MISCELÁNEA CON VTA DE BEBIDAS ALCOHÓLICAS EN B/CERRADA'),
  (14, 'MOTEL RESTAURANTE BAR'),
  (15, 'RESTAURANTE BAR'),
  (16, 'SALON SOCIAL CON BEBIDAS ALCOH'),
  (17, 'SALÓN SOCIAL CON BEBIDAS ALCOHÓLICAS'),
  (18, 'TIENDA DE AUTOSERVICIO CON VENTA DE BEBIDAS ALCOHÓLICAS EN BOTELLA CERRADA'),
  (19, 'ULTRAMARINOS C/VTA D CERVEZA E'),
  (20, 'ULTRAMARINOS C/VTA DE CERVEZA Y BEBIDAS REFRESCANTES HASTA 6ºGL EN ENVASE CERRADO'),
  (21, 'ULTRAMARINOS CON VTA DE BEBIDA'),
  (22, 'ULTRAMARINOS CON VTA DE BEBIDAS ALCOHÓLICAS EN B/CERRADA'),
  (23, 'VINATERIA'),
  (24, 'VINATERÍA CON VENTA AL MENUDEO');
-- Plantillas de correo base (las 2 originales; el script 03 agrega 3 más)
INSERT INTO plantillas_correo (id, nombre, asunto, cuerpo, activa, creada_por) VALUES
  (1, 'Recordatorio de pago vencido', 'Recordatorio de adeudo pendiente - Refrendo de licencia de funcionamiento', 'Estimado(a) {nombre}:\n\nLe informamos que, de acuerdo con los registros de la Tesorería Municipal de Puebla, cuenta con un adeudo pendiente de ${monto} MXN con {dias_vencido} días de vencimiento.\n\nPuede liquidarlo con la línea de captura {linea_captura}.\n\nAtentamente,\nDepartamento de Licencias y Padrón de Contribuyentes\nPuebla, La Capital Imparable', 1, 2),
  (2, 'Aviso de requerimiento', 'Aviso de requerimiento de pago - Licencia de funcionamiento', 'Estimado(a) {nombre}:\n\nSu adeudo de ${monto} MXN lleva {dias_vencido} días vencido y se encuentra en alerta de requerimiento. Le pedimos regularizar su situación a la brevedad con la línea de captura {linea_captura}.\n\nAtentamente,\nDepartamento de Licencias y Padrón de Contribuyentes\nPuebla, La Capital Imparable', 1, 2);

SET FOREIGN_KEY_CHECKS = 1;

-- Verificación rápida (debe dar: contribuyentes 0, licencias 0, adeudos 0, pagos 0, recibos 0, envíos 0, usuarios 4)
SELECT 'contribuyentes' AS tabla, COUNT(*) AS filas FROM contribuyentes
UNION ALL SELECT 'licencias', COUNT(*) FROM licencias
UNION ALL SELECT 'adeudos', COUNT(*) FROM adeudos
UNION ALL SELECT 'pagos', COUNT(*) FROM pagos
UNION ALL SELECT 'recibos', COUNT(*) FROM recibos
UNION ALL SELECT 'envios_correo', COUNT(*) FROM envios_correo
UNION ALL SELECT 'bitacora', COUNT(*) FROM bitacora
UNION ALL SELECT 'usuarios', COUNT(*) FROM usuarios;
