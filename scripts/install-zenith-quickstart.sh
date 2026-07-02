#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VAULT="$HOME/Zenith Quickstart Vault"
mkdir -p "$VAULT" "$HOME/.hermes/skills" "$HOME/.hermes/plugins"
if [[ -d "$ROOT/vault-template" ]]; then cp -R "$ROOT/vault-template/"* "$VAULT/" 2>/dev/null || true; fi
if [[ -d "$ROOT/hermes/skills" ]]; then cp -R "$ROOT/hermes/skills/"* "$HOME/.hermes/skills/"; fi
if [[ -d "$ROOT/hermes/plugins/local-vault" ]]; then rm -rf "$HOME/.hermes/plugins/local-vault"; cp -R "$ROOT/hermes/plugins/local-vault" "$HOME/.hermes/plugins/local-vault"; hermes plugins enable local-vault || true; fi
echo "Zenith Quickstart package install complete. Restart Hermes, cd into '$VAULT', then paste hermes-init.md."
