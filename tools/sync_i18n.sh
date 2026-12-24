#!/usr/bin/env bash
# Copies the shared translations into the phone app. Run after editing computer/internal/app/web/i18n.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
rm -f "$ROOT/phone-app/assets/i18n/"*.json
cp "$ROOT/computer/internal/app/web/i18n/"*.json "$ROOT/phone-app/assets/i18n/"
echo "copied $(ls "$ROOT/phone-app/assets/i18n" | wc -l) files"
