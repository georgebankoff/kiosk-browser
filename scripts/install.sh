#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh release
mkdir -p "$HOME/Applications"
ditto "dist/Tab.app" "$HOME/Applications/Tab.app"
echo "Installed: $HOME/Applications/Tab.app"
