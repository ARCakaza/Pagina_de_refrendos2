/* Utilidades de interfaz (menú lateral, pestañas, ventanas modales y avisos).
   La lógica de datos está en app.js, carga.js y usuarios.js.
   OBS-10: se eliminó el código simulado (datos de ejemplo, eliminarCliente, envío falso) que app.js ya reemplazaba. */
let isSidebarCollapsed = false;
let chartRecaudacionRef = null;
let chartEstatusRef = null;

function toggleUserDropdown() {
    document.getElementById('alert-dropdown')?.classList.add('hidden');
    document.getElementById('user-dropdown').classList.toggle('hidden');
}

function toggleSidebar() {
    const sidebar = document.getElementById('sidebar');
    isSidebarCollapsed = !isSidebarCollapsed;
    sidebar.classList.toggle('sidebar-collapsed', isSidebarCollapsed);
    sidebar.classList.toggle('sidebar-expanded', !isSidebarCollapsed);
}

function switchTab(tabName) {
    ['dashboard', 'clientes', 'envio', 'pagos'].forEach(t => {
        document.getElementById(`tab-${t}`).classList.add('hidden');
        document.getElementById(`nav-${t}`)?.classList.remove('bg-guinda-50', 'text-guinda-600', 'font-bold');
    });
    document.getElementById(`tab-${tabName}`).classList.remove('hidden');
    document.getElementById(`nav-${tabName}`)?.classList.add('bg-guinda-50', 'text-guinda-600', 'font-bold');
}

function openModal(id) { document.getElementById(id).classList.remove('hidden'); }
function closeModal(id) { document.getElementById(id).classList.add('hidden'); }

let _toastTimer = null;
function showToast(msg) {
    const toast = document.getElementById('toast');
    document.getElementById('toast-message').innerText = msg;
    toast.classList.remove('hidden');
    clearTimeout(_toastTimer);
    _toastTimer = setTimeout(() => toast.classList.add('hidden'), 5000);
}
