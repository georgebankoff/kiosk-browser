#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh release
mkdir -p "$HOME/Applications"
ditto "dist/Kiosk Browser.app" "$HOME/Applications/Kiosk Browser.app"
echo "Installed: $HOME/Applications/Kiosk Browser.app"
