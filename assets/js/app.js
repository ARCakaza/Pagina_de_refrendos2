/* Lógica conectada a la base de datos vía api/index.php.
   Sobrescribe las funciones simuladas de ui.js (login, tablas, pagos, envío masivo). */
let CSRF = '', ME = null, PLANTILLAS = [], GRUPOS = {}, MUESTRAS = {}, FORMAS = [], timer = null, pagina = 1, pagoToken = '', pagoMap = {};
const $ = id => document.getElementById(id);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const money = v => '$' + Number(v || 0).toLocaleString('es-MX', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const fdate = s => s ? new Date(String(s).replace(' ', 'T')).toLocaleString('es-MX', { dateStyle: 'short', timeStyle: 'short' }) : '—';
const MODULOS = { DASHBOARD: 'dashboard', CLIENTES: 'clientes', NOTIFICACIONES: 'envio', CAJA: 'pagos' };

async function api(r, { method = 'GET', body, params = {} } = {}) {
    const res = await fetch('api/index.php?' + new URLSearchParams({ r, ...params }), {
        method, credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json', 'X-CSRF-Token': CSRF },
        body: body ? JSON.stringify(body) : undefined
    });
    const j = await res.json().catch(() => ({ error: 'Respuesta inválida del servidor' }));
    if (res.status === 401 && !r.startsWith('auth/')) { showLogin(); throw new Error(j.error || 'Sesión expirada'); }
    if (!res.ok) throw new Error(j.error || 'Error en el servidor');
    return j;
}
const guard = fn => async (...a) => { try { return await fn(...a); } catch (e) { showToast(e.message); } };

// ---------- Sesión ----------
function showLogin() {
    $('app-view').classList.add('hidden'); $('login-view').classList.remove('hidden');
    $('login-password').value = ''; CSRF = ''; ME = null;
}
function entrar(u) {
    ME = u; CSRF = u.csrf;
    $('login-view').classList.add('hidden'); $('app-view').classList.remove('hidden');
    const ini = u.nombre_completo.split(' ').map(w => w[0]).join('').slice(0, 2).toUpperCase();
    const set = (id, v) => { const e = $(id); if (e) e.innerText = v; };
    set('u-ini', ini); set('u-nombre', u.nombre_completo); set('u-rol', u.rol_nombre);
    set('u-nombre2', u.usuario); set('u-correo', (u.correo || u.rol_nombre));
    const tabs = Object.entries(MODULOS).filter(([m]) => u.modulos.includes(m)).map(([, t]) => t);
    ['dashboard', 'clientes', 'envio', 'pagos'].forEach(t => { $('nav-' + t).style.display = tabs.includes(t) ? '' : 'none'; });
    switchTab(tabs[0] || 'dashboard');
}
async function boot() {
    try { const u = await api('auth/me'); if (u.sin_sesion) showLogin(); else entrar(u); } catch { showLogin(); }
    $('envio-grupo').addEventListener('change', updateEmailPreview);
    $('envio-cuerpo').addEventListener('input', marcarVariables);   // actualiza botones si se escribe o borra a mano
    ['kpi-total', 'kpi-aldia', 'kpi-vencidos', 'kpi-alertas'].forEach((id, i) => {
        const card = $(id).closest('.bg-white'); card.style.cursor = 'pointer';
        card.onclick = () => irAClientes(['todos', '1', '2,3', '3'][i]);   // RF-09
    });
}
async function handleLogin(e) {
    e.preventDefault();
    try { entrar(await api('auth/login', { method: 'POST', body: { usuario: $('login-email').value, password: $('login-password').value } })); showToast('¡Bienvenido al Sistema Integral de Gestión!'); }
    catch (x) { showToast(x.message); }
}
async function logout() { try { await api('auth/logout', { method: 'POST' }); } catch { } $('user-dropdown').classList.add('hidden'); showLogin(); showToast('Ha cerrado sesión correctamente.'); }

const _switchTab = switchTab;
switchTab = function (t) {
    _switchTab(t);
    ({ dashboard: loadDashboard, clientes: () => loadClientes(1), pagos: loadPagos, envio: loadEnvio })[t]?.();
};
const _openModal = openModal;
openModal = function (id) { _openModal(id); if (id === 'modal-pago') initPago(); };

// ---------- Dashboard ----------
const loadDashboard = guard(async () => cargarDashboard());
async function cargarDashboard(forzar) {
    const d = await api('dashboard', { params: forzar ? { forzar: 1 } : {} }), k = d.kpi, t = +k.total_contribuyentes || 1;
    const pct = n => Math.round(n / t * 100);
    $('kpi-total').innerText = k.total_contribuyentes; $('badge-total').innerText = k.total_contribuyentes;
    $('kpi-aldia').innerText = k.al_dia; $('kpi-vencidos').innerText = k.con_pagos_vencidos; $('kpi-alertas').innerText = k.en_alerta;
    $('kpi-total-sub').innerText = d.licencias + ' licencias de funcionamiento';
    $('kpi-aldia-sub').innerText = pct(k.al_dia) + '% Cobertura de Cumplimiento';
    $('kpi-venc-sub').innerText = pct(k.con_pagos_vencidos) + '% en Cartera Morosa · ' + money(d.cartera);
    $('t-aldia').innerText = k.al_dia; $('t-mor').innerText = k.con_pagos_vencidos;
    drawCharts(d, k);
}
function drawCharts(d, k) {
    if (typeof Chart === 'undefined') { showToast('No se cargó la librería de gráficas (sin internet). Ejecute instalar_librerias.ps1.'); return; }   // BUG-11
    chartRecaudacionRef?.destroy(); chartEstatusRef?.destroy();
    const meses = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    const c1 = $('chartRecaudacion').getContext('2d'), gr = c1.createLinearGradient(0, 0, 0, 250);
    gr.addColorStop(0, 'rgba(107,29,47,0.4)'); gr.addColorStop(1, 'rgba(107,29,47,0)');
    chartRecaudacionRef = new Chart(c1, {
        type: 'line',
        data: { labels: d.recaudacion.map(x => meses[+x.ym.slice(5) - 1]), datasets: [{ label: 'Recaudación (MXN)', data: d.recaudacion.map(x => +x.total), borderColor: '#6B1D2F', backgroundColor: gr, fill: true, tension: 0.35, borderWidth: 3, pointBackgroundColor: '#6B1D2F', pointBorderColor: '#fff', pointBorderWidth: 2, pointRadius: 5 }] },
        options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } }, scales: { y: { grid: { color: '#F4E1E5' }, ticks: { font: { size: 10 }, callback: v => '$' + (v / 1000).toLocaleString('es-MX') + 'k' } }, x: { grid: { display: false }, ticks: { font: { size: 10 } } } } }
    });
    const venc = k.con_pagos_vencidos - k.en_alerta;
    chartEstatusRef = new Chart($('chartEstatus').getContext('2d'), {
        type: 'doughnut',
        data: { labels: ['Al día', 'Pago vencido', 'En alerta'], datasets: [{ data: [+k.al_dia, +venc, +k.en_alerta], backgroundColor: ['#6B1D2F', '#E8C3CB', '#3D101B'], borderWidth: 2, borderColor: '#fff' }] },
        options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { position: 'bottom', labels: { font: { size: 10 } } } }, cutout: '70%' }
    });
}
var refreshData = guard(async () => { await cargarDashboard(true); showToast('Datos actualizados a las ' + new Date().toLocaleTimeString('es-MX', { hour: '2-digit', minute: '2-digit' }) + '.'); });   // recalcula estatus; solo avisa si salió bien (TC-DAS-03)

// ---------- Contribuyentes ----------
function irAClientes(est) { resetFilters(true); $('filter-pago').value = est; switchTab('clientes'); }   // BUG-01: '2,3' = todos los morosos (antes se cambiaba a 'todos')
function applyFilters(p = 1) { clearTimeout(timer); timer = setTimeout(() => loadClientes(p), 250); }   // búsqueda instantánea
const loadClientes = guard(async (p = 1) => {
    const sel = id => $(id).value === 'todos' ? '' : $(id).value, mx = +$('filter-monto').value;
    const params = { q: $('filter-search').value, reg: sel('filter-estatus'), estatus: sel('filter-pago'), page: p };
    if (mx < 100000) params.max = mx;
    const d = await api('contribuyentes', { params }); pagina = d.page;
    renderTablaClientes(d.rows);
    $('showing-count').innerText = d.rows.length; $('total-count').innerText = d.total.toLocaleString('es-MX');
    $('pager').innerHTML = `<button ${d.page <= 1 ? 'disabled' : ''} onclick="loadClientes(${d.page - 1})" class="px-2.5 py-1 bg-white border border-slate-200 rounded-lg text-slate-600 font-bold disabled:opacity-40">Anterior</button>
        <span class="px-2.5 py-1 bg-guinda-600 text-white rounded-lg font-bold">${d.page} / ${d.pages}</span>
        <button ${d.page >= d.pages ? 'disabled' : ''} onclick="loadClientes(${d.page + 1})" class="px-2.5 py-1 bg-white border border-slate-200 rounded-lg text-slate-600 font-bold disabled:opacity-40">Siguiente</button>`;
});
function renderTablaClientes(rows) {
    const pago = { 1: ['bg-slate-100 text-slate-700 border-slate-200', 'Al Día'], 2: ['bg-guinda-50 text-guinda-700 border-guinda-200', 'Vencido'], 3: ['bg-guinda-600 text-white border-guinda-700', 'En alerta'] };
    $('tabla-clientes-body').innerHTML = rows.length ? rows.map(c => {
        const [cls, txt] = pago[c.estatus_id];
        const reg = +c.clausurada ? '<span class="text-guinda-700 font-bold">● Clausurada</span>' : +c.suspendida ? '<span class="text-amber-600 font-bold">● Suspendida</span>' : '<span class="text-emerald-700 font-bold">● Activo</span>';
        return `<tr class="hover:bg-slate-50 transition-colors"><td class="py-3 px-4"><div class="flex items-center gap-2.5">
            <div class="w-8 h-8 rounded-full bg-guinda-100 text-guinda-700 font-bold flex items-center justify-center text-xs border border-guinda-200">${esc(c.nombre_razon_social.substring(0, 2).toUpperCase())}</div>
            <div><p class="font-bold text-slate-800">${esc(c.nombre_razon_social)}</p><p class="text-[10px] text-slate-400">${esc(c.correo || 'Sin correo')}</p></div></div></td>
            <td class="py-3 px-4 font-mono text-[11px] font-semibold text-slate-600">${esc(c.rfc)}<br><span class="text-slate-400">ID ${c.id} · ${c.num_licencias} lic.</span></td>
            <td class="py-3 px-4">${reg}</td>
            <td class="py-3 px-4"><span class="${cls} font-bold px-2.5 py-1 rounded-md text-[10px] border">${txt}</span></td>
            <td class="py-3 px-4 text-right font-bold ${+c.monto_adeudado > 0 ? 'text-guinda-700' : 'text-slate-700'}">${money(c.monto_adeudado)}${c.dias_vencido > 0 ? `<br><span class="text-[10px] text-slate-400 font-medium">${c.dias_vencido} días</span>` : ''}</td>
            <td class="py-3 px-4 text-center"><button onclick="verExpediente(${c.id})" title="Ver Expediente" class="p-1.5 text-slate-500 hover:text-guinda-600 hover:bg-guinda-50 rounded-lg"><i class="fa-solid fa-folder-open"></i></button></td></tr>`;
    }).join('') : '<tr><td colspan="6" class="py-8 text-center text-slate-400">Sin resultados. Pruebe limpiar los filtros.</td></tr>';
}
function resetFilters(silent) {
    $('filter-search').value = ''; $('filter-estatus').value = 'todos'; $('filter-pago').value = 'todos';
    $('filter-monto').value = 100000; $('monto-val-label').innerText = 'Sin límite';
    if (silent !== true) loadClientes(1);
}
function updateMontoLabel(v) { $('monto-val-label').innerText = +v >= 100000 ? 'Sin límite' : money(v).replace('.00', ''); }
function quickSearch(v) { _switchTab('clientes'); $('filter-search').value = v; applyFilters(); }
var verExpediente = guard(async id => {
    const d = await api('contribuyente', { params: { id } }), c = d.c, dom = d.domicilio;
    const fila = (a, b) => `<div class="flex justify-between gap-3"><span class="text-slate-400">${a}</span><span class="text-right font-medium text-slate-700">${b}</span></div>`;
    $('expediente-body').className = 'p-6 space-y-4 text-xs max-h-[70vh] overflow-y-auto';
    $('expediente-body').innerHTML = `<div class="text-center pb-3 border-b border-slate-100"><div class="w-12 h-12 rounded-full bg-guinda-600 text-white font-bold text-lg flex items-center justify-center mx-auto mb-1">${esc(c.nombre_razon_social.substring(0, 2).toUpperCase())}</div>
        <h4 class="font-bold text-slate-800 text-sm">${esc(c.nombre_razon_social)}</h4><p class="text-slate-400 font-mono">${esc(c.rfc)} · ${c.tipo_persona === 'MORAL' ? 'Persona moral' : 'Persona física'}</p></div>
        <div class="space-y-2">${fila('Estatus', esc(c.estatus))}${fila('Adeudo actual', `<b class="text-guinda-700">${money(c.monto_adeudado)}</b>`)}${fila('Correo', esc(c.correo || '—'))}
        ${fila('Domicilio', esc([dom.calle, dom.num_exterior, dom.colonia].filter(Boolean).join(', ') || '—'))}${fila('Licencias', c.num_licencias)}</div>
        <div><p class="font-bold text-slate-700 mb-1">Adeudos vigentes</p>${d.adeudos.map(a => fila(esc(a.concepto) + ' · <span class="font-mono">' + esc(a.linea_captura) + '</span>', money(a.saldo))).join('') || '<p class="text-slate-400">Sin adeudos.</p>'}</div>
        <div><p class="font-bold text-slate-700 mb-1">Últimos pagos</p>${d.pagos.map(p => fila(esc(p.folio) + (p.estado_recibo === 'CANCELADO' ? ' (cancelado)' : ''), money(p.monto) + ' · ' + fdate(p.fecha_emision))).join('') || '<p class="text-slate-400">Sin pagos registrados.</p>'}</div>
        <div><p class="font-bold text-slate-700 mb-1">Licencias</p>${d.licencias.map(l => fila(esc(l.nombre_establecimiento), esc(l.giro))).join('')}</div>`;
    openModal('modal-expediente');
});

// ---------- Pagos y recibos ----------
const loadPagos = guard(async () => {
    const d = await api('pagos'); FORMAS = d.formas; $('pagos-hoy').innerText = money(d.hoy) + ' MXN';
    $('tbody-pagos').innerHTML = d.rows.map(r => `<tr class="hover:bg-slate-50 ${r.estado_recibo === 'CANCELADO' ? 'opacity-60' : ''}">
        <td class="p-3 font-mono font-bold text-guinda-700">${esc(r.folio)}${r.estado_recibo === 'CANCELADO' ? ' <span class="text-[9px] text-slate-500">CANCELADO</span>' : ''}</td>
        <td class="p-3 font-bold text-slate-800">${esc(r.nombre_razon_social)}</td><td class="p-3">${esc(r.concepto)}</td>
        <td class="p-3 text-slate-500">${fdate(r.fecha_emision)}</td><td class="p-3"><span class="bg-slate-100 text-slate-700 px-2 py-0.5 rounded font-semibold">${esc(r.forma_pago)}</span></td>
        <td class="p-3 text-right font-bold text-emerald-600">${money(r.monto)}</td>
        <td class="p-3 text-center"><button onclick="verRecibo('${esc(r.folio)}')" class="p-1.5 text-guinda-600 hover:bg-guinda-50 rounded-lg font-semibold"><i class="fa-solid fa-print"></i> Recibo</button>${r.estado_recibo === 'EMITIDO' ? `<button onclick="cancelarRecibo('${esc(r.folio)}')" class="p-1.5 text-slate-500 hover:text-guinda-700 hover:bg-guinda-50 rounded-lg font-semibold"><i class="fa-solid fa-ban"></i> Cancelar</button>` : ''}</td></tr>`).join('')
        || '<tr><td colspan="7" class="p-6 text-center text-slate-400">Sin pagos registrados.</td></tr>';
});
var verRecibo = guard(async folio => {
    const r = await api('recibo', { params: { folio } }), t = (id, v) => { $(id).innerText = v; };
    t('rec-folio', r.folio); t('rec-nombre', r.nombre_razon_social); t('rec-rfc', r.rfc); t('rec-concepto', r.concepto); t('rec-lc', r.linea_captura);
    t('rec-fecha', fdate(r.fecha_emision)); t('rec-metodo', r.forma_pago); t('rec-monto', money(r.monto) + ' MXN'); t('rec-sello', r.sello);
    t('rec-impreso', new Date().toLocaleString('es-MX', { dateStyle: 'short', timeStyle: 'short' }));
    $('rec-estado').classList.toggle('hidden', r.estado_recibo !== 'CANCELADO'); openModal('modal-recibo');
});
function initPago() {
    pagoToken = crypto.randomUUID(); pagoMap = {};   // evita pagos duplicados por doble clic o recarga (RNF-09)
    ['pago-buscar', 'pago-monto'].forEach(i => $(i).value = ''); $('pago-adeudo').innerHTML = '<option value="">Seleccione un contribuyente</option>';
    $('pago-forma').innerHTML = FORMAS.map(f => `<option value="${f.id}">${esc(f.nombre)}</option>`).join('');
}
const buscarPago = guard(async () => {
    const v = $('pago-buscar').value;
    if (pagoMap[v]) return cargarAdeudos(pagoMap[v]);
    if (v.length < 2) return;
    const d = await api('pagos/buscar', { params: { q: v } });
    d.slice(0, 15).forEach(c => { pagoMap[`${c.rfc} · ${c.nombre_razon_social}`] = c.id; });
    $('pago-lista').innerHTML = Object.keys(pagoMap).map(k => `<option value="${esc(k)}">`).join('');
});
const cargarAdeudos = guard(async cid => {
    const a = await api('pagos/adeudos', { params: { cid } });
    $('pago-adeudo').innerHTML = a.length ? a.map(x => `<option value="${x.id}" data-saldo="${x.saldo}">${esc(x.concepto)} · ${esc(x.linea_captura)} · ${money(x.saldo)}</option>`).join('') : '<option value="">Sin adeudos vigentes</option>';
    selAdeudo();
});
function selAdeudo() { const o = $('pago-adeudo').selectedOptions[0]; $('pago-monto').value = o?.dataset.saldo || ''; $('pago-monto').max = o?.dataset.saldo || ''; }
async function procesarCobro(e) {
    e.preventDefault(); const btn = e.submitter; btn.disabled = true;
    try {
        const r = await api('pagos/registrar', { method: 'POST', body: { adeudo_id: +$('pago-adeudo').value, monto: +$('pago-monto').value, forma_pago_id: +$('pago-forma').value, token: pagoToken } });
        closeModal('modal-pago'); showToast('Pago registrado. Recibo ' + r.folio);
        $('rec-folio').innerText = r.folio; await verRecibo(r.folio);
        loadPagos(); loadDashboard();   // KPI y gráficos se actualizan (RF-08, RF-19)
    } catch (x) { showToast(x.message); } finally { btn.disabled = false; }
}

// ---------- Envío masivo ----------
let UMBRALES = { critica: 60, alerta: 90 }, MODO_ENVIO = 'SIMULADO', GRUPO_PRESET = '', CAMPANA_ABORTAR = false;
const etiquetas = () => ({
    vencidos: 'Todos los Morosos',
    critica: `Morosidad Crítica > ${UMBRALES.critica} Días`,
    alerta: `Alertas Prioritarias (en alerta: > ${UMBRALES.alerta} días)`,   // BUG-12: ambos umbrales visibles y tomados de parámetros
    preventivo: 'Aviso Preventivo (adeudo vigente sin vencer)'
});
const loadEnvio = guard(async () => {
    const d = await api('notificaciones'); PLANTILLAS = d.plantillas; GRUPOS = d.grupos; MUESTRAS = d.muestras; UMBRALES = d.umbrales; MODO_ENVIO = d.modo;
    const g = GRUPO_PRESET || $('envio-grupo').value, ETIQ = etiquetas(); GRUPO_PRESET = '';
    $('envio-grupo').innerHTML = Object.keys(ETIQ).map(k => `<option value="${k}">${ETIQ[k]} (${GRUPOS[k].n} contribuyentes, ${GRUPOS[k].validos} con correo válido)</option>`).join('');
    if (g && [...$('envio-grupo').options].some(o => o.value === g)) $('envio-grupo').value = g;
    $('envio-plantilla').innerHTML = PLANTILLAS.map(p => `<option value="${p.id}">${esc(p.nombre)}</option>`).join('');
    loadEmailTemplate($('envio-plantilla').value);
    $('envio-modo').className = 'text-xs rounded-xl p-3 border ' + (MODO_ENVIO === 'SIMULADO' ? 'bg-amber-50 border-amber-200 text-amber-800' : 'bg-emerald-50 border-emerald-200 text-emerald-800');
    $('envio-modo').innerHTML = MODO_ENVIO === 'SIMULADO'
        ? '<b>Modo SIMULADO:</b> el sistema registra los envíos como "simulados" y <b>no sale ningún correo real</b>. Para enviar correos reales configure SMTP en <code>.env</code> y cambie el parámetro MODO_ENVIO_CORREO a SMTP.'
        : `<b>Modo ${esc(MODO_ENVIO)}:</b> los correos salen realmente. <button class="underline font-bold" onclick="probarCorreo()">Enviar correo de prueba</button>`;
    const est = { COMPLETADA: 'Completada', EN_PROCESO: 'Sin terminar' };
    $('envio-hist').innerHTML = d.campanas.map(c => `<tr><td class="p-2">#${c.id}</td><td class="p-2">${fdate(c.creada_en)}</td><td class="p-2">${esc(c.segmento)}</td><td class="p-2">${esc(c.modo)}</td>
        <td class="p-2 text-right">${c.total_destinatarios}</td><td class="p-2 text-right">${+c.total_enviados + +c.total_simulados}</td><td class="p-2 text-right">${c.total_fallidos}</td><td class="p-2 text-right">${c.total_omitidos}</td>
        <td class="p-2">${est[c.estado]}${c.estado === 'EN_PROCESO' ? ` <button class="text-guinda-600 font-bold underline" onclick="reanudarCampana(${c.id})">Reanudar</button>` : ''}${+c.total_fallidos ? ` <button class="text-guinda-600 font-bold underline" onclick="reanudarCampana(${c.id}, true)">Reintentar fallidos</button>` : ''}</td></tr>`).join('')
        || '<tr><td colspan="9" class="p-3 text-center text-slate-400">Aún no hay campañas.</td></tr>';
});
function loadEmailTemplate(id) {
    const p = PLANTILLAS.find(x => x.id == id); if (!p) return;
    $('envio-asunto').value = p.asunto; $('envio-cuerpo').value = p.cuerpo; updateEmailPreview(); marcarVariables();
}
function insertTag(tag) {
    const t = $('envio-cuerpo');
    if (t.value.includes(tag)) { showToast('La variable ' + tag + ' ya está en el mensaje.'); return; }
    const s = t.selectionStart ?? t.value.length;
    t.value = t.value.slice(0, s) + tag + t.value.slice(t.selectionEnd ?? s);
    marcarVariables(); updateEmailPreview();
}
function marcarVariables() {
    document.querySelectorAll('[onclick^="insertTag("]').forEach(b => {
        const usada = $('envio-cuerpo').value.includes(b.textContent.trim());
        b.disabled = usada; b.style.opacity = usada ? '.4' : ''; b.style.cursor = usada ? 'not-allowed' : '';
    });
}
function updateEmailPreview() {
    const m = MUESTRAS[$('envio-grupo').value] || { nombre_razon_social: 'Contribuyente de ejemplo', monto_adeudado: 4250, dias_vencido: 45, linea_captura: 'LC000000000000000000' };
    const sust = (t, html) => t.replace(/{nombre}/g, html ? `<b>${esc(m.nombre_razon_social)}</b>` : m.nombre_razon_social)
        .replace(/{monto}/g, html ? `<b class="text-guinda-700">${money(m.monto_adeudado)} MXN</b>` : money(m.monto_adeudado) + ' MXN')
        .replace(/{dias_vencido}/g, html ? `<b>${m.dias_vencido} días</b>` : m.dias_vencido + ' días')
        .replace(/{linea_captura}/g, html ? `<span class="font-mono bg-slate-100 px-1 rounded">${esc(m.linea_captura)}</span>` : m.linea_captura);
    $('preview-asunto-title').innerText = 'Asunto: ' + sust($('envio-asunto').value, false);   // el asunto también reemplaza variables
    $('preview-body-content').innerHTML = sust(esc($('envio-cuerpo').value), true).replace(/\n/g, '<br>');
    $('preview-lc').innerText = m.linea_captura;
}
const probarCorreo = guard(async () => {
    const c = prompt('¿A qué correo envío la prueba?', ME?.correo || ''); if (!c) return;
    const r = await api('notificaciones/prueba', { method: 'POST', body: { correo: c } });
    showToast(r.estado === 'ENVIADO' ? 'Correo de prueba enviado a ' + c : 'Resultado: ' + r.estado + (r.motivo ? ' · ' + r.motivo : ''));
});
// Procesa la campaña por lotes: cada petición envía unos cuantos correos y devuelve el avance real (BUG-04, BUG-09)
async function procesarCampana(cid, reintentar) {
    openModal('modal-progreso'); CAMPANA_ABORTAR = false; let r;
    try {
        do {
            r = await api('notificaciones/procesar', { method: 'POST', body: { campana_id: cid, reintentar: reintentar && !r } });
            const hechos = r.total - r.PENDIENTE, pct = r.total ? Math.round(hechos / r.total * 100) : 100;
            $('progreso-bar').style.width = pct + '%'; $('progreso-porcentaje').innerText = `${pct}% (${hechos} de ${r.total})`;
            $('progreso-texto').innerText = `Enviados ${r.ENVIADO + r.SIMULADO} · Fallidos ${r.FALLIDO} · Omitidos ${r.OMITIDO}`;
        } while (!r.terminada && !CAMPANA_ABORTAR);
        const real = r.modo !== 'SIMULADO', ok = r.ENVIADO + r.SIMULADO;
        showToast(CAMPANA_ABORTAR ? `Envío pausado. Quedan ${r.PENDIENTE} pendientes (use "Reanudar" en el historial).`
            : `Campaña ${cid}: ${ok} ${real ? 'enviados' : 'simulados (no salió ningún correo real)'}, ${r.FALLIDO} fallidos, ${r.OMITIDO} omitidos (sin correo válido).`);
    } catch (x) { showToast(x.message); }
    closeModal('modal-progreso'); loadEnvio();
}
function cancelarEnvio() { CAMPANA_ABORTAR = true; }
const reanudarCampana = guard(async (id, reint) => { await procesarCampana(id, reint); });
async function iniciarEnvioMasivo() {
    const g = $('envio-grupo').value, n = GRUPOS[g]?.n || 0;
    if (!n) return showToast('Este grupo no tiene destinatarios con adeudo vigente.');
    if (!$('envio-asunto').value.trim() || !$('envio-cuerpo').value.trim()) return showToast('Escriba el asunto y el mensaje.');
    const aviso = MODO_ENVIO === 'SIMULADO' ? '\n\nATENCIÓN: el sistema está en modo SIMULADO, no saldrá ningún correo real.' : '\n\nLos correos saldrán realmente y no se pueden recuperar.';
    if (!confirm(`Se enviará el mensaje "${$('envio-asunto').value}" a ${n} contribuyentes (${GRUPOS[g].validos} con correo válido; ${n - GRUPOS[g].validos} se omitirán).${aviso}\n\n¿Confirma el envío?`)) return;   // RF-26, RN-09
    try {
        const r = await api('notificaciones/enviar', { method: 'POST', body: { grupo: g, plantilla_id: +$('envio-plantilla').value, asunto: $('envio-asunto').value, cuerpo: $('envio-cuerpo').value, confirmado: true } });
        await procesarCampana(r.campana_id);
    } catch (x) { showToast(x.message); }
}

document.addEventListener('DOMContentLoaded', boot);

// Alta de contribuyentes (BUG-07): ahora se guarda en la base de datos
async function guardarCliente(e) {
    e.preventDefault(); const btn = e.submitter; btn.disabled = true;
    try {
        const v = id => $(id).value.trim();
        await api('contribuyentes/crear', { method: 'POST', body: { nombre: v('new-nombre'), rfc: v('new-rfc'), correo: v('new-correo'), colonia: v('new-colonia'), calle: v('new-calle'),
            num_exterior: v('new-num'), monto: +$('new-monto').value || 0, vencimiento: $('new-venc').value } });
        e.target.reset(); closeModal('modal-cliente'); showToast('Contribuyente registrado.'); loadClientes(1);
    } catch (x) { showToast(x.message); } finally { btn.disabled = false; }
}

// ---------- Responsivo: menú lateral deslizable en tablet y celular ----------
(() => {
    const esMovil = () => window.matchMedia('(max-width: 1023px)').matches;
    const overlay = document.createElement('div');
    overlay.id = 'menu-overlay';
    overlay.onclick = () => document.body.classList.remove('menu-open');
    document.body.appendChild(overlay);
    const _toggle = toggleSidebar;
    toggleSidebar = function () { if (esMovil()) document.body.classList.toggle('menu-open'); else _toggle(); };
    const _tab = switchTab;
    switchTab = function (t) { document.body.classList.remove('menu-open'); _tab(t); };
    window.addEventListener('resize', () => { if (!esMovil()) document.body.classList.remove('menu-open'); });
})();
