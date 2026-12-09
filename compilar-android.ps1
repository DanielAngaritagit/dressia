# Compila el APK de Android (release) y lo publica para el celular. Requiere config.json.
# Resultado: build\app\outputs\flutter-apk\app-release.apk, copiado como MiArmario.apk a OneDrive.
# Además lo sube a Firebase App Distribution (grupo «yo», mismo proyecto que Visión): la app App Tester
# del celular avisa la actualización. Con -SinFirebase no se sube.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$env:Path = "C:\src\flutter\bin;" + $env:Path
if (-not (Test-Path config.json)) { throw 'Falta config.json (copie config.example.json y complételo).' }

# Número de versión que siempre sube (cantidad de commits): el celular reconoce cada APK como actualización
$build = [int](git -C $PSScriptRoot rev-list --count HEAD 2>$null) + 1
flutter build apk --release --build-number=$build --dart-define-from-file=config.json
$apk = "$PSScriptRoot\build\app\outputs\flutter-apk\app-release.apk"
if ($env:OneDrive -and (Test-Path $env:OneDrive)) {
  Copy-Item $apk "$env:OneDrive\MiArmario.apk" -Force
  Write-Host "Listo: $apk (copiado a $env:OneDrive\MiArmario.apk)"
} else { Write-Host "Listo: $apk" }

# Firebase App Distribution (proyecto vision-513105, app «Mi Armario»)
$appId = '1:1091267555355:android:d0e6f0994b3f4f4b93c8be'
if ($args -notcontains '-SinFirebase' -and (Get-Command firebase -ErrorAction SilentlyContinue)) {
  $notas = (git -C $PSScriptRoot log -1 --format=%s 2>$null) + " (versión $build)"
  firebase appdistribution:distribute $apk --app $appId --project vision-513105 --groups yo --release-notes $notas
  if ($LASTEXITCODE -eq 0) { Write-Host "Subida a Firebase App Distribution: el celular avisará la actualización." }
  else { Write-Host "No se pudo subir a Firebase (¿falta «firebase login» o el grupo «yo»?). El APK de OneDrive sí está listo." }
}
