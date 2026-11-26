# BUG-11: descarga las librerías (Tailwind, Chart.js, Font Awesome, SheetJS) a assets\vendor para que el sistema
# funcione SIN internet. Ejecutar UNA vez con internet, desde la carpeta Desarrollo:
#     powershell -ExecutionPolicy Bypass -File instalar_librerias.ps1
$ErrorActionPreference = 'Stop'
$v = Join-Path $PSScriptRoot 'assets\vendor'
New-Item -ItemType Directory -Force -Path "$v\fontawesome\css", "$v\fontawesome\webfonts" | Out-Null
$h = @{ 'tailwind.js' = 'https://cdn.tailwindcss.com/3.4.17';
        'chart.umd.min.js' = 'https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js';
        'xlsx.full.min.js' = 'https://cdnjs.cloudflare.com/ajax/libs/xlsx/0.18.5/xlsx.full.min.js';
        'fontawesome\css\all.min.css' = 'https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.4.0/css/all.min.css' }
foreach ($f in 'fa-solid-900','fa-regular-400','fa-brands-400','fa-v4compatibility') {
    foreach ($e in 'woff2','ttf') { $h["fontawesome\webfonts\$f.$e"] = "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.4.0/webfonts/$f.$e" } }
foreach ($k in $h.Keys) { Write-Host "Descargando $k"; Invoke-WebRequest -Uri $h[$k] -OutFile (Join-Path $v $k) -UseBasicParsing }
Write-Host 'Listo. Recargue el sistema con Ctrl+F5.'
