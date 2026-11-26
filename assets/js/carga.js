/* Módulo "Carga de Excel": lee el archivo en el navegador (SheetJS), lo valida y lo manda a la API.
   Se carga DESPUÉS de app.js y agrega por sí solo el botón del menú y la pantalla. */
let CARGA_ROWS = [], CARGA_ARCHIVO = '';
const COLS = {   // encabezado del Excel (sin acentos ni mayúsculas) -> campo interno
    'REGISTRO MUNICIPAL': 'reg', 'FOLIO - EXPEDIENTE': 'folio', 'RFC': 'rfc', 'CORREO ELECTRONICO': 'correo',
    'NOMBRE/RAZON SOCIAL': 'nombre', 'NOMBRE ESTABLECIMIENTO': 'est', 'DESCRIPCION COLONIA PROPIETARIO': 'col_prop',
    'CALLE PROPIETARIO': 'calle_prop', 'NUMERO OFICIAL PROPIETARIO': 'num_prop', 'NUMERO INTERNO PROPIETARIO': 'int_prop',
    'COLONIA ESTABLECIMIENTO': 'col_id', 'DESCRIPCION COLONIA ESTABLECIMIENTO': 'col_nombre', 'CALLE ESTABLECIMIENTO': 'calle',
    'NUMERO OFICIAL ESTABLECIMIENTO': 'num', 'NUMERO INTERNO ESTABLECIMIENTO': 'int', 'FECHA': 'fecha', 'DESCRIPCION GIRO': 'giro',
    'CLAUSURA': 'clausura', 'SUSPENSION': 'susp', 'OBSERVACIONES': 'obs', 'FECHA_ALTA': 'falta', 'FECHA_REFRENDO': 'fref',
    'FOL_ALI': 'fol_ali', 'FOL_USO': 'fol_uso', 'FECHA ULTIMO MOVIMIENTO': 'fum', 'SUP_TERRENO': 'sup',
    'MONTO ADEUDO': 'monto', 'FECHA VENCIMIENTO': 'venc'   // opcionales
};
const OBLIG = ['rfc', 'nombre', 'reg', 'folio', 'col_id', 'giro'];
const nombreCol = k => Object.keys(COLS).find(n => COLS[n] === k);
const nk = s => String(s ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toUpperCase().replace(/\s+/g, ' ').trim();

// ---- Agrega el botón del menú y la pantalla (sin editar el HTML) ----
(() => {
    const nav = $('nav-pagos').cloneNode(true);
    nav.id = 'nav-carga'; nav.setAttribute('onclick', "switchTab('carga')"); nav.style.display = 'none';
    nav.querySelector('i').className = 'fa-solid fa-file-excel text-base w-5 text-center';
    nav.querySelector('.sidebar-text').textContent = 'Carga de Excel';
    $('nav-pagos').after(nav);
    const tab = document.createElement('div');
    tab.id = 'tab-carga'; tab.className = 'hidden space-y-6 animate-fade-in';
    tab.innerHTML = `
      <div><h2 class="text-xl font-black text-slate-800 tracking-tight">Carga de Padrón desde Excel</h2>
        <p class="text-xs text-slate-500">Suba el reporte de licencias. El sistema valida cada fila y reemplaza el padrón visible por el del archivo.</p></div>
      <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 space-y-4">
        <div class="text-xs text-slate-600 bg-guinda-50 border border-guinda-100 rounded-xl p-3">
          <b>Antes de subir:</b> el archivo debe tener las columnas del reporte (RFC, NOMBRE/RAZÓN SOCIAL, REGISTRO MUNICIPAL, FOLIO - EXPEDIENTE, COLONIA ESTABLECIMIENTO, DESCRIPCIÓN GIRO, CORREO ELECTRONICO…).
          Si incluye <b>MONTO ADEUDO</b> y <b>FECHA VENCIMIENTO</b> se usan; si no, se aplican los valores por defecto del sistema.
          Los datos anteriores no se borran: quedan en el historial y se pueden restaurar.</div>
        <input id="carga-archivo" type="file" accept=".xlsx,.xls,.csv" onchange="archivoElegido(this)" class="block w-full text-xs text-slate-600 file:mr-3 file:py-2 file:px-4 file:rounded-xl file:border-0 file:bg-guinda-600 file:text-white file:font-bold">
        <div id="carga-previa" class="hidden text-xs space-y-2"></div>
        <button id="carga-btn" onclick="importarExcel()" disabled class="px-5 py-2.5 bg-guinda-600 hover:bg-guinda-700 text-white rounded-xl font-bold text-xs disabled:opacity-40">
          <i class="fa-solid fa-upload mr-1"></i> Importar y reemplazar padrón</button>
        <div id="carga-resultado" class="hidden text-xs space-y-2"></div>
      </div>
      <div class="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <div class="p-4 border-b border-slate-100 font-bold text-xs uppercase tracking-wider text-slate-700">Historial de cargas</div>
        <div class="overflow-x-auto"><table class="w-full text-left text-xs"><thead><tr class="bg-slate-50 uppercase text-[10px] text-slate-500">
          <th class="p-3">#</th><th class="p-3">Archivo</th><th class="p-3">Fecha</th><th class="p-3">Usuario</th><th class="p-3 text-right">Contribuyentes</th>
          <th class="p-3 text-right">Licencias</th><th class="p-3 text-right">Rechazadas</th><th class="p-3 text-center">Estado</th></tr></thead>
          <tbody id="carga-historial" class="divide-y divide-slate-100"></tbody></table></div></div>`;
    document.querySelector('main').appendChild(tab);
})();

// ---- Integración con el resto de la aplicación ----
const _tabCarga = switchTab;
switchTab = function (t) {
    $('tab-carga').classList.add('hidden'); $('nav-carga').classList.remove('bg-guinda-50', 'text-guinda-600', 'font-bold');
    _tabCarga(t); if (t === 'carga') loadCarga();
};
const _entrarCarga = entrar;
entrar = function (u) { _entrarCarga(u); $('nav-carga').style.display = u.modulos.includes('CARGA') ? '' : 'none'; };

// ---- Lectura y validación del archivo ----
var archivoElegido = guard(async input => {
    const f = input.files[0]; CARGA_ROWS = []; $('carga-btn').disabled = true; $('carga-resultado').classList.add('hidden');
    if (!f) return;
    if (typeof XLSX === 'undefined') throw new Error('Falta la librería xlsx.full.min.js en la carpeta assets/js.');
    const wb = XLSX.read(await f.arrayBuffer(), { type: 'array' });
    const m = XLSX.utils.sheet_to_json(wb.Sheets[wb.SheetNames[0]], { header: 1, defval: null, raw: true });
    const hi = m.findIndex((r, i) => i < 15 && r.some(c => nk(c) === 'RFC'));
    if (hi < 0) throw new Error('No se encontró la fila de encabezados (debe existir una columna RFC).');
    const idx = {}; m[hi].forEach((c, i) => { const k = COLS[nk(c)]; if (k && !(k in idx)) idx[k] = i; });
    const falta = OBLIG.filter(k => !(k in idx));
    if (falta.length) throw new Error('Faltan columnas obligatorias: ' + falta.map(nombreCol).join(', '));
    m.slice(hi + 1).forEach((r, j) => {
        if (!r || r.every(c => c === null || String(c).trim() === '')) return;
        const o = { _fila: hi + j + 2 }; Object.keys(idx).forEach(k => o[k] = r[idx[k]]); CARGA_ROWS.push(o);
    });
    CARGA_ARCHIVO = f.name;
    const rfcs = new Set(CARGA_ROWS.map(r => String(r.rfc || '').trim().toUpperCase()));
    $('carga-previa').innerHTML = `<p><b>${esc(f.name)}</b>: ${CARGA_ROWS.length} filas leídas · ${rfcs.size} RFC distintos.</p>
        <p class="text-slate-500">Columnas opcionales detectadas: ${['monto', 'venc'].filter(k => k in idx).map(nombreCol).join(', ') || 'ninguna (se usarán los valores por defecto)'}.</p>`;
    $('carga-previa').classList.remove('hidden');
    $('carga-btn').disabled = CARGA_ROWS.length === 0;
});

var importarExcel = guard(async () => {
    if (!CARGA_ROWS.length) return;
    if (!confirm(`Se reemplazará el padrón visible por las ${CARGA_ROWS.length} filas de "${CARGA_ARCHIVO}".\nLos datos actuales se conservan en el historial y se pueden restaurar.\n\n¿Desea continuar?`)) return;
    $('carga-btn').disabled = true; showToast('Importando… esto puede tardar unos segundos.');
    try {
        const r = await api('carga/importar', { method: 'POST', body: { archivo: CARGA_ARCHIVO, rows: CARGA_ROWS } });
        $('carga-resultado').innerHTML = `<p class="font-bold text-emerald-700">Importación completa (carga #${r.carga_id}).</p>
            <p>${r.leidas} filas leídas · ${r.contribuyentes} contribuyentes · ${r.licencias} licencias · <b>${r.rechazadas} rechazadas</b>.</p>
            ${r.rechazadas ? `<div class="max-h-48 overflow-y-auto border border-slate-200 rounded-xl p-2 text-slate-600">${r.detalle_rechazadas.map(x => `<p>Fila ${x.fila}: ${esc(x.motivo)}</p>`).join('')}${r.rechazadas > 100 ? '<p>… y más.</p>' : ''}</div>` : ''}`;
        $('carga-resultado').classList.remove('hidden'); CARGA_ROWS = []; $('carga-archivo').value = '';
        showToast('Padrón actualizado con el archivo cargado.'); loadCarga(); loadDashboard();
    } catch (x) { showToast(x.message); $('carga-btn').disabled = false; }
});

const loadCarga = guard(async () => {
    const h = await api('carga/historial');
    $('carga-historial').innerHTML = h.map(c => `<tr><td class="p-3 font-mono">${c.id}</td><td class="p-3 font-bold text-slate-800">${esc(c.nombre_archivo)}</td>
        <td class="p-3 text-slate-500">${fdate(c.fecha)}</td><td class="p-3">${esc(c.usuario)}</td><td class="p-3 text-right">${c.contribuyentes}</td>
        <td class="p-3 text-right">${c.licencias}</td><td class="p-3 text-right">${c.rechazadas}</td>
        <td class="p-3 text-center">${+c.activa ? '<span class="bg-emerald-50 text-emerald-700 font-bold px-2 py-0.5 rounded">En uso</span>'
            : `<button onclick="activarCarga(${c.id})" class="text-guinda-600 font-bold hover:underline">Restaurar</button>`}</td></tr>`).join('');
});
var activarCarga = guard(async id => {
    if (!confirm('¿Restaurar esta carga? Será la única que se muestre en el sistema.')) return;
    await api('carga/activar', { method: 'POST', body: { id } });
    showToast('Carga restaurada.'); loadCarga(); loadDashboard();
});
