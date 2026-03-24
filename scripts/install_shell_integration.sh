#!/usr/bin/env bash
set -euo pipefail

BASHRC="${1:-$HOME/.bashrc}"
MARKER_START="# >>> openclaw-rebuild >>>"
MARKER_END="# <<< openclaw-rebuild <<<"

if [[ "${BASHRC}" == "--help" || "${BASHRC}" == "-h" ]]; then
  cat <<'EOF'
Usage: scripts/install_shell_integration.sh [path-to-bashrc]
Adds/refreshes a managed OpenClaw shell block:
- ~/.npm-global/bin in PATH
- OpenClaw completion source (if present)
- secrets.env auto-load (if present)
EOF
  exit 0
fi

touch "$BASHRC"
tmp="$(mktemp)"

awk -v s="$MARKER_START" -v e="$MARKER_END" '
  $0 == s { skip=1; next }
  $0 == e { skip=0; next }
  !skip { print }
' "$BASHRC" > "$tmp"

cat >>"$tmp" <<'EOF'
# >>> openclaw-rebuild >>>
export PATH="$HOME/.npm-global/bin:$PATH"
if [ -f "$HOME/.openclaw/completions/openclaw.bash" ]; then
  source "$HOME/.openclaw/completions/openclaw.bash"
fi
if [ -f "$HOME/.openclaw/secrets.env" ]; then
  set -a
  . "$HOME/.openclaw/secrets.env"
  set +a
fi
# <<< openclaw-rebuild <<<
EOF

cp "$tmp" "$BASHRC"
rm -f "$tmp"
echo "Updated shell integration block in $BASHRC"
