<?php
declare(strict_types=1);
// Importa las filas leídas del Excel (el navegador las convierte a JSON) y deja esa carga como la activa.

function cx_t($v): ?string { $s = trim((string)preg_replace('/\s+/u', ' ', (string)($v ?? ''))); return $s === '' ? null : $s; }
function cx_int($v): ?int { $s = cx_t($v); return ($s !== null && preg_match('/^\d+(\.0+)?$/', $s)) ? (int)$s : null; }
function cx_cut(?string $s, int $n): ?string { return $s === null ? null : mb_substr($s, 0, $n); }
function cx_fecha($v): ?string {
    $s = cx_t($v); if ($s === null) return null;
    if (preg_match('/^(\d{4})(\d{2})(\d{2})$/', $s, $m) && (int)$m[1] > 1900 && checkdate((int)$m[2], (int)$m[3], (int)$m[1])) return "$m[1]-$m[2]-$m[3]";
    if (preg_match('/^(\d{4})-(\d{2})-(\d{2})/', $s, $m) && checkdate((int)$m[2], (int)$m[3], (int)$m[1])) return "$m[1]-$m[2]-$m[3]";
    if (preg_match('#^(\d{1,2})/(\d{1,2})/(\d{4})$#', $s, $m) && checkdate((int)$m[2], (int)$m[1], (int)$m[3])) return sprintf('%04d-%02d-%02d', $m[3], $m[2], $m[1]);
    if (preg_match('/^\d{5}(\.\d+)?$/', $s) && (float)$s > 20000 && (float)$s < 80000) return gmdate('Y-m-d', (int)(((float)$s - 25569) * 86400));   // fecha serial de Excel
    return null;
}
function cx_folio($v): ?string { $s = cx_t($v); return ($s === null || trim($s, '0') === '') ? null : mb_substr($s, 0, 30); }

function importar_excel(array $u, array $b): array {
    set_time_limit(180);
    $rows = $b['rows'] ?? [];
    if (!is_array($rows) || !$rows) out(['error' => 'El archivo no contiene filas para importar.'], 422);
    $monto0 = (float)pm('MONTO_REFRENDO_DEFAULT', '5000');
    $venc0  = cx_fecha(pm('FECHA_VENCIMIENTO_DEFAULT', date('Y') . '-03-31')) ?? date('Y') . '-03-31';

    // 1) Validación fila por fila (las inválidas se reportan, no se importan)
    $ok = []; $rech = []; $regs = []; $folios = [];
    foreach ($rows as $r) {
        $fila = (int)($r['_fila'] ?? 0);
        $rfc = strtoupper((string)preg_replace('/\s+/', '', (string)($r['rfc'] ?? '')));
        $reg = cx_int($r['reg'] ?? null); $folio = cx_int($r['folio'] ?? null);
        $nombre = cx_t($r['nombre'] ?? null); $colId = cx_int($r['col_id'] ?? null); $giro = cx_t($r['giro'] ?? null);
        $m = null;
        if (!preg_match('/^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$/u', $rfc)) $m = 'RFC inválido';
        elseif ($nombre === null) $m = 'Falta nombre o razón social';
        elseif ($reg === null) $m = 'Registro municipal inválido';
        elseif ($folio === null) $m = 'Folio de expediente inválido';
        elseif ($colId === null) $m = 'Colonia del establecimiento inválida';
        elseif ($giro === null) $m = 'Falta el giro';
        elseif (isset($regs[$reg])) $m = 'Registro municipal repetido en el archivo';
        elseif (isset($folios[$folio])) $m = 'Folio de expediente repetido en el archivo';
        if ($m) { $rech[] = ['fila' => $fila, 'motivo' => $m]; continue; }
        $regs[$reg] = $folios[$folio] = true;
        $r['_rfc'] = $rfc; $r['_reg'] = $reg; $r['_folio'] = $folio; $r['_nombre'] = $nombre; $r['_col'] = $colId; $r['_giro'] = $giro;
        $ok[] = $r;
    }
    if (!$ok) out(['error' => 'Ninguna fila es válida.', 'rechazadas' => array_slice($rech, 0, 100)], 422);

    // 2) Importación en una sola transacción: o entra todo o no entra nada
    $pdo = db(); $pdo->beginTransaction();
    try {
        $pdo->exec('UPDATE cargas SET activa = 0 WHERE id > 0');
        $pdo->exec('UPDATE contribuyentes SET activo = 0 WHERE id > 0');
        $pdo->prepare('INSERT INTO cargas (nombre_archivo, usuario_id, filas_leidas, activa) VALUES (?,?,?,1)')
            ->execute([cx_cut(cx_t($b['archivo'] ?? 'archivo.xlsx') ?? 'archivo.xlsx', 200), $u['id'], count($rows)]);
        $cid = (int)$pdo->lastInsertId();

        $insC = $pdo->prepare('INSERT INTO contribuyentes (rfc, tipo_persona, nombre_razon_social, correo, colonia, calle, num_exterior, num_interior, estatus_id, carga_id, activo) VALUES (?,?,?,?,?,?,?,?,1,?,1)');
        $insCol = $pdo->prepare('INSERT IGNORE INTO colonias (id, nombre) VALUES (?,?)');
        $selG = $pdo->prepare('SELECT id FROM giros WHERE descripcion = ?');
        $insG = $pdo->prepare('INSERT INTO giros (descripcion) VALUES (?)');
        $insL = $pdo->prepare('INSERT INTO licencias (registro_municipal, folio_expediente, contribuyente_id, nombre_establecimiento, colonia_id, calle, num_exterior, num_interior, giro_id, fecha_registro, clausurada, suspendida, fecha_alta, fecha_ultimo_refrendo, fecha_ultimo_movimiento, fol_ali, fol_uso, sup_terreno, observaciones, carga_id) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)');
        $insA = $pdo->prepare("INSERT INTO adeudos (contribuyente_id, licencia_id, concepto_id, linea_captura, ejercicio, monto_original, saldo, fecha_emision, fecha_vencimiento, estado, carga_id) VALUES (?,?,1,?,?,?,?,?,?,'VIGENTE',?)");
        $contrib = []; $giros = []; $nC = 0; $nL = 0;

        foreach ($ok as $r) {
            $rfc = $r['_rfc'];
            if (!isset($contrib[$rfc])) {
                $insC->execute([$rfc, strlen($rfc) === 13 ? 'FISICA' : 'MORAL', cx_cut($r['_nombre'], 150),
                    cx_cut(strtolower(cx_t($r['correo'] ?? null) ?? '') ?: null, 120), cx_cut(cx_t($r['col_prop'] ?? null), 100),
                    cx_cut(cx_t($r['calle_prop'] ?? null), 120), cx_cut(cx_t($r['num_prop'] ?? null), 30), cx_cut(cx_t($r['int_prop'] ?? null), 30), $cid]);
                $contrib[$rfc] = (int)$pdo->lastInsertId(); $nC++;
            }
            $insCol->execute([$r['_col'], cx_cut(cx_t($r['col_nombre'] ?? null) ?? 'SIN NOMBRE', 100)]);
            $g = cx_cut($r['_giro'], 120);
            if (!isset($giros[$g])) {
                $selG->execute([$g]); $id = $selG->fetchColumn();
                if (!$id) { $insG->execute([$g]); $id = $pdo->lastInsertId(); }
                $giros[$g] = (int)$id;
            }
            $sup = isset($r['sup']) && is_numeric($r['sup']) ? (float)$r['sup'] : null;
            $insL->execute([$r['_reg'], $r['_folio'], $contrib[$rfc], cx_cut(cx_t($r['est'] ?? null) ?? 'SIN NOMBRE', 100), $r['_col'],
                cx_cut(cx_t($r['calle'] ?? null), 120), cx_cut(cx_t($r['num'] ?? null), 30), cx_cut(cx_t($r['int'] ?? null), 30), $giros[$g],
                cx_fecha($r['fecha'] ?? null), (int)(cx_int($r['clausura'] ?? 0) === 1), (int)(cx_int($r['susp'] ?? 0) === 1),
                cx_fecha($r['falta'] ?? null), cx_fecha($r['fref'] ?? null), cx_fecha($r['fum'] ?? null),
                cx_folio($r['fol_ali'] ?? null), cx_folio($r['fol_uso'] ?? null), $sup, cx_cut(cx_t($r['obs'] ?? null), 150), $cid]);
            $lid = (int)$pdo->lastInsertId(); $nL++;

            // El Excel no trae montos: usa MONTO ADEUDO / FECHA VENCIMIENTO si vienen; si no, los parámetros del sistema
            $monto = isset($r['monto']) && is_numeric($r['monto']) && (float)$r['monto'] > 0 ? (float)$r['monto'] : $monto0;
            $venc = cx_fecha($r['venc'] ?? null) ?? $venc0;
            $insA->execute([$contrib[$rfc], $lid, 'LC' . strtoupper(bin2hex(random_bytes(9))), (int)substr($venc, 0, 4),
                number_format($monto, 2, '.', ''), number_format($monto, 2, '.', ''), date('Y-m-d', strtotime($venc . ' -90 days')), $venc, $cid]);
        }
        $pdo->prepare('UPDATE cargas SET contribuyentes=?, licencias=?, rechazadas=? WHERE id=?')->execute([$nC, $nL, count($rech), $cid]);
        $pdo->exec('CALL sp_recalcular_estatus(NULL)');
        bitacora((int)$u['id'], 'CARGA_EXCEL', "Carga $cid: $nC contribuyentes, $nL licencias, " . count($rech) . ' rechazadas');
        $pdo->commit();
    } catch (Throwable $e) { $pdo->rollBack(); throw $e; }
    return ['carga_id' => $cid, 'leidas' => count($rows), 'contribuyentes' => $nC, 'licencias' => $nL,
            'rechazadas' => count($rech), 'detalle_rechazadas' => array_slice($rech, 0, 100)];
}
