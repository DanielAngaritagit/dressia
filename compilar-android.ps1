# Compila el APK de Android (release) y lo publica para el celular. Requiere config.json.
# Resultado: build\app\outputs\flutter-apk\app-release.apk, copiado como DRESSIA.apk a OneDrive.
# Además lo sube a Firebase App Distribution (proyecto propio mi-armario-54770, grupo «yo»): la app App Tester
# del celular avisa la actualización. Con -SinFirebase no se sube.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$env:Path = "C:\src\flutter\bin;" + $env:Path
if (-not (Test-Path config.json)) { throw 'Falta config.json (copie config.example.json y complételo).' }

# Número de versión que siempre sube (cantidad de commits): el celular reconoce cada APK como actualización
$build = [int](git -C $PSScriptRoot rev-list --count HEAD 2>$null) + 1
# Flutter escribe avisos por stderr (p. ej. versión del SDK de Android): en Windows PowerShell 5.1 eso
# no debe cortar el script; lo que cuenta es su código de salida.
$ErrorActionPreference = 'Continue'
flutter build apk --release --build-number=$build --dart-define-from-file=config.json 2>&1 | ForEach-Object { "$_" }
if ($LASTEXITCODE -ne 0) { throw "flutter build apk falló (código $LASTEXITCODE)." }
$ErrorActionPreference = 'Stop'
$apk ="$PSScriptRoot\build\app\outputs\flutter-apk\app-release.apk"
if ($env:OneDrive -and (Test-Path $env:OneDrive)) {
  Copy-Item $apk "$env:OneDrive\DRESSIA.apk" -Force
  Write-Host "Listo: $apk (copiado a $env:OneDrive\DRESSIA.apk)"
} else { Write-Host "Listo: $apk" }

# Firebase App Distribution (proyecto mi-armario-54770, app «DRESSIA»)
$proyecto = 'mi-armario-54770'
$appId = '1:1000849311414:android:b33a22f6e5d74462264817'
if ($args -notcontains '-SinFirebase' -and (Get-Command firebase -ErrorAction SilentlyContinue)) {
  $notas = (git -C $PSScriptRoot log -1 --format=%s 2>$null) + " (versión $build)"
  firebase appdistribution:distribute $apk --app $appId --project $proyecto --groups yo --release-notes $notas
  if ($LASTEXITCODE -eq 0) { Write-Host "Subida a Firebase App Distribution: el celular avisará la actualización." }
  else { Write-Host "No se pudo subir a Firebase (¿falta «firebase login» o el grupo «yo»?). El APK de OneDrive sí está listo." }
}
