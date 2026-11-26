<?php
declare(strict_types=1);
// Envío de correo por SMTP real (BUG-03). Sin librerías externas: usa sockets de PHP.
// Configuración en .env: SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS, SMTP_SECURE (tls|ssl|none), SMTP_FROM, SMTP_FROM_NAME

final class Smtp {
    private $fp = null;
    public string $error = '';

    private function limpia(string $s): string { return trim(str_replace(["\r", "\n", "\0"], ' ', $s)); }

    private function leer(): array {
        $txt = ''; $code = 0;
        while (($l = fgets($this->fp, 1024)) !== false) {
            $txt .= $l; $code = (int)substr($l, 0, 3);
            if (strlen($l) < 4 || $l[3] === ' ') break;
        }
        return [$code, trim($txt)];
    }
    private function cmd(string $c, array $ok): bool {
        fwrite($this->fp, $c . "\r\n");
        [$code, $txt] = $this->leer();
        if (!in_array($code, $ok, true)) { $this->error = "SMTP {$code}"; return false; }
        return true;
    }
    public function conectar(): bool {
        $host = cfg('SMTP_HOST'); $port = (int)cfg('SMTP_PORT', '587'); $sec = strtolower(cfg('SMTP_SECURE', 'tls'));
        if ($host === '') { $this->error = 'SMTP_HOST no está configurado en .env'; return false; }
        $this->fp = @stream_socket_client(($sec === 'ssl' ? 'ssl://' : 'tcp://') . "$host:$port", $en, $es, 15);
        if (!$this->fp) { $this->error = 'No se pudo conectar al servidor de correo'; return false; }
        stream_set_timeout($this->fp, 20);
        [$code] = $this->leer();
        if ($code !== 220) { $this->error = 'El servidor de correo no respondió'; return false; }
        $ehlo = $this->limpia($_SERVER['SERVER_NAME'] ?? 'localhost');
        if (!$this->cmd("EHLO $ehlo", [250])) return false;
        if ($sec === 'tls') {
            if (!$this->cmd('STARTTLS', [220])) return false;
            if (!@stream_socket_enable_crypto($this->fp, true, STREAM_CRYPTO_METHOD_TLS_CLIENT)) { $this->error = 'Falló el cifrado TLS'; return false; }
            if (!$this->cmd("EHLO $ehlo", [250])) return false;
        }
        if (cfg('SMTP_USER') !== '') {
            if (!$this->cmd('AUTH LOGIN', [334]) || !$this->cmd(base64_encode(cfg('SMTP_USER')), [334])
                || !$this->cmd(base64_encode(cfg('SMTP_PASS')), [235])) { $this->error = 'Usuario o contraseña SMTP incorrectos'; return false; }
        }
        return true;
    }
    public function enviar(string $para, string $asunto, string $cuerpo): bool {
        $para = $this->limpia($para);
        if (!filter_var($para, FILTER_VALIDATE_EMAIL)) { $this->error = 'Correo destino inválido'; return false; }
        $from = $this->limpia(cfg('SMTP_FROM', cfg('SMTP_USER')));
        if (!filter_var($from, FILTER_VALIDATE_EMAIL)) { $this->error = 'SMTP_FROM no es un correo válido'; return false; }
        if (!$this->cmd('RSET', [250])) return false;
        if (!$this->cmd("MAIL FROM:<$from>", [250]) || !$this->cmd("RCPT TO:<$para>", [250, 251])) return false;
        if (!$this->cmd('DATA', [354])) return false;
        $nombre = $this->limpia(cfg('SMTP_FROM_NAME', 'Tesorería Municipal de Puebla'));
        $h = "Date: " . date('r') . "\r\nFrom: =?UTF-8?B?" . base64_encode($nombre) . "?= <$from>\r\nTo: <$para>\r\n"
           . "Subject: =?UTF-8?B?" . base64_encode($this->limpia($asunto)) . "?=\r\nMessage-ID: <" . bin2hex(random_bytes(8)) . "@" . preg_replace('/[^a-z0-9.-]/i', '', explode('@', $from)[1] ?? 'localhost') . ">\r\n"
           . "MIME-Version: 1.0\r\nContent-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n";
        $data = $h . "\r\n" . chunk_split(base64_encode($cuerpo)) ;
        fwrite($this->fp, $data . "\r\n.\r\n");
        [$code] = $this->leer();
        if ($code !== 250) { $this->error = "El servidor rechazó el mensaje ($code)"; return false; }
        return true;
    }
    public function cerrar(): void { if ($this->fp) { @fwrite($this->fp, "QUIT\r\n"); @fclose($this->fp); $this->fp = null; } }
}

// Envía según MODO_ENVIO_CORREO: SIMULADO (no sale nada), SMTP (real) o MAIL (función mail() de PHP).
// Devuelve [estado, motivo]; estado = SIMULADO | ENVIADO | FALLIDO
function despachar_correo(?Smtp $smtp, string $modo, string $para, string $asunto, string $cuerpo): array {
    if ($modo === 'SIMULADO') return ['SIMULADO', 'Modo simulado: no se envió correo real'];
    if ($modo === 'MAIL') {
        $ok = @mail($para, '=?UTF-8?B?' . base64_encode($asunto) . '?=', $cuerpo, "MIME-Version: 1.0\r\nContent-Type: text/plain; charset=UTF-8\r\n");
        return $ok ? ['ENVIADO', null] : ['FALLIDO', 'mail() de PHP rechazó el mensaje'];
    }
    if (!$smtp) return ['FALLIDO', 'Conexión SMTP no disponible'];
    return $smtp->enviar($para, $asunto, $cuerpo) ? ['ENVIADO', null] : ['FALLIDO', $smtp->error ?: 'Error SMTP'];
}
