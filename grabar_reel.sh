#!/usr/bin/env bash
# ============================================================================
#  Graba la sesión de Claude Code, captura el sitio publicado y arma el reel
#  vertical (1080x1920) para Instagram.
#
#  Correr DENTRO de WSL2 (Ubuntu), después de haber corrido setup_wsl.sh:
#      bash grabar_reel.sh
# ============================================================================
set -euo pipefail

# ---- Ajustá estos tres valores si querés otro largo de reel (60-90s) ----
TARGET_TOTAL=80
TARGET_TERMINAL=55
TARGET_BROWSER=20
# ---- Parámetros de video ----
FPS=30
W=1080
H=1920
# ---------------------------------------------------------------------

# --- nvm no se carga solo en shells no interactivos ---
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
# shellcheck source=/dev/null
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
export PATH="$HOME/.local/bin:$PATH"

# ---------------------------------------------------------------------------
echo "0) Chequeos previos..."

if [[ "$PWD" == /mnt/* ]]; then
  echo "   AVISO: estás trabajando en $PWD (disco de Windows montado)."
  echo "   El I/O de /mnt/c es MUY lento y Playwright puede tardar de más."
  echo "   Recomendado: copiar el proyecto a ~/ dentro de WSL y correrlo desde ahí."
  echo
fi

faltan=0
for t in claude gh asciinema agg ffmpeg ffprobe node awk; do
  if ! command -v "$t" >/dev/null 2>&1; then
    echo "   FALTA: $t"
    faltan=1
  fi
done
if [ "$faltan" -ne 0 ]; then
  echo "   Corré primero:  bash setup_wsl.sh"
  exit 1
fi

# node tiene que ser el de Linux, no el de Windows vía /mnt/c
if [[ "$(command -v node)" == /mnt/* ]]; then
  echo "   ERROR: 'node' está resolviendo al Node de Windows ($(command -v node))."
  echo "   Instalá Node nativo en WSL con setup_wsl.sh y volvé a intentar."
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "   ERROR: gh no está autenticado dentro de WSL. Corré:  gh auth login"
  exit 1
fi

if [ ! -f prompt.txt ]; then
  echo "   ERROR: no encuentro prompt.txt en $PWD"
  exit 1
fi
if [ ! -f capturar_landing.mjs ]; then
  echo "   ERROR: no encuentro capturar_landing.mjs en $PWD"
  exit 1
fi
echo "   Todo en orden."

# ---------------------------------------------------------------------------
echo "1) Grabando la sesión de Claude Code..."
rm -f url.txt

# asciinema toma el tamaño de la terminal del TTY. Si no hay TTY (por ejemplo,
# lanzado desde un script o desde PowerShell), graba un cast de 0x0 y después
# agg renderiza un gif vacío. Por eso forzamos una pty con tamaño explícito.
# 'claude -p' corre con permisos restringidos y deniega escrituras y gh, así que
# el agente no puede completar el flujo. Le damos una allowlist acotada: Write/Edit
# más Bash limitado a los comandos que el prompt necesita. NO es shell libre: si
# pide un comando fuera de la lista, falla en vez de ejecutarlo.
cat > .rec_claude.sh <<'CLAUDE'
#!/usr/bin/env bash
claude -p "$(cat prompt.txt)" \
  --allowedTools \
    "Read" "Write" "Edit" "Glob" "Grep" "TodoWrite" \
    "Bash(git:*)" "Bash(gh:*)" "Bash(mkdir:*)" "Bash(ls:*)" \
    "Bash(cat:*)" "Bash(cp:*)" "Bash(mv:*)" "Bash(chmod:*)" \
    "Bash(sleep:*)" "Bash(curl:*)" "Bash(test:*)" "Bash(echo:*)"
CLAUDE
chmod +x .rec_claude.sh

cat > .rec_inner.sh <<'INNER'
#!/usr/bin/env bash
stty rows 34 cols 120 2>/dev/null || true
asciinema rec sesion.cast --overwrite -c 'bash .rec_claude.sh'
INNER
chmod +x .rec_inner.sh

if [ -t 1 ]; then
  bash .rec_inner.sh
else
  echo "   (sin TTY: creo una pty de 120x34 con 'script')"
  script -qec "bash .rec_inner.sh" /dev/null
fi
rm -f .rec_inner.sh .rec_claude.sh

# Validación: un cast de 0x0 arruina todo el render posterior.
CAST_W=$(head -n1 sesion.cast | sed -n 's/.*"width": *\([0-9]*\).*/\1/p')
if [ -z "$CAST_W" ] || [ "$CAST_W" -eq 0 ]; then
  echo "   ERROR: el cast quedó con ancho 0. agg no puede renderizarlo."
  exit 1
fi
echo "   cast OK (${CAST_W} columnas)"

if [ ! -f url.txt ]; then
  echo "No encontré url.txt: el agente no terminó bien o no escribió la URL final."
  exit 1
fi
URL=$(tr -d '[:space:]' < url.txt)
echo "   URL detectada: $URL"

# ---------------------------------------------------------------------------
echo "2) Ajustando velocidad del clip de terminal para que entre en ${TARGET_TERMINAL}s..."
SPEED=2
for i in 1 2 3 4 5; do
  agg --idle-time-limit 2 --speed "$SPEED" --fps-cap "$FPS" sesion.cast terminal_raw.gif
  ffmpeg -y -loglevel error -i terminal_raw.gif -r "$FPS" \
    -c:v libx264 -pix_fmt yuv420p -crf 20 terminal_raw.mp4
  DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 terminal_raw.mp4)
  DUR_INT=${DUR%.*}
  echo "   intento $i: speed=${SPEED}x -> duración=${DUR_INT}s"
  if [ "$DUR_INT" -le "$TARGET_TERMINAL" ]; then
    break
  fi
  SPEED=$(awk "BEGIN{print $SPEED * 1.6}")
done

# ---------------------------------------------------------------------------
echo "3) Pasando el clip de terminal a formato vertical con fondo blureado..."
ffmpeg -y -loglevel error -i terminal_raw.mp4 -filter_complex \
  "[0:v]split=2[bg][fg]; \
   [bg]scale=${W}:${H}:force_original_aspect_ratio=increase,crop=${W}:${H},gblur=sigma=25[bg2]; \
   [fg]scale=${W}:-2[fg2]; \
   [bg2][fg2]overlay=(W-w)/2:(H-h)/2,fps=${FPS},format=yuv420p" \
  -c:v libx264 -crf 20 -preset medium terminal_vertical.mp4

# ---------------------------------------------------------------------------
echo "4) Capturando el sitio final publicado (${TARGET_BROWSER}s de scroll)..."
rm -rf videos_tmp && mkdir videos_tmp
node capturar_landing.mjs "$URL" "$TARGET_BROWSER"
WEBM=$(ls -t videos_tmp/*.webm | head -n1)
ffmpeg -y -loglevel error -i "$WEBM" \
  -vf "scale=${W}:${H},fps=${FPS},format=yuv420p" \
  -c:v libx264 -crf 20 -preset medium sitio_vertical.mp4

# ---------------------------------------------------------------------------
# Los dos clips vienen de fuentes distintas, así que se re-encodean al
# concatenar. Con '-c copy' el concat sale glitcheado o directamente falla.
echo "5) Concatenando terminal + sitio final..."
ffmpeg -y -loglevel error -i terminal_vertical.mp4 -i sitio_vertical.mp4 \
  -filter_complex "[0:v][1:v]concat=n=2:v=1:a=0,format=yuv420p" \
  -c:v libx264 -crf 20 -preset medium reel_bruto.mp4

# ---------------------------------------------------------------------------
echo "6) Recorte de seguridad a ${TARGET_TOTAL}s máximo..."
ffmpeg -y -loglevel error -i reel_bruto.mp4 -t "$TARGET_TOTAL" \
  -c:v libx264 -crf 20 -preset medium -movflags +faststart reel_final.mp4

DUR_FINAL=$(ffprobe -v error -show_entries format=duration -of csv=p=0 reel_final.mp4 | cut -d. -f1)
echo
echo "Listo: reel_final.mp4 (${W}x${H}, ${DUR_FINAL}s)"
echo "Sitio publicado: $URL"
