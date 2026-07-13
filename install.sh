#!/usr/bin/env bash
# Installs worklog to ~/.local/bin and makes sure it's on PATH.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"

mkdir -p "$BIN_DIR"
cp "$SCRIPT_DIR/worklog" "$BIN_DIR/worklog"
chmod +x "$BIN_DIR/worklog"

echo "Installed worklog to $BIN_DIR/worklog"

case "$(basename "${SHELL:-}")" in
    zsh) RC="$HOME/.zshrc" ;;
    bash) RC="$HOME/.bashrc" ;;
    *) RC="" ;;
esac

case ":$PATH:" in
    *":$BIN_DIR:"*)
        ;;
    *)
        if [ -n "$RC" ] && [ -f "$RC" ] && grep -qF 'added by worklog installer' "$RC"; then
            echo "$BIN_DIR is already configured in $RC (restart your shell, or run: source $RC)"
        elif [ -n "$RC" ]; then
            echo '' >> "$RC"
            echo '# added by worklog installer' >> "$RC"
            echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$RC"
            echo "Added $BIN_DIR to PATH in $RC (restart your shell, or run: source $RC)"
        else
            echo "warning: $BIN_DIR is not on your PATH. Add it manually, e.g.:"
            echo '  export PATH="$HOME/.local/bin:$PATH"'
        fi
        ;;
esac

echo "Run 'worklog --help' to get started."
