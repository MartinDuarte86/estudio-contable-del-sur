#!/usr/bin/env bash
# ============================================================================
#  Setup del entorno de grabación dentro de WSL2 (Ubuntu).
#  Correlo UNA sola vez:   bash setup_wsl.sh
#  Te va a pedir la contraseña de sudo una vez, al principio.
# ============================================================================
set -euo pipefail

AGG_VERSION="v1.9.0"
NVM_VERSION="v0.40.3"
NODE_VERSION="22"

info(){ printf '\n\033[1;36m==> %s\033[0m\n' "$1"; }
ok(){   printf '    \033[1;32mOK\033[0m %s\n' "$1"; }

# ---------------------------------------------------------------------------
info "1/6  Paquetes de sistema (ffmpeg, asciinema, gh)"
sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends ffmpeg asciinema gh ca-certificates curl
ok "ffmpeg $(ffmpeg -version | head -n1 | cut -d' ' -f3)"
ok "asciinema $(asciinema --version | cut -d' ' -f2)"
ok "gh $(gh --version | head -n1 | cut -d' ' -f3)"

# ---------------------------------------------------------------------------
info "2/6  agg (renderer de asciinema -> gif)"
mkdir -p "$HOME/.local/bin"
if ! command -v agg >/dev/null 2>&1; then
  curl -fsSL -o "$HOME/.local/bin/agg" \
    "https://github.com/asciinema/agg/releases/download/${AGG_VERSION}/agg-x86_64-unknown-linux-musl"
  chmod +x "$HOME/.local/bin/agg"
fi
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
     export PATH="$HOME/.local/bin:$PATH" ;;
esac
ok "agg $("$HOME/.local/bin/agg" --version | cut -d' ' -f2)"

# ---------------------------------------------------------------------------
info "3/6  Node.js nativo de Linux (via nvm)"
# OJO: sin esto, 'npm' resuelve al npm de Windows a través de /mnt/c y rompe todo.
if [ ! -d "$HOME/.nvm" ]; then
  curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh" | bash
fi
export NVM_DIR="$HOME/.nvm"
# shellcheck source=/dev/null
. "$NVM_DIR/nvm.sh"
nvm install "$NODE_VERSION" >/dev/null
nvm alias default "$NODE_VERSION" >/dev/null
ok "node $(node --version)  ($(command -v node))"

# ---------------------------------------------------------------------------
info "4/6  Claude Code"
if ! command -v claude >/dev/null 2>&1; then
  npm install -g @anthropic-ai/claude-code
fi
ok "claude $(claude --version 2>/dev/null || echo instalado)"

# ---------------------------------------------------------------------------
info "5/6  Playwright + Chromium"
npm install -D playwright >/dev/null 2>&1 || npm install -D playwright
sudo "$(command -v npx)" playwright install-deps chromium || npx playwright install-deps chromium
npx playwright install chromium
ok "Chromium listo"

# ---------------------------------------------------------------------------
info "6/6  Verificación final"
faltan=0
for t in ffmpeg ffprobe asciinema agg gh node npm claude; do
  if command -v "$t" >/dev/null 2>&1; then
    printf '    \033[1;32m%-12s\033[0m %s\n' "$t" "$(command -v "$t")"
  else
    printf '    \033[1;31m%-12s FALTA\033[0m\n' "$t"
    faltan=1
  fi
done

echo
if [ "$faltan" -ne 0 ]; then
  echo "Quedaron herramientas sin instalar. Revisá los errores de arriba."
  exit 1
fi

cat <<'FIN'

Entorno listo. Faltan dos autenticaciones que SOLO podés hacer vos
(son interactivas y abren el navegador):

  gh auth login       # cuenta de GitHub, con scope 'repo'
  claude              # login de Claude Code; salí con /exit cuando termine

Después de eso:

  bash grabar_reel.sh

FIN
