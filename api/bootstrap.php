<?php
declare(strict_types=1);
// Conexión a MySQL, sesión y utilidades. Credenciales en .env (RS-08), nunca en el código.
$ENV = @parse_ini_file(__DIR__ . '/../.env') ?: [];
function cfg(string $k, string $d = ''): string { global $ENV; return (string)($ENV[$k] ?? $d); }

header('Content-Type: application/json; charset=utf-8');
header('X-Content-Type-Options: nosniff'); header('Cache-Control: no-store'); header('Referrer-Policy: same-origin');
ini_set('session.use_strict_mode', '1');
session_set_cookie_params(['httponly' => true, 'samesite' => 'Lax', 'secure' => !empty($_SERVER['HTTPS'])]);
session_start();

function db(): PDO {
    static $pdo = null;
    if (!$pdo) {
        $dsn = 'mysql:host=' . cfg('DB_HOST', '127.0.0.1') . ';port=' . cfg('DB_PORT', '3306')
             . ';dbname=' . cfg('DB_NAME', 'cobranza_puebla') . ';charset=utf8mb4';
        $pdo = new PDO($dsn, cfg('DB_USER', 'root'), cfg('DB_PASS', ''), [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
    }
    return $pdo;
}
function q(string $sql, array $p = []): array { $s = db()->prepare($sql); $s->execute($p); return $s->fetchAll(); }
function q1(string $sql, array $p = []): ?array { $r = q($sql, $p); return $r[0] ?? null; }
function pm(string $k, string $d = ''): string { $r = q1('SELECT valor FROM parametros_sistema WHERE clave=?', [$k]); return $r ? $r['valor'] : $d; }
// BUG-10: la clave de los sellos nunca puede ser la de ejemplo. Si .env no trae una válida, se genera una aleatoria y se guarda en storage/app.key
function app_key(): string {
    $k = cfg('APP_KEY');
    if (strlen($k) >= 32 && strpos($k, 'cambie-esta') === false) return $k;
    $dir = __DIR__ . '/../storage'; $f = $dir . '/app.key';
    if (!is_file($f)) {
        if (!is_dir($dir)) @mkdir($dir, 0775, true);
        @file_put_contents($f . '.tmp', bin2hex(random_bytes(32))); @rename($f . '.tmp', $f);
    }
    $k = is_file($f) ? trim((string)file_get_contents($f)) : '';
    if (strlen($k) < 32) out(['error' => 'Configure APP_KEY en .env (mínimo 32 caracteres) o permita escribir en la carpeta storage'], 500);
    return $k;
}
function out($data, int $code = 200): void { http_response_code($code); echo json_encode($data, JSON_UNESCAPED_UNICODE); exit; }
function body(): array { return json_decode(file_get_contents('php://input') ?: '[]', true) ?: []; }
function bitacora(?int $uid, string $evento, string $detalle = ''): void {
    db()->prepare('INSERT INTO bitacora (usuario_id, evento, detalle, ip) VALUES (?,?,?,?)')
        ->execute([$uid, $evento, mb_substr($detalle, 0, 500), $_SERVER['REMOTE_ADDR'] ?? null]);
}
function usuario_actual(): ?array {
    if (empty($_SESSION['uid'])) return null;
    $u = q1('SELECT u.id, u.usuario, u.nombre_completo, u.correo, u.debe_cambiar_password, r.clave AS rol, r.nombre AS rol_nombre, u.rol_id
             FROM usuarios u JOIN roles r ON r.id = u.rol_id WHERE u.id=? AND u.activo=1', [$_SESSION['uid']]);
    if (!$u) return null;
    $u['modulos'] = array_column(q('SELECT m.clave FROM rol_modulo rm JOIN modulos m ON m.id=rm.modulo_id WHERE rm.rol_id=?', [$u['rol_id']]), 'clave');
    return $u;
}
// Exige sesión vigente (RS-02), token CSRF en POST y permiso por módulo (RS-03)
function auth(?string $modulo = null): array {
    if (empty($_SESSION['uid'])) out(['error' => 'No autenticado'], 401);
    $min = (int)pm('SESION_EXPIRA_MIN', '15');
    if (time() - ($_SESSION['last'] ?? 0) > $min * 60) { session_destroy(); out(['error' => 'Sesión expirada por inactividad'], 401); }
    $_SESSION['last'] = time();
    if ($_SERVER['REQUEST_METHOD'] === 'POST' && !hash_equals($_SESSION['csrf'] ?? '', $_SERVER['HTTP_X_CSRF_TOKEN'] ?? ''))
        out(['error' => 'Token de seguridad inválido'], 403);
    $u = usuario_actual();
    if (!$u) out(['error' => 'No autenticado'], 401);
    if ($modulo && !in_array($modulo, $u['modulos'], true)) out(['error' => 'No tiene permiso para esta acción'], 403);
    return $u;
}
function abrir_sesion(array $u): array {
    session_regenerate_id(true);
    $_SESSION = ['uid' => (int)$u['id'], 'last' => time(), 'csrf' => bin2hex(random_bytes(16))];
    db()->prepare('UPDATE usuarios SET intentos_fallidos=0, bloqueado_hasta=NULL, ultimo_acceso=NOW() WHERE id=?')->execute([$u['id']]);
    bitacora((int)$u['id'], 'LOGIN_OK', 'Inicio de sesión');
    return usuario_actual() + ['csrf' => $_SESSION['csrf']];
}
// Respaldo del evento de MySQL: recalcula el estatus de morosidad una vez al día
// aunque el programador de eventos no haya corrido (por ejemplo, con la laptop apagada).
function refrescar_estatus(): void {
    $hoy = q1('SELECT CURDATE() AS d')['d'];
    if (pm('ULTIMO_RECALCULO', '') === $hoy) return;
    db()->exec('CALL sp_recalcular_estatus(NULL)');
    db()->prepare("INSERT INTO parametros_sistema (clave, valor, descripcion) VALUES ('ULTIMO_RECALCULO', ?, 'Fecha del último recálculo automático de estatus')
                   ON DUPLICATE KEY UPDATE valor = VALUES(valor)")->execute([$hoy]);
}
