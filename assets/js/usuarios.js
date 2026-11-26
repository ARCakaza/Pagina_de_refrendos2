/* Correcciones de la fase de pruebas: gestión de usuarios (BUG-02), perfil y contraseña (BUG-06/10),
   alertas reales de la campana (BUG-06) y cancelación de recibos (BUG-08).
   Se carga DESPUÉS de app.js y carga.js; agrega su propio menú, pantalla y ventanas. */
const modal = (id, titulo, cuerpo, ancho = 'max-w-md') => `<div id="${id}" class="fixed inset-0 z-50 flex items-center justify-center bg-slate-900 bg-opacity-60 backdrop-blur-sm hidden">
  <div class="bg-white w-full ${ancho} rounded-2xl shadow-2xl border border-slate-200 overflow-hidden m-4"><div class="bg-guinda-600 p-4 text-white font-bold text-sm">${titulo}</div>${cuerpo}</div></div>`;
const campo = (id, label, extra = '') => `<div><label class="block font-bold text-slate-700 mb-1">${label}</label><input id="${id}" ${extra} class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl focus:ring-2 focus:ring-guinda-600 focus:outline-none"></div>`;
const btnsForm = (cancelar) => `<div class="pt-3 border-t border-slate-100 flex justify-end gap-2">${cancelar}<button type="submit" class="px-5 py-2 bg-guinda-600 hover:bg-guinda-700 text-white rounded-xl font-bold disabled:opacity-50">Guardar</button></div>`;
const btnCancelar = id => `<button type="button" onclick="closeModal('${id}')" class="px-4 py-2 border border-slate-200 text-slate-600 rounded-xl font-bold">Cancelar</button>`;
let USUARIOS_ROLES = [], USR_EDIT = 0, REC_CANCELAR = '';

(() => {
    const nav = $('nav-pagos').cloneNode(true);
    nav.id = 'nav-usuarios'; nav.setAttribute('onclick', "switchTab('usuarios')"); nav.style.display = 'none';
    nav.querySelector('i').className = 'fa-solid fa-user-shield text-base w-5 text-center'; nav.querySelector('.sidebar-text').textContent = 'Usuarios';
    $('nav-pagos').after(nav);
    const tab = document.createElement('div'); tab.id = 'tab-usuarios'; tab.className = 'hidden space-y-6 animate-fade-in';
    tab.innerHTML = `<div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4"><div><h2 class="text-xl font-black text-slate-800 tracking-tight">Gestión de Usuarios</h2>
      <p class="text-xs text-slate-500">Alta, edición, desactivación y restablecimiento de contraseña. Los usuarios desactivados no pueden entrar, pero su historial se conserva.</p></div>
      <button onclick="abrirUsuario()" class="px-4 py-2.5 bg-guinda-600 hover:bg-guinda-700 text-white font-bold text-xs rounded-xl shadow-md flex items-center gap-2"><i class="fa-solid fa-user-plus"></i><span>Nuevo usuario</span></button></div>
      <div class="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-x-auto"><table class="w-full text-left text-xs"><thead><tr class="bg-slate-50 uppercase text-[10px] text-slate-500">
      <th class="p-3">Usuario</th><th class="p-3">Nombre</th><th class="p-3">Correo</th><th class="p-3">Rol</th><th class="p-3">Estado</th><th class="p-3">Último acceso</th><th class="p-3 text-center">Acciones</th></tr></thead>
      <tbody id="tbody-usuarios" class="divide-y divide-slate-100 font-medium"></tbody></table></div>`;
    document.querySelector('main').appendChild(tab);
    document.body.insertAdjacentHTML('beforeend',
      modal('modal-usuario', '<span id="usr-titulo">Usuario</span>', `<form onsubmit="guardarUsuario(event)" class="p-6 space-y-3 text-xs">${campo('usr-usuario', 'Usuario (inicio de sesión)', 'required maxlength="40"')}${campo('usr-nombre', 'Nombre completo', 'required maxlength="120"')}${campo('usr-correo', 'Correo electrónico', 'type="email" required maxlength="120"')}
        <div><label class="block font-bold text-slate-700 mb-1">Rol</label><select id="usr-rol" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl"></select></div>${btnsForm(btnCancelar('modal-usuario'))}</form>`) +
      modal('modal-temp', 'Contraseña temporal', `<div class="p-6 space-y-3 text-xs"><p>Entregue esta contraseña al usuario. <b>Solo se muestra ahora</b>; en su primer acceso el sistema le pedirá cambiarla.</p>
        <p class="font-mono text-base font-bold text-guinda-700 bg-guinda-50 border border-guinda-100 rounded-xl p-3 text-center select-all" id="temp-pass"></p>
        <div class="flex justify-end"><button onclick="closeModal('modal-temp')" class="px-5 py-2 bg-guinda-600 text-white rounded-xl font-bold">Listo</button></div></div>`) +
      modal('modal-pass', '<span id="pass-titulo">Mi perfil y contraseña</span>', `<form onsubmit="cambiarPassword(event)" class="p-6 space-y-3 text-xs"><p id="pass-aviso" class="hidden bg-amber-50 border border-amber-200 text-amber-800 rounded-xl p-3 font-semibold">Por seguridad debe cambiar su contraseña inicial antes de continuar.</p>
        <p id="pass-error" class="hidden bg-red-50 border border-red-200 text-red-700 rounded-xl p-3 font-semibold"></p>
        <p class="text-slate-500">Usuario: <b id="pass-usuario"></b> · Rol: <b id="pass-rol"></b></p>${campo('pass-actual', 'Contraseña actual', 'type="password" required autocomplete="current-password"')}${campo('pass-nueva', 'Nueva contraseña (mínimo 10, con mayúsculas, minúsculas y números)', 'type="password" required minlength="10" autocomplete="new-password"')}
        ${campo('pass-nueva2', 'Repita la nueva contraseña', 'type="password" required autocomplete="new-password"')}<div id="pass-botones">${btnsForm(btnCancelar('modal-pass'))}</div></form>`) +
      modal('modal-cancelar', 'Cancelar recibo', `<form onsubmit="confirmarCancelacion(event)" class="p-6 space-y-3 text-xs"><p>Se cancelará el recibo <b id="canc-folio"></b> y el adeudo volverá a quedar vigente. Esta acción queda en la bitácora.</p>
        <div><label class="block font-bold text-slate-700 mb-1">Motivo (obligatorio, mínimo 10 caracteres)</label><textarea id="canc-motivo" required minlength="10" maxlength="255" rows="3" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl"></textarea></div>${btnsForm(btnCancelar('modal-cancelar')).replace('>Guardar<', '>Cancelar recibo<')}</form>`));
})();

// ---- Integración con el resto de la aplicación ----
const _tabUsr = switchTab;
switchTab = function (t) { $('tab-usuarios').classList.add('hidden'); $('nav-usuarios').classList.remove('bg-guinda-50', 'text-guinda-600', 'font-bold'); _tabUsr(t); if (t === 'usuarios') loadUsuarios(); };
const _entrarUsr = entrar;
entrar = function (u) {
    _entrarUsr(u); $('nav-usuarios').style.display = u.modulos.includes('USUARIOS') ? '' : 'none';
    cargarAlertas(); clearInterval(window._alTimer); window._alTimer = setInterval(cargarAlertas, 120000);
    if (+u.debe_cambiar_password) abrirPerfil(true);
};
const _logoutUsr = logout; logout = async function () { clearInterval(window._alTimer); $('alert-dropdown')?.classList.add('hidden'); return _logoutUsr(); };

// ---- Usuarios ----
const loadUsuarios = guard(async () => {
    const d = await api('usuarios'); USUARIOS_ROLES = d.roles;
    $('usr-rol').innerHTML = d.roles.map(r => `<option value="${r.id}">${esc(r.nombre)}</option>`).join('');
    $('tbody-usuarios').innerHTML = d.rows.map(u => `<tr class="${+u.activo ? '' : 'opacity-50'}"><td class="p-3 font-mono font-bold">${esc(u.usuario)}</td><td class="p-3">${esc(u.nombre_completo)}</td><td class="p-3">${esc(u.correo || '—')}</td><td class="p-3">${esc(u.rol)}</td>
      <td class="p-3">${+u.activo ? (+u.bloqueado ? '<span class="text-amber-600 font-bold">Bloqueado</span>' : 'Activo') : '<span class="text-slate-500">Desactivado</span>'}${+u.debe_cambiar_password ? '<br><span class="text-[10px] text-slate-400">Pendiente cambiar contraseña</span>' : ''}</td>
      <td class="p-3 text-slate-500">${fdate(u.ultimo_acceso)}</td><td class="p-3 text-center whitespace-nowrap">${`
      <button onclick='abrirUsuario(${JSON.stringify(u).replace(/'/g, '&#39;')})' title="Editar" class="p-1.5 text-slate-500 hover:text-guinda-600 rounded-lg"><i class="fa-solid fa-pen"></i></button>
      <button onclick="restablecerUsuario(${u.id})" title="Restablecer contraseña y desbloquear" class="p-1.5 text-slate-500 hover:text-guinda-600 rounded-lg"><i class="fa-solid fa-key"></i></button>
      <button onclick="estadoUsuario(${u.id}, ${+u.activo ? 0 : 1})" title="${+u.activo ? 'Desactivar' : 'Reactivar'}" class="p-1.5 text-slate-500 hover:text-guinda-600 rounded-lg"><i class="fa-solid ${+u.activo ? 'fa-user-slash' : 'fa-user-check'}"></i></button>`}</td></tr>`).join('');
});
function abrirUsuario(u) {
    USR_EDIT = u ? u.id : 0; $('usr-titulo').innerText = u ? 'Editar usuario' : 'Nuevo usuario';
    $('usr-usuario').value = u?.usuario || ''; $('usr-usuario').disabled = !!u; $('usr-nombre').value = u?.nombre_completo || ''; $('usr-correo').value = u?.correo || ''; if (u) $('usr-rol').value = u.rol_id;
    openModal('modal-usuario');
}
async function guardarUsuario(e) {
    e.preventDefault(); const btn = e.submitter; btn.disabled = true;
    try {
        const b = { id: USR_EDIT, usuario: $('usr-usuario').value, nombre_completo: $('usr-nombre').value, correo: $('usr-correo').value, rol_id: +$('usr-rol').value };
        const r = await api(USR_EDIT ? 'usuarios/editar' : 'usuarios/crear', { method: 'POST', body: b });
        closeModal('modal-usuario'); showToast(USR_EDIT ? 'Usuario actualizado.' : 'Usuario creado.'); if (r.password_temporal) mostrarTemporal(r.password_temporal); loadUsuarios();
    } catch (x) { showToast(x.message); } finally { btn.disabled = false; }
}
const mostrarTemporal = p => { $('temp-pass').innerText = p; openModal('modal-temp'); };
const restablecerUsuario = guard(async id => { if (!confirm('¿Restablecer la contraseña de este usuario? Se generará una temporal y se desbloqueará la cuenta.')) return; mostrarTemporal((await api('usuarios/restablecer', { method: 'POST', body: { id } })).password_temporal); loadUsuarios(); });
const estadoUsuario = guard(async (id, activo) => { if (!confirm(activo ? '¿Reactivar este usuario?' : '¿Desactivar este usuario? Ya no podrá iniciar sesión (su historial se conserva).')) return; await api('usuarios/estado', { method: 'POST', body: { id, activo } }); showToast(activo ? 'Usuario reactivado.' : 'Usuario desactivado.'); loadUsuarios(); });

// ---- Perfil y cambio de contraseña ----
function abrirPerfil(forzado) {
    $('user-dropdown')?.classList.add('hidden');
    $('pass-usuario').innerText = ME.usuario; $('pass-rol').innerText = ME.rol_nombre; $('pass-aviso').classList.toggle('hidden', !forzado);
    $('pass-botones').innerHTML = `<div class="pt-3 border-t border-slate-100 flex justify-end gap-2">${forzado ? '' : btnCancelar('modal-pass')}<button type="submit" class="px-5 py-2 bg-guinda-600 text-white rounded-xl font-bold">Cambiar contraseña</button></div>`;
    ['pass-actual', 'pass-nueva', 'pass-nueva2'].forEach(i => $(i).value = ''); $('pass-error').classList.add('hidden'); openModal('modal-pass');
}
async function cambiarPassword(e) {
    e.preventDefault(); const err = m => { $('pass-error').innerText = m; $('pass-error').classList.remove('hidden'); };
    $('pass-error').classList.add('hidden');
    if ($('pass-nueva').value !== $('pass-nueva2').value) return err('Las contraseñas nuevas no coinciden.');
    try { await api('perfil/password', { method: 'POST', body: { actual: $('pass-actual').value, nueva: $('pass-nueva').value } }); ME.debe_cambiar_password = 0; closeModal('modal-pass'); showToast('Contraseña actualizada.'); }
    catch (x) { err(x.message); }
}

// ---- Campana con alertas reales ----
const cargarAlertas = async () => {
    try {
        const a = await api('alertas'), n = a.filter(x => x.nivel !== 'info').length;
        $('alert-badge').classList.toggle('hidden', n === 0);
        const col = { alta: 'text-guinda-700', media: 'text-amber-700', info: 'text-slate-500' };
        $('alert-lista').innerHTML = a.map((x, i) => `<button onclick="irAlerta('${x.ir}')" class="w-full text-left px-3 py-2 hover:bg-slate-50 ${col[x.nivel]}"><i class="fa-solid ${x.nivel === 'info' ? 'fa-circle-info' : 'fa-triangle-exclamation'} mr-1"></i>${esc(x.texto)}</button>`).join('') || '<p class="px-3 py-3 text-slate-400">No hay notificaciones pendientes.</p>';
    } catch { }
};
function toggleAlertas() { $('user-dropdown').classList.add('hidden'); $('alert-dropdown').classList.toggle('hidden'); if (!$('alert-dropdown').classList.contains('hidden')) cargarAlertas(); }
function irAlerta(d) { $('alert-dropdown').classList.add('hidden'); const [t, f] = d.split(':'); if (t === 'clientes') irAClientes(f || 'todos'); else switchTab(t); }

// ---- Cancelación de recibos (BUG-08) ----
function cancelarRecibo(folio) { REC_CANCELAR = folio; $('canc-folio').innerText = folio; $('canc-motivo').value = ''; openModal('modal-cancelar'); }
async function confirmarCancelacion(e) {
    e.preventDefault(); const btn = e.submitter; btn.disabled = true;
    try { await api('pagos/cancelar', { method: 'POST', body: { folio: REC_CANCELAR, motivo: $('canc-motivo').value } }); closeModal('modal-cancelar'); showToast('Recibo cancelado.'); loadPagos(); }
    catch (x) { showToast(x.message); } finally { btn.disabled = false; }
}
// ---- Recuperación de contraseña por correo (TC-AUT-10) ----
// Paso 1: "¿Olvidó su contraseña?" pide el enlace. Paso 2: el enlace del correo abre index.html#restablecer=<token> y muestra el formulario de nueva contraseña.
const PANELES_LOGIN = ['login-form', 'forgot-form', 'reset-form'];
function mostrarPanel(p) { PANELES_LOGIN.forEach(id => $(id).classList.toggle('hidden', id !== p)); }
const tokenDeUrl = () => (location.hash.match(/^#restablecer=([a-f0-9]{64})$/) || [])[1] || null;
function olvido() { mostrarPanel('forgot-form'); $('forgot-id').value = $('login-email').value; $('forgot-id').focus(); }
function volverLogin() { history.replaceState(null, '', location.pathname + location.search); $('reset-pass').value = $('reset-pass2').value = ''; mostrarPanel('login-form'); }
const enviarRecuperacion = guard(async e => {
    e.preventDefault();
    const d = await api('auth/recuperar', { method: 'POST', body: { usuario: $('forgot-id').value } });
    showToast(d.mensaje); volverLogin();
});
const restablecerPassword = guard(async e => {
    e.preventDefault();
    if ($('reset-pass').value !== $('reset-pass2').value) return showToast('Las contraseñas no coinciden.');
    await api('auth/restablecer', { method: 'POST', body: { token: tokenDeUrl(), nueva: $('reset-pass').value } });
    volverLogin(); showToast('Contraseña actualizada. Ya puede iniciar sesión con la nueva.');
});
if (tokenDeUrl()) mostrarPanel('reset-form');
