# Compila la versión web (PC) y la deja servida por el Apache local en http://localhost/armario-web/
# Requiere config.json (copie config.example.json y complete los datos).
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$env:Path = "C:\src\flutter\bin;" + $env:Path
if (-not (Test-Path config.json)) { throw 'Falta config.json (copie config.example.json y complételo).' }
flutter build web --release --base-href /armario-web/ --dart-define-from-file=config.json
$destino = Join-Path (Split-Path $PSScriptRoot -Parent) 'armario-web'
if (Test-Path $destino) { Remove-Item $destino -Recurse -Force }
Copy-Item build\web $destino -Recurse
Write-Host "Listo: abre http://localhost/armario-web/ (Chrome/Edge: menú → Instalar app, para tenerla como aplicación)"
