<?php
declare(strict_types=1);
require __DIR__ . '/bootstrap.php';
require __DIR__ . '/mail.php';

// Grupos de destinatarios del envío masivo (RN-08: solo con adeudo vigente).
// BUG-12: el umbral de "crítica" viene del parámetro UMBRAL_DIAS_CRITICA y el de "alerta" de UMBRAL_DIAS_ALERTA; la interfaz muestra ambos.
function grupos(): array {
    $c = max(1, (int)pm('UMBRAL_DIAS_CRITICA', '60'));
    return [
        'vencidos'   => ['estatus_id IN (2,3)', 'VENCIDOS'],
        'critica'    => ["estatus_id IN (2,3) AND dias_vencido > $c", 'CRITICA_60'],
        'alerta'     => ['estatus_id = 3', 'ALERTA'],
        'preventivo' => ['dias_vencido = 0', 'PREVENTIVO'],
    ];
}
function politica_password(string $p, string $usuario = ''): ?string {
    if (strlen($p) < 10) return 'La contraseña debe tener al menos 10 caracteres.';
    if (!preg_match('/[a-z]/', $p) || !preg_match('/[A-Z]/', $p) || !preg_match('/\d/', $p)) return 'Use mayúsculas, minúsculas y números en la contraseña.';
    if ($usuario !== '' && stripos($p, $usuario) !== false) return 'La contraseña no debe contener el nombre de usuario.';
    return null;
}
function pass_temporal(): string { return 'Tmp' . bin2hex(random_bytes(4)) . 'A9'; }
function requiere_correo_valido(string $c): bool { return (bool)filter_var($c, FILTER_VALIDATE_EMAIL) && strlen($c) <= 120; }

// URL pública del sistema para armar el enlace del correo. Mejor fijarla en .env (APP_URL) que deducirla de la petición.
function url_base(): string {
    $b = rtrim(cfg('APP_URL'), '/');
    if ($b !== '') return $b;
    $https = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off'; $port = (string)($_SERVER['SERVER_PORT'] ?? '80');
    return ($https ? 'https' : 'http') . '://' . ($_SERVER['SERVER_NAME'] ?? 'localhost') . (in_array($port, ['80', '443'], true) ? '' : ":$port")
         . rtrim(dirname(dirname($_SERVER['SCRIPT_NAME'] ?? '/api/index.php')), '/\\');
}
// Crea el enlace de un solo uso (solo se guarda su hash) y lo envía al correo del usuario.
function enviar_recuperacion(array $u): void {
    $min = max(5, min(120, (int)pm('RECUP_EXPIRA_MIN', '30')));
    $token = bin2hex(random_bytes(32));
    db()->prepare('UPDATE recuperacion_password SET usado_en = NOW() WHERE usuario_id = ? AND usado_en IS NULL')->execute([$u['id']]);   // el enlace anterior deja de servir
    db()->prepare('INSERT INTO recuperacion_password (usuario_id, token_hash, expira_en, ip) VALUES (?,?,DATE_ADD(NOW(), INTERVAL ? MINUTE),?)')
        ->execute([$u['id'], hash('sha256', $token), $min, $_SERVER['REMOTE_ADDR'] ?? null]);
    $enlace = url_base() . '/index.html#restablecer=' . $token;   // en el fragmento (#): no viaja al servidor ni queda en sus bitácoras
    $cuerpo = "Estimado(a) {$u['nombre_completo']},\n\nRecibimos una solicitud para restablecer la contraseña del usuario {$u['usuario']}.\n"
            . "Para crear una nueva contraseña abra este enlace (vigente $min minutos y de un solo uso):\n\n$enlace\n\n"
            . "Si usted no lo solicitó, ignore este mensaje: su contraseña no cambiará.";
    $modo = strtoupper(pm('MODO_ENVIO_CORREO', 'SIMULADO')); if (!in_array($modo, ['SIMULADO', 'SMTP', 'MAIL'], true)) $modo = 'SIMULADO';
    $smtp = null;
    if ($modo === 'SMTP') { $smtp = new Smtp(); if (!$smtp->conectar()) { error_log('[cobranza] recuperación: ' . $smtp->error); bitacora((int)$u['id'], 'RECUP_FALLIDA', 'SMTP no disponible'); return; } }
    [$est, $mot] = despachar_correo($smtp, $modo, (string)$u['correo'], 'Restablecer contraseña - Cobranza Puebla', $cuerpo);
    if ($smtp) $smtp->cerrar();
    if ($est === 'SIMULADO') error_log("[cobranza] MODO SIMULADO, no salió correo. Enlace de recuperación de {$u['usuario']}: $enlace");
    if ($est === 'FALLIDO') error_log('[cobranza] recuperación: ' . $mot);
    bitacora((int)$u['id'], $est === 'FALLIDO' ? 'RECUP_FALLIDA' : 'RECUP_ENVIADA', "$modo: $est");
}

function filtros_clientes(array $g): array {
    $w = ['1=1']; $p = [];
    if (($s = mb_substr(trim((string)($g['q'] ?? '')), 0, 100)) !== '') {
        $like = '%' . addcslashes($s, '%_\\') . '%';
        $w[] = '(v.rfc LIKE :a OR v.nombre_razon_social LIKE :b OR v.id = :c)';
        $p += [':a' => $like, ':b' => $like, ':c' => ctype_digit($s) ? (int)$s : 0];
    }
    if (($g['estatus'] ?? '') === '2,3') $w[] = 'v.estatus_id IN (2,3)';   // todos los morosos (RN-03)
    elseif (in_array($g['estatus'] ?? '', ['1', '2', '3'], true)) { $w[] = 'v.estatus_id = :e'; $p[':e'] = (int)$g['estatus']; }
    if (isset($g['max']) && is_numeric($g['max'])) { $w[] = 'v.monto_adeudado <= :mx'; $p[':mx'] = (float)$g['max']; }
    $lic = 'SELECT 1 FROM licencias l WHERE l.contribuyente_id = v.id AND ';
    $reg = $g['reg'] ?? '';
    if ($reg === 'activo')     $w[] = "NOT EXISTS ($lic (l.clausurada=1 OR l.suspendida=1))";
    if ($reg === 'suspendida') $w[] = "EXISTS ($lic l.suspendida=1)";
    if ($reg === 'clausurada') $w[] = "EXISTS ($lic l.clausurada=1)";
    return [implode(' AND ', $w), $p];
}

function plantilla_vars(array $d, string $t): string {
    return strtr($t, ['{nombre}' => $d['nombre_razon_social'], '{monto}' => '$' . number_format((float)$d['monto_adeudado'], 2) . ' MXN',
                      '{dias_vencido}' => $d['dias_vencido'] . ' días', '{linea_captura}' => (string)$d['linea_captura']]);
}

try {
    $r = $_GET['r'] ?? ''; $GRUPOS = grupos();
    switch ($r) {
        // ---------------- Autenticación (RF-01..05) ----------------
        case 'auth/login':
            $b = body(); $id = trim((string)($b['usuario'] ?? ''));
            $u = q1('SELECT * FROM usuarios WHERE (usuario=? OR correo=?) AND activo=1', [$id, $id]);
            if ($u && $u['bloqueado_hasta'] && strtotime($u['bloqueado_hasta']) > time())
                out(['error' => 'Cuenta bloqueada temporalmente por intentos fallidos. Intente más tarde.'], 429);
            if (!$u || !password_verify((string)($b['password'] ?? ''), $u['password_hash'] ?? '$2y$10$usesomesillystringforsalt.uAbCdEfGhIjKlMnOpQrStUvWxYz012')) {
                if ($u) {
                    // BUG-05: el contador se calcula en PHP (antes MySQL usaba el valor ya incrementado y bloqueaba en el 4.º intento)
                    $max = (int)pm('MAX_INTENTOS_LOGIN', '5');
                    $previos = ($u['bloqueado_hasta'] && strtotime($u['bloqueado_hasta']) <= time()) ? 0 : (int)$u['intentos_fallidos'];   // bloqueo vencido: se reinicia la cuenta
                    $nuevos = $previos + 1;
                    db()->prepare('UPDATE usuarios SET intentos_fallidos = ?, bloqueado_hasta = IF(? >= ?, DATE_ADD(NOW(), INTERVAL ? MINUTE), NULL) WHERE id=?')
                        ->execute([$nuevos, $nuevos, $max, (int)pm('BLOQUEO_MINUTOS', '15'), $u['id']]);
                }
                bitacora($u ? (int)$u['id'] : null, 'LOGIN_FALLIDO', 'Usuario: ' . mb_substr($id, 0, 60));
                out(['error' => 'Credenciales incorrectas'], 401);   // sin revelar cuál dato falló (RF-04)
            }
            out(abrir_sesion($u));
        case 'auth/me':
            $u = usuario_actual();
            // Sin sesión responde 200 con sin_sesion=true (así la consola del navegador no muestra un error rojo)
            if (!$u || time() - ($_SESSION['last'] ?? 0) > (int)pm('SESION_EXPIRA_MIN', '15') * 60) out(['sin_sesion' => true]);
            out($u + ['csrf' => $_SESSION['csrf']]);
        case 'auth/logout':
            if (!empty($_SESSION['uid']) && !hash_equals($_SESSION['csrf'] ?? '', $_SERVER['HTTP_X_CSRF_TOKEN'] ?? '')) out(['error' => 'Token de seguridad inválido'], 403);
            if (!empty($_SESSION['uid'])) bitacora((int)$_SESSION['uid'], 'LOGOUT');
            $_SESSION = []; session_destroy(); out(['ok' => true]);

        // ---------------- Recuperación de contraseña por correo (público) ----------------
        case 'auth/recuperar':
            $ip = $_SERVER['REMOTE_ADDR'] ?? ''; $id = mb_substr(trim((string)(body()['usuario'] ?? '')), 0, 120);
            // Misma respuesta exista o no la cuenta (no se revela qué usuarios hay)
            $resp = ['ok' => true, 'mensaje' => 'Si la cuenta existe y tiene un correo registrado, recibirá un enlace para restablecer su contraseña.'];
            if ((int)q1("SELECT COUNT(*) n FROM bitacora WHERE evento='RECUP_SOLICITADA' AND ip=? AND fecha > DATE_SUB(NOW(), INTERVAL 15 MINUTE)", [$ip])['n'] >= 5)
                out(['error' => 'Demasiadas solicitudes. Intente de nuevo en unos minutos.'], 429);
            bitacora(null, 'RECUP_SOLICITADA', 'Usuario: ' . mb_substr($id, 0, 60));
            if ($id === '') out($resp);
            $u = q1('SELECT id, usuario, nombre_completo, correo FROM usuarios WHERE (usuario=? OR correo=?) AND activo=1', [$id, $id]);
            if ($u && requiere_correo_valido((string)$u['correo'])
                && (int)q1('SELECT COUNT(*) n FROM recuperacion_password WHERE usuario_id=? AND creado_en > DATE_SUB(NOW(), INTERVAL 1 HOUR)', [$u['id']])['n'] < 3) {
                try { enviar_recuperacion($u); } catch (Throwable $e) { error_log('[cobranza] recuperación: ' . $e->getMessage()); }
            }
            out($resp);
        case 'auth/restablecer':
            $b = body(); $tok = (string)($b['token'] ?? ''); $n = (string)($b['nueva'] ?? ''); $ip = $_SERVER['REMOTE_ADDR'] ?? '';
            if ((int)q1("SELECT COUNT(*) n FROM bitacora WHERE evento='RECUP_INVALIDA' AND ip=? AND fecha > DATE_SUB(NOW(), INTERVAL 15 MINUTE)", [$ip])['n'] >= 10)
                out(['error' => 'Demasiados intentos. Intente de nuevo en unos minutos.'], 429);
            $r = preg_match('/^[a-f0-9]{64}$/', $tok)
                ? q1('SELECT rp.id, rp.usuario_id, u.usuario FROM recuperacion_password rp JOIN usuarios u ON u.id = rp.usuario_id
                      WHERE rp.token_hash=? AND rp.usado_en IS NULL AND rp.expira_en > NOW() AND u.activo=1', [hash('sha256', $tok)]) : null;
            if (!$r) { bitacora(null, 'RECUP_INVALIDA', 'Enlace inválido o vencido'); out(['error' => 'El enlace no es válido o ya venció. Solicite uno nuevo.'], 422); }
            if ($e = politica_password($n, $r['usuario'])) out(['error' => $e], 422);   // no consume el enlace: puede corregir y reintentar
            $pdo = db(); $pdo->beginTransaction();
            $uso = $pdo->prepare('UPDATE recuperacion_password SET usado_en = NOW() WHERE id = ? AND usado_en IS NULL'); $uso->execute([$r['id']]);
            if ($uso->rowCount() !== 1) { $pdo->rollBack(); out(['error' => 'El enlace no es válido o ya venció. Solicite uno nuevo.'], 422); }   // otro intento lo usó primero
            $pdo->prepare('UPDATE usuarios SET password_hash=?, debe_cambiar_password=0, intentos_fallidos=0, bloqueado_hasta=NULL WHERE id=?')->execute([password_hash($n, PASSWORD_DEFAULT), $r['usuario_id']]);
            $pdo->prepare('UPDATE recuperacion_password SET usado_en = NOW() WHERE usuario_id = ? AND usado_en IS NULL')->execute([$r['usuario_id']]);
            $pdo->commit(); bitacora((int)$r['usuario_id'], 'RECUP_COMPLETADA', 'Contraseña restablecida con enlace de correo');
            out(['ok' => true]);

        // ---------------- Dashboard (RF-06..08) ----------------
        case 'dashboard':
            auth('DASHBOARD'); if (!empty($_GET['forzar'])) db()->exec('CALL sp_recalcular_estatus(NULL)'); else refrescar_estatus();
            out([
                'kpi' => q1('SELECT * FROM vw_kpi_dashboard'),
                'licencias' => (int)q1('SELECT COUNT(*) n FROM licencias l JOIN contribuyentes c ON c.id = l.contribuyente_id WHERE c.activo = 1')['n'],
                'recaudacion' => q("SELECT DATE_FORMAT(r.fecha_emision,'%Y-%m') ym, SUM(r.monto) total FROM recibos r
                                    JOIN pagos p ON p.id = r.pago_id JOIN contribuyentes c ON c.id = p.contribuyente_id
                                    WHERE r.estado='EMITIDO' AND c.activo = 1 AND YEAR(r.fecha_emision)=YEAR(CURDATE()) GROUP BY 1 ORDER BY 1"),
                'cartera' => (float)q1("SELECT COALESCE(SUM(a.saldo),0) s FROM adeudos a JOIN contribuyentes c ON c.id = a.contribuyente_id
                        WHERE a.estado='VIGENTE' AND c.activo = 1")['s'],
            ]);

        // ---------------- Contribuyentes (RF-10..13) ----------------
        case 'contribuyentes':
            auth('CLIENTES'); refrescar_estatus();   // antes cualquier rol con sesión podía listar el padrón (TC-AUZ-02)
            [$w, $p] = filtros_clientes($_GET);
            $per = 25; $pag = max(1, (int)($_GET['page'] ?? 1)); $off = ($pag - 1) * $per;
            $total = (int)q1("SELECT COUNT(*) n FROM vw_contribuyentes_listado v WHERE $w", $p)['n'];
            $rows = q("SELECT v.*,
                  (SELECT MAX(l.clausurada) FROM licencias l WHERE l.contribuyente_id=v.id) AS clausurada,
                  (SELECT MAX(l.suspendida) FROM licencias l WHERE l.contribuyente_id=v.id) AS suspendida
                FROM vw_contribuyentes_listado v WHERE $w
                ORDER BY v.monto_adeudado DESC, v.nombre_razon_social LIMIT $per OFFSET $off", $p);
            out(['rows' => $rows, 'total' => $total, 'page' => $pag, 'pages' => max(1, (int)ceil($total / $per)),
                 'padron' => (int)q1('SELECT COUNT(*) n FROM contribuyentes WHERE activo = 1')['n']]);
        case 'contribuyente':
            auth('CLIENTES'); $id = (int)($_GET['id'] ?? 0);
            $c = q1('SELECT * FROM vw_contribuyentes_listado WHERE id=?', [$id]);
            if (!$c) out(['error' => 'Contribuyente no encontrado'], 404);
            out(['c' => $c,
                 'domicilio' => q1('SELECT colonia, calle, num_exterior, num_interior FROM contribuyentes WHERE id=?', [$id]),
                 'licencias' => q('SELECT l.registro_municipal, l.nombre_establecimiento, g.descripcion giro, l.clausurada, l.suspendida
                                   FROM licencias l JOIN giros g ON g.id=l.giro_id WHERE l.contribuyente_id=? ORDER BY l.id LIMIT 50', [$id]),
                 'adeudos' => q("SELECT a.id, a.linea_captura, a.saldo, a.fecha_vencimiento, cp.nombre concepto FROM adeudos a
                                 JOIN conceptos_pago cp ON cp.id=a.concepto_id WHERE a.contribuyente_id=? AND a.estado='VIGENTE'
                                 ORDER BY a.fecha_vencimiento LIMIT 50", [$id]),
                 'pagos' => q('SELECT folio, fecha_emision, monto, estado_recibo, forma_pago FROM vw_historial_cobros
                               WHERE contribuyente_id=? ORDER BY fecha_emision DESC, recibo_id DESC LIMIT 10', [$id])]);

        // ---------------- Caja (RF-16..20) ----------------
        case 'pagos':
            auth('CAJA'); $s = '%' . addcslashes(trim($_GET['q'] ?? ''), '%_\\') . '%';
            out(['rows' => q('SELECT recibo_id, folio, estado_recibo, fecha_emision, nombre_razon_social, concepto, forma_pago, monto
                              FROM vw_historial_cobros WHERE folio LIKE :a OR nombre_razon_social LIKE :b OR rfc LIKE :c
                              ORDER BY fecha_emision DESC, recibo_id DESC LIMIT 50', [':a' => $s, ':b' => $s, ':c' => $s]),
                 'hoy' => (float)q1("SELECT COALESCE(SUM(monto),0) t FROM vw_historial_cobros
                                     WHERE estado_recibo='EMITIDO' AND DATE(fecha_emision)=CURDATE()")['t'],
                 'formas' => q('SELECT id, nombre FROM formas_pago ORDER BY id')]);
        case 'pagos/buscar':   // la caja solo necesita RFC y nombre, no el padrón completo
            auth('CAJA'); $s = '%' . addcslashes(mb_substr(trim($_GET['q'] ?? ''), 0, 100), '%_\\') . '%';
            out(q('SELECT id, rfc, nombre_razon_social FROM vw_contribuyentes_listado WHERE rfc LIKE :a OR nombre_razon_social LIKE :b ORDER BY nombre_razon_social LIMIT 15', [':a' => $s, ':b' => $s]));
        case 'pagos/cancelar':   // BUG-08: usa sp_cancelar_recibo (motivo obligatorio, revierte el adeudo, bitácora)
            $u = auth('CAJA'); $b = body(); $motivo = trim((string)($b['motivo'] ?? ''));
            if (mb_strlen($motivo) < 10) out(['error' => 'Escriba el motivo de la cancelación (mínimo 10 caracteres).'], 422);
            $h = q1('SELECT recibo_id FROM vw_historial_cobros WHERE folio=?', [(string)($b['folio'] ?? '')]);
            if (!$h) out(['error' => 'Recibo no encontrado'], 404);
            db()->prepare('CALL sp_cancelar_recibo(?,?,?)')->execute([$h['recibo_id'], mb_substr($motivo, 0, 255), $u['id']]);
            out(['ok' => true]);
        case 'pagos/adeudos':
            auth('CAJA');
            out(q("SELECT a.id, a.linea_captura, a.saldo, a.fecha_vencimiento, cp.nombre concepto FROM adeudos a
                   JOIN conceptos_pago cp ON cp.id=a.concepto_id WHERE a.contribuyente_id=? AND a.estado='VIGENTE'
                   ORDER BY a.fecha_vencimiento", [(int)($_GET['cid'] ?? 0)]));
        case 'pagos/registrar':
            $u = auth('CAJA'); $b = body();
            $st = db()->prepare('CALL sp_registrar_pago(?,?,?,?,?,@folio)');   // pago + recibo + saldo + estatus, en una transacción
            $st->execute([(int)($b['adeudo_id'] ?? 0), number_format((float)($b['monto'] ?? 0), 2, '.', ''),
                          (int)($b['forma_pago_id'] ?? 0), $u['id'], substr((string)($b['token'] ?? ''), 0, 40) ?: null]);
            $st->closeCursor();
            $folio = q1('SELECT @folio AS f')['f'];
            $_GET['folio'] = $folio;   // sigue al caso 'recibo' con el folio recién creado
        case 'recibo':
            auth('CAJA');
            $h = q1('SELECT * FROM vw_historial_cobros WHERE folio=?', [$_GET['folio'] ?? '']);
            if (!$h) out(['error' => 'Recibo no encontrado'], 404);
            $h['sello'] = substr(hash_hmac('sha256', $h['folio'] . '|' . $h['monto'] . '|' . $h['fecha_emision'], app_key()), 0, 32);
            out($h);

        // ---------------- Notificación masiva (RF-22..29) ----------------
        case 'notificaciones':
            auth('NOTIFICACIONES'); refrescar_estatus(); $g = []; $m = [];
            foreach ($GRUPOS as $k => [$cond]) {
                $g[$k] = q1("SELECT COUNT(*) n, COALESCE(SUM(correo_valido=1),0) validos FROM vw_destinatarios_cobranza WHERE $cond");
                $m[$k] = q1("SELECT nombre_razon_social, monto_adeudado, dias_vencido, linea_captura FROM vw_destinatarios_cobranza
                             WHERE $cond AND correo_valido=1 ORDER BY dias_vencido DESC LIMIT 1");
            }
            out(['grupos' => $g, 'muestras' => $m, 'modo' => pm('MODO_ENVIO_CORREO', 'SIMULADO'),
                 'umbrales' => ['critica' => (int)pm('UMBRAL_DIAS_CRITICA', '60'), 'alerta' => (int)pm('UMBRAL_DIAS_ALERTA', '90')],
                 'campanas' => q("SELECT id, creada_en, segmento, modo, estado, total_destinatarios, total_enviados, total_simulados, total_fallidos, total_omitidos
                                  FROM campanas_envio ORDER BY id DESC LIMIT 8"),
                 'plantillas' => q('SELECT id, nombre, asunto, cuerpo FROM plantillas_correo WHERE activa=1 ORDER BY id')]);
        case 'notificaciones/enviar':
            // BUG-09/04: aquí solo se crea la campaña y la cola; los correos salen por lotes en notificaciones/procesar (con progreso real)
            $u = auth('NOTIFICACIONES'); $b = body();
            if (empty($b['confirmado'])) out(['error' => 'Se requiere confirmación explícita del envío (RN-09)'], 422);
            $pl = q1('SELECT * FROM plantillas_correo WHERE id=?', [(int)($b['plantilla_id'] ?? 0)]);
            if (!$pl || !isset($GRUPOS[$b['grupo'] ?? ''])) out(['error' => 'Datos de envío inválidos'], 422);
            // El texto que el usuario editó en pantalla es el que se envía (antes se ignoraba y se usaba la plantilla guardada)
            $asunto = trim((string)($b['asunto'] ?? '')) ?: $pl['asunto']; $cuerpo = trim((string)($b['cuerpo'] ?? '')) ?: $pl['cuerpo'];
            if (mb_strlen($asunto) > 200 || mb_strlen($cuerpo) > 5000) out(['error' => 'El asunto o el mensaje son demasiado largos.'], 422);
            [$cond, $seg] = $GRUPOS[$b['grupo']]; $modo = strtoupper(pm('MODO_ENVIO_CORREO', 'SIMULADO'));
            if (!in_array($modo, ['SIMULADO', 'SMTP', 'MAIL'], true)) $modo = 'SIMULADO';
            $dest = q("SELECT contribuyente_id, adeudo_id, correo, correo_valido FROM vw_destinatarios_cobranza WHERE $cond");
            $pdo = db(); $pdo->beginTransaction();
            $pdo->prepare('INSERT INTO campanas_envio (plantilla_id, usuario_id, segmento, total_destinatarios, confirmado_en, asunto, cuerpo, modo, estado) VALUES (?,?,?,?,NOW(),?,?,?,?)')
                ->execute([$pl['id'], $u['id'], $seg, count($dest), $asunto, $cuerpo, $modo, 'EN_PROCESO']);
            $cid = (int)$pdo->lastInsertId();
            $ins = $pdo->prepare('INSERT INTO envios_correo (campana_id, contribuyente_id, adeudo_id, correo_destino, estado, motivo) VALUES (?,?,?,?,?,?)');
            $omit = 0;
            foreach ($dest as $d) {
                if ((int)$d['correo_valido']) $ins->execute([$cid, $d['contribuyente_id'], $d['adeudo_id'], $d['correo'], 'PENDIENTE', null]);
                else { $omit++; $ins->execute([$cid, $d['contribuyente_id'], $d['adeudo_id'], $d['correo'], 'OMITIDO', 'Correo electrónico inválido o ausente (RN-08)']); }
            }
            $pdo->commit();
            bitacora((int)$u['id'], 'ENVIO_MASIVO', "Campaña $cid creada ($modo): " . count($dest) . " destinatarios, $omit omitidos");
            out(['campana_id' => $cid, 'total' => count($dest), 'modo' => $modo]);
        case 'notificaciones/procesar':
            $u = auth('NOTIFICACIONES'); $b = body(); $cid = (int)($b['campana_id'] ?? 0);
            $c = q1('SELECT * FROM campanas_envio WHERE id=?', [$cid]);
            if (!$c) out(['error' => 'Campaña no encontrada'], 404);
            if (!empty($b['reintentar'])) db()->prepare("UPDATE envios_correo SET estado='PENDIENTE', motivo=NULL WHERE campana_id=? AND estado='FALLIDO'")->execute([$cid]);
            if (!q1('SELECT GET_LOCK(?, 0) l', ["cobranza_campana_$cid"])['l']) out(['error' => 'La campaña ya se está procesando'], 409);
            set_time_limit(110);
            try {
                $lote = max(1, min(100, (int)pm('ENVIO_LOTE', '25')));
                $pend = q("SELECT e.id, e.correo_destino, d.nombre_razon_social, d.monto_adeudado, d.dias_vencido, d.linea_captura
                           FROM envios_correo e LEFT JOIN vw_destinatarios_cobranza d ON d.contribuyente_id = e.contribuyente_id
                           WHERE e.campana_id=? AND e.estado='PENDIENTE' ORDER BY e.id LIMIT $lote", [$cid]);
                $smtp = null; $modo = $c['modo'];
                if ($pend && $modo === 'SMTP') { $smtp = new Smtp(); if (!$smtp->conectar()) { $errSmtp = $smtp->error; $smtp = null; } }
                $upd = db()->prepare('UPDATE envios_correo SET estado=?, motivo=?, fecha_envio=? WHERE id=?');
                foreach ($pend as $d) {
                    if ($d['nombre_razon_social'] === null) { $upd->execute(['OMITIDO', 'El contribuyente ya no tiene adeudo vigente', null, $d['id']]); continue; }
                    [$est, $mot] = ($modo === 'SMTP' && !$smtp) ? ['FALLIDO', $errSmtp ?? 'Sin conexión SMTP']
                        : despachar_correo($smtp, $modo, $d['correo_destino'], plantilla_vars($d, $c['asunto']), plantilla_vars($d, $c['cuerpo']));
                    $upd->execute([$est, $mot, $est === 'FALLIDO' ? null : date('Y-m-d H:i:s'), $d['id']]);
                }
                if ($smtp) $smtp->cerrar();
                $n = ['PENDIENTE' => 0, 'ENVIADO' => 0, 'SIMULADO' => 0, 'FALLIDO' => 0, 'OMITIDO' => 0];
                foreach (q('SELECT estado, COUNT(*) n FROM envios_correo WHERE campana_id=? GROUP BY estado', [$cid]) as $x) $n[$x['estado']] = (int)$x['n'];
                $fin = $n['PENDIENTE'] === 0;
                db()->prepare('UPDATE campanas_envio SET total_enviados=?, total_simulados=?, total_fallidos=?, total_omitidos=?, estado=? WHERE id=?')
                    ->execute([$n['ENVIADO'], $n['SIMULADO'], $n['FALLIDO'], $n['OMITIDO'], $fin ? 'COMPLETADA' : 'EN_PROCESO', $cid]);
                if ($fin && $c['estado'] !== 'COMPLETADA') bitacora((int)$u['id'], 'ENVIO_MASIVO', "Campaña $cid terminada: {$n['ENVIADO']} enviados, {$n['SIMULADO']} simulados, {$n['FALLIDO']} fallidos, {$n['OMITIDO']} omitidos");
            } finally { q1('SELECT RELEASE_LOCK(?) r', ["cobranza_campana_$cid"]); }
            out(['campana_id' => $cid, 'modo' => $modo, 'total' => (int)$c['total_destinatarios'], 'terminada' => $fin] + $n);
        case 'notificaciones/prueba':   // verifica la configuración SMTP enviando un correo a la dirección indicada
            $u = auth('NOTIFICACIONES'); $para = trim((string)(body()['correo'] ?? $u['correo'] ?? ''));
            if (!requiere_correo_valido($para)) out(['error' => 'Escriba un correo válido para la prueba.'], 422);
            $modo = strtoupper(pm('MODO_ENVIO_CORREO', 'SIMULADO')); $smtp = null;
            if ($modo === 'SMTP') { $smtp = new Smtp(); if (!$smtp->conectar()) out(['error' => 'SMTP: ' . $smtp->error], 422); }
            [$est, $mot] = despachar_correo($smtp, $modo, $para, 'Prueba de correo - Cobranza Puebla', 'Si recibe este mensaje, el envío de correos está configurado correctamente.');
            if ($smtp) $smtp->cerrar();
            out(['estado' => $est, 'motivo' => $mot, 'modo' => $modo]);

        // ---------------- Alta de contribuyentes (BUG-07) ----------------
        case 'contribuyentes/crear':
            $u = auth('CLIENTES'); $b = body();
            $rfc = strtoupper(preg_replace('/\s+/', '', (string)($b['rfc'] ?? ''))); $nom = trim(preg_replace('/\s+/u', ' ', (string)($b['nombre'] ?? '')));
            $correo = strtolower(trim((string)($b['correo'] ?? '')));
            if (!preg_match('/^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$/u', $rfc)) out(['error' => 'RFC inválido (12 caracteres persona moral, 13 persona física).'], 422);
            if ($nom === '' || mb_strlen($nom) > 150) out(['error' => 'Escriba el nombre o razón social (máximo 150 caracteres).'], 422);
            if ($correo !== '' && !requiere_correo_valido($correo)) out(['error' => 'El correo electrónico no es válido.'], 422);
            $carga = q1('SELECT id FROM cargas WHERE activa = 1 ORDER BY id DESC LIMIT 1'); if (!$carga) out(['error' => 'No hay una carga de padrón activa.'], 409);
            if (q1('SELECT id FROM contribuyentes WHERE rfc=? AND carga_id=?', [$rfc, $carga['id']])) out(['error' => 'Ya existe un contribuyente con ese RFC.'], 409);
            $monto = (float)($b['monto'] ?? 0); $venc = (string)($b['vencimiento'] ?? '');
            if ($monto < 0 || $monto > 99999999) out(['error' => 'El monto adeudado no es válido.'], 422);
            if ($monto > 0 && !preg_match('/^\d{4}-\d{2}-\d{2}$/', $venc)) out(['error' => 'Indique la fecha de vencimiento del adeudo.'], 422);
            $t = fn($k, $n) => ($v = mb_substr(trim((string)($b[$k] ?? '')), 0, $n)) === '' ? null : $v;
            $pdo = db(); $pdo->beginTransaction();
            $pdo->prepare('INSERT INTO contribuyentes (rfc, tipo_persona, nombre_razon_social, correo, colonia, calle, num_exterior, estatus_id, carga_id, activo) VALUES (?,?,?,?,?,?,?,1,?,1)')
                ->execute([$rfc, strlen($rfc) === 13 ? 'FISICA' : 'MORAL', $nom, $correo ?: null, $t('colonia', 100), $t('calle', 120), $t('num_exterior', 30), $carga['id']]);
            $nid = (int)$pdo->lastInsertId();
            if ($monto > 0) {
                $pdo->prepare('INSERT INTO adeudos (contribuyente_id, concepto_id, linea_captura, ejercicio, monto_original, saldo, fecha_emision, fecha_vencimiento, estado, carga_id) VALUES (?,1,?,?,?,?,CURDATE(),?,\'VIGENTE\',?)')
                    ->execute([$nid, 'LC' . strtoupper(bin2hex(random_bytes(9))), (int)substr($venc, 0, 4), number_format($monto, 2, '.', ''), number_format($monto, 2, '.', ''), $venc, $carga['id']]);
                $pdo->exec('CALL sp_recalcular_estatus(' . $nid . ')');
            }
            bitacora((int)$u['id'], 'CONTRIBUYENTE', "Alta de $rfc (id $nid)");
            $pdo->commit(); out(['id' => $nid]);

        // ---------------- Perfil y alertas (BUG-06) ----------------
        case 'perfil/password':
            $u = auth(); $b = body();
            $fila = q1('SELECT password_hash FROM usuarios WHERE id=?', [$u['id']]);
            if (!password_verify((string)($b['actual'] ?? ''), $fila['password_hash'])) out(['error' => 'La contraseña actual no es correcta.'], 422);
            $n = (string)($b['nueva'] ?? '');
            if ($e = politica_password($n, $u['usuario'])) out(['error' => $e], 422);
            if (password_verify($n, $fila['password_hash'])) out(['error' => 'La nueva contraseña debe ser distinta de la actual.'], 422);
            db()->prepare('UPDATE usuarios SET password_hash=?, debe_cambiar_password=0 WHERE id=?')->execute([password_hash($n, PASSWORD_DEFAULT), $u['id']]);
            bitacora((int)$u['id'], 'CAMBIO_PASSWORD'); out(['ok' => true]);
        case 'alertas':   // contenido real para la campana del encabezado
            $u = auth(); $mod = $u['modulos']; $a = [];
            if (array_intersect(['DASHBOARD', 'NOTIFICACIONES', 'CLIENTES'], $mod)) {
                $k = q1("SELECT COUNT(*) n, COALESCE(SUM(a.s),0) m FROM contribuyentes c JOIN (SELECT contribuyente_id, SUM(saldo) s FROM adeudos WHERE estado='VIGENTE' GROUP BY contribuyente_id) a ON a.contribuyente_id=c.id WHERE c.activo=1 AND c.estatus_id=3");
                if ($k['n'] > 0) $a[] = ['nivel' => 'alta', 'texto' => "{$k['n']} contribuyentes en alerta de requerimiento (adeudo total $" . number_format((float)$k['m'], 2) . ')', 'ir' => 'clientes:3'];
            }
            if (in_array('NOTIFICACIONES', $mod, true)) {
                $p = q1("SELECT COUNT(*) n FROM campanas_envio WHERE estado='EN_PROCESO'")['n'];
                if ($p > 0) $a[] = ['nivel' => 'media', 'texto' => "$p campaña(s) de envío sin terminar", 'ir' => 'envio'];
                $f = q1("SELECT COUNT(*) n FROM envios_correo e JOIN campanas_envio c ON c.id=e.campana_id WHERE e.estado='FALLIDO' AND c.id=(SELECT MAX(id) FROM campanas_envio)")['n'];
                if ($f > 0) $a[] = ['nivel' => 'media', 'texto' => "$f correos fallidos en la última campaña", 'ir' => 'envio'];
                if (pm('MODO_ENVIO_CORREO', 'SIMULADO') === 'SIMULADO') $a[] = ['nivel' => 'info', 'texto' => 'El envío de correos está en modo SIMULADO: no sale ningún correo real', 'ir' => 'envio'];
            }
            if (in_array('USUARIOS', $mod, true)) {
                $b = q1('SELECT COUNT(*) n FROM usuarios WHERE bloqueado_hasta > NOW()')['n'];
                if ($b > 0) $a[] = ['nivel' => 'media', 'texto' => "$b cuenta(s) bloqueada(s) por intentos fallidos", 'ir' => 'usuarios'];
                $c = q1('SELECT COUNT(*) n FROM usuarios WHERE debe_cambiar_password=1 AND activo=1')['n'];
                if ($c > 0) $a[] = ['nivel' => 'info', 'texto' => "$c usuario(s) aún no cambian su contraseña inicial", 'ir' => 'usuarios'];
            }
            if (in_array('CAJA', $mod, true)) $a[] = ['nivel' => 'info', 'texto' => 'Cobrado hoy: $' . number_format((float)q1("SELECT COALESCE(SUM(monto),0) t FROM vw_historial_cobros WHERE estado_recibo='EMITIDO' AND DATE(fecha_emision)=CURDATE()")['t'], 2), 'ir' => 'pagos'];
            out($a);

        // ---------------- Gestión de usuarios (BUG-02). "Eliminar" = desactivar: el usuario de BD no tiene DELETE y la bitácora conserva el historial ----------------
        case 'usuarios':
            auth('USUARIOS');
            out(['rows' => q('SELECT u.id, u.usuario, u.nombre_completo, u.correo, u.rol_id, r.nombre AS rol, u.activo, u.ultimo_acceso, u.debe_cambiar_password,
                                     (u.bloqueado_hasta IS NOT NULL AND u.bloqueado_hasta > NOW()) AS bloqueado
                              FROM usuarios u JOIN roles r ON r.id=u.rol_id ORDER BY u.activo DESC, u.usuario'),
                 'roles' => q('SELECT id, nombre FROM roles ORDER BY id')]);
        case 'usuarios/crear':
            $u = auth('USUARIOS'); $b = body();
            $us = strtolower(trim((string)($b['usuario'] ?? ''))); $nom = trim((string)($b['nombre_completo'] ?? '')); $cor = strtolower(trim((string)($b['correo'] ?? '')));
            if (!preg_match('/^[a-z0-9._-]{3,40}$/', $us)) out(['error' => 'Usuario: 3 a 40 caracteres (letras minúsculas, números, punto, guion).'], 422);
            if ($nom === '' || mb_strlen($nom) > 120) out(['error' => 'Escriba el nombre completo.'], 422);
            if (!requiere_correo_valido($cor)) out(['error' => 'Escriba un correo válido.'], 422);
            if (!q1('SELECT id FROM roles WHERE id=?', [(int)($b['rol_id'] ?? 0)])) out(['error' => 'Rol inválido.'], 422);
            if (q1('SELECT id FROM usuarios WHERE usuario=? OR correo=?', [$us, $cor])) out(['error' => 'Ya existe un usuario con ese nombre o correo.'], 409);
            $tmp = pass_temporal();
            db()->prepare('INSERT INTO usuarios (usuario, nombre_completo, correo, password_hash, rol_id, debe_cambiar_password) VALUES (?,?,?,?,?,1)')
                ->execute([$us, $nom, $cor, password_hash($tmp, PASSWORD_DEFAULT), (int)$b['rol_id']]);
            bitacora((int)$u['id'], 'USUARIO_CREADO', $us); out(['ok' => true, 'password_temporal' => $tmp]);   // se muestra una sola vez
        case 'usuarios/editar':
            $u = auth('USUARIOS'); $b = body(); $id = (int)($b['id'] ?? 0);
            $t = q1('SELECT * FROM usuarios WHERE id=?', [$id]); if (!$t) out(['error' => 'Usuario no encontrado'], 404);
            $nom = trim((string)($b['nombre_completo'] ?? '')); $cor = strtolower(trim((string)($b['correo'] ?? ''))); $rol = (int)($b['rol_id'] ?? 0);
            if ($nom === '' || mb_strlen($nom) > 120 || !requiere_correo_valido($cor)) out(['error' => 'Nombre o correo inválidos.'], 422);
            if (!q1('SELECT id FROM roles WHERE id=?', [$rol])) out(['error' => 'Rol inválido.'], 422);
            if ($id === (int)$u['id'] && $rol !== (int)$t['rol_id']) out(['error' => 'No puede cambiar su propio rol.'], 422);
            if (q1('SELECT id FROM usuarios WHERE correo=? AND id<>?', [$cor, $id])) out(['error' => 'Ese correo ya lo usa otro usuario.'], 409);
            db()->prepare('UPDATE usuarios SET nombre_completo=?, correo=?, rol_id=? WHERE id=?')->execute([$nom, $cor, $rol, $id]);
            bitacora((int)$u['id'], 'USUARIO_EDITADO', $t['usuario']); out(['ok' => true]);
        case 'usuarios/estado':   // desactivar / reactivar
            $u = auth('USUARIOS'); $b = body(); $id = (int)($b['id'] ?? 0); $act = !empty($b['activo']) ? 1 : 0;
            $t = q1('SELECT * FROM usuarios WHERE id=?', [$id]); if (!$t) out(['error' => 'Usuario no encontrado'], 404);
            if ($id === (int)$u['id'] && !$act) out(['error' => 'No puede desactivar su propia cuenta.'], 422);
            db()->prepare('UPDATE usuarios SET activo=? WHERE id=?')->execute([$act, $id]);
            bitacora((int)$u['id'], $act ? 'USUARIO_ACTIVADO' : 'USUARIO_DESACTIVADO', $t['usuario']); out(['ok' => true]);
        case 'usuarios/restablecer':   // contraseña temporal + desbloqueo
            $u = auth('USUARIOS'); $id = (int)(body()['id'] ?? 0);
            $t = q1('SELECT * FROM usuarios WHERE id=?', [$id]); if (!$t) out(['error' => 'Usuario no encontrado'], 404);
            $tmp = pass_temporal();
            db()->prepare('UPDATE usuarios SET password_hash=?, debe_cambiar_password=1, intentos_fallidos=0, bloqueado_hasta=NULL WHERE id=?')->execute([password_hash($tmp, PASSWORD_DEFAULT), $id]);
            bitacora((int)$u['id'], 'PASSWORD_RESTABLECIDA', $t['usuario']); out(['ok' => true, 'password_temporal' => $tmp]);

        // ---------------- Carga del padrón desde Excel ----------------
        case 'carga/importar':
            $u = auth('CARGA'); require __DIR__ . '/carga.php'; out(importar_excel($u, body()));
        case 'carga/historial':
            auth('CARGA');
            out(q('SELECT c.id, c.nombre_archivo, c.fecha, c.contribuyentes, c.licencias, c.rechazadas, c.activa, u.nombre_completo AS usuario
                   FROM cargas c JOIN usuarios u ON u.id = c.usuario_id ORDER BY c.id DESC LIMIT 20'));
        case 'carga/activar':   // restaura una carga anterior como la única visible
            $u = auth('CARGA'); $id = (int)(body()['id'] ?? 0);
            if (!q1('SELECT id FROM cargas WHERE id = ?', [$id])) out(['error' => 'Carga no encontrada'], 404);
            $pdo = db(); $pdo->beginTransaction();
            $pdo->prepare('UPDATE contribuyentes SET activo = (carga_id = ?) WHERE id > 0')->execute([$id]);
            $pdo->exec('UPDATE cargas SET activa = 0 WHERE id > 0');
            $pdo->prepare('UPDATE cargas SET activa = 1 WHERE id = ?')->execute([$id]);
            $pdo->exec('CALL sp_recalcular_estatus(NULL)');
            bitacora((int)$u['id'], 'CARGA_EXCEL', "Carga $id restaurada");
            $pdo->commit(); out(['ok' => true]);

        default: out(['error' => 'Ruta no encontrada'], 404);
    }
} catch (Throwable $e) {
    if (isset($pdo) && $pdo->inTransaction()) $pdo->rollBack();
    $negocio = $e instanceof PDOException && ($e->errorInfo[0] ?? '') === '45000';   // SIGNAL de los procedimientos
    if (!$negocio) error_log('[cobranza] ' . $e->getMessage());
    out(['error' => $negocio ? $e->errorInfo[2] : 'Error interno del servidor'], $negocio ? 422 : 500);
}
