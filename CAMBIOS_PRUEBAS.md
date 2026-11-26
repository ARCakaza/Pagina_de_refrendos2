# Correcciones de la fase de pruebas

| ID | Qué se corrigió |
|----|-----------------|
| BUG-01 / OBS-08 | La tarjeta "Con pagos vencidos" abre Clientes con el filtro "Todos los morosos". |
| BUG-02 / TC-USR | Nuevo menú **Usuarios** (jefe): alta, edición, desactivar/reactivar, restablecer contraseña. |
| BUG-03 / OBS-07 | Envío real por SMTP (`api/mail.php`, datos en `.env`) o `mail()`. En modo SIMULADO los envíos se marcan "simulados" y hay aviso visible. Botón "Enviar correo de prueba". |
| BUG-04 / OBS-06 | Barra de progreso con avance real. |
| BUG-05 | El bloqueo ocurre en el 5.º intento (el contador se calcula en PHP). |
| BUG-06 / OBS-01, 02 | La campana muestra alertas reales; "Mi perfil" permite cambiar la contraseña. |
| BUG-07 / OBS-04 | El alta de contribuyentes está activa y guarda en la base. |
| BUG-08 / OBS-09 | Cancelación de recibos con motivo desde Pagos y Recibos. |
| BUG-09 | El envío va por lotes (parámetro `ENVIO_LOTE`), con opción de pausar, reanudar y reintentar fallidos. |
| BUG-10 | Acceso demo eliminado por completo (botón, ruta de la API, usuario, rol y parámetro; el usuario `demo` ahora es una cuenta normal con rol Jefe y cambio obligatorio de contraseña); `APP_KEY` de ejemplo rechazada (se genera una aleatoria); cambio obligatorio de la contraseña inicial; cabeceras de seguridad. |
| BUG-11 | Librerías locales en `assets/vendor` (script `instalar_librerias.ps1`) con respaldo en CDN. |
| BUG-12 | Umbrales en parámetros (`UMBRAL_DIAS_CRITICA`, `UMBRAL_DIAS_ALERTA`) y visibles en las etiquetas. |
| TC-AUZ-02 | `contribuyentes` y `contribuyente` ahora exigen el módulo CLIENTES; la caja usa `pagos/buscar` (solo RFC y nombre). Logout exige token CSRF. |
| TC-DAS-03 | "Actualizar Datos" recalcula el estatus y solo avisa si salió bien. |
| TC-NOT-02/03 | Se envía el asunto y mensaje editados en pantalla (antes se ignoraban); la vista previa reemplaza variables también en el asunto; la confirmación indica el modo y cuántos se omitirán. |
| TC-AUT-10 | Recuperación de contraseña por correo: "¿Olvidó su contraseña?" envía un enlace de un solo uso (vigencia configurable, solo se guarda su hash), con respuesta idéntica exista o no la cuenta y límites por usuario e IP. Requiere `sql/08` y `APP_URL` en `.env`. |
| OBS-10 | `ui.js` limpio de código simulado. |

Ejecutar `sql/07_correcciones_pruebas.sql` una sola vez después de los scripts 01 a 06, y `sql/08_recuperacion_password.sql` después del 07.
No incluido: SC-01 a SC-06 del Dashboard.
