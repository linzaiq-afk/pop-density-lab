#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export LISTEN_ADDR="${LISTEN_ADDR:-:8081}"
export STATIC_DIR="${STATIC_DIR:-$ROOT_DIR/frontend}"

PORT="${LISTEN_ADDR##*:}"
echo "Запуск pop-density-lab на http://localhost:${PORT} (без Docker)..."

if [ -x "$ROOT_DIR/pop-density-lab" ]; then
  exec "$ROOT_DIR/pop-density-lab" "$@"
fi

if command -v go >/dev/null 2>&1; then
  cd "$ROOT_DIR/backend"
  exec go run . "$@"
fi

echo "Ошибка: не найден Go и нет готового бинарника pop-density-lab." >&2
echo "Установите Go 1.22+ или скачайте готовый бинарник из GitHub Releases:" >&2
echo "  https://github.com/linzaiq-afk/pop-density-lab/releases/latest" >&2
exit 1
