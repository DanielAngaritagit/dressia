#!/usr/bin/env bash
# Build de la versión web en Render (sitio estático). Render no trae Flutter: se descarga la misma
# versión que se usa en el PC. La configuración llega por variables de entorno de Render.
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.47.9}"
if [ ! -x "$HOME/flutter/bin/flutter" ]; then
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$HOME/flutter"
fi
export PATH="$HOME/flutter/bin:$PATH"
flutter config --no-analytics --no-cli-animations >/dev/null
flutter --version

: "${SUPABASE_URL:?Falta SUPABASE_URL}"
: "${SUPABASE_PUBLISHABLE_KEY:?Falta SUPABASE_PUBLISHABLE_KEY}"
: "${CORREO_DUENO:?Falta CORREO_DUENO}"
printf '{"SUPABASE_URL":"%s","SUPABASE_PUBLISHABLE_KEY":"%s","CORREO_DUENO":"%s"}' \
  "$SUPABASE_URL" "$SUPABASE_PUBLISHABLE_KEY" "$CORREO_DUENO" > config.json

flutter pub get
flutter build web --release --dart-define-from-file=config.json
