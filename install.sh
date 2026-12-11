#!/usr/bin/env bash
set -euo pipefail

REPO="linzaiq-afk/pop-density-lab"
PORT="${PORT:-8081}"
VERSION="${VERSION:-latest}"
BIN_PATH="${BIN_PATH:-/usr/local/bin/pop-density-lab}"
SERVICE_NAME="pop-density-lab"
BUILD_FROM_SOURCE="${BUILD_FROM_SOURCE:-0}"

if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then
    exec sudo -E bash "$0" "$@"
  fi
  echo "Запустите скрипт с правами root (например: curl -fsSL ... | sudo bash)" >&2
  exit 1
fi

ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in
  x86_64|amd64) ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *)
    echo "Неподдерживаемая архитектура: $ARCH_RAW" >&2
    exit 1
    ;;
esac

ASSET="pop-density-lab-linux-${ARCH}"
if [ "$VERSION" = "latest" ]; then
  BASE_URL="https://github.com/${REPO}/releases/latest/download"
else
  BASE_URL="https://github.com/${REPO}/releases/download/${VERSION}"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

build_from_repo() {
  local repo_dir="$1"
  if ! command -v go >/dev/null 2>&1; then
    echo "Go не найден для сборки из исходников." >&2
    return 1
  fi
  echo "Собираю standalone-бинарник из исходников (${repo_dir})..."
  rm -rf "${repo_dir}/backend/embedded_frontend"
  cp -r "${repo_dir}/frontend" "${repo_dir}/backend/embedded_frontend"
  trap 'rm -rf "'"${repo_dir}"'/backend/embedded_frontend" "$TMP_DIR"' EXIT
  (
    cd "${repo_dir}/backend"
    CGO_ENABLED=0 go build -tags embed_frontend -trimpath -ldflags="-s -w" -o "${TMP_DIR}/${ASSET}" .
  )
  rm -rf "${repo_dir}/backend/embedded_frontend"
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"

if [ "$BUILD_FROM_SOURCE" = "1" ] && [ -f "${SCRIPT_DIR}/backend/go.mod" ]; then
  build_from_repo "$SCRIPT_DIR"
else
  echo "Скачиваю ${ASSET} из релиза (${VERSION})..."
  if curl -fsSL "${BASE_URL}/${ASSET}" -o "${TMP_DIR}/${ASSET}"; then
    if curl -fsSL "${BASE_URL}/sha256sums.txt" -o "${TMP_DIR}/sha256sums.txt" 2>/dev/null; then
      if grep -q " ${ASSET}\$" "${TMP_DIR}/sha256sums.txt"; then
        (cd "$TMP_DIR" && grep " ${ASSET}\$" sha256sums.txt | sha256sum -c -)
      fi
    fi
  elif [ -f "${SCRIPT_DIR}/backend/go.mod" ]; then
    echo "Релиз недоступен, пробую собрать из локального репозитория..."
    build_from_repo "$SCRIPT_DIR"
  else
    echo "Не удалось скачать ${BASE_URL}/${ASSET}" >&2
    exit 1
  fi
fi

install -m 0755 "${TMP_DIR}/${ASSET}" "$BIN_PATH"
echo "Установлено: ${BIN_PATH}"

if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
  cat >/etc/systemd/system/${SERVICE_NAME}.service <<UNIT
[Unit]
Description=Pop Density Lab Web App (Go standalone, no Docker)
After=network.target

[Service]
Type=simple
Environment="LISTEN_ADDR=:${PORT}"
ExecStart=${BIN_PATH}
Restart=always
RestartSec=3s

[Install]
WantedBy=multi-user.target
UNIT

  systemctl daemon-reload
  systemctl enable "$SERVICE_NAME" >/dev/null
  systemctl restart "$SERVICE_NAME"

  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow "${PORT}/tcp" >/dev/null || true
    echo "Открыт порт ${PORT}/tcp в UFW"
  fi

  sleep 1
  if curl -fsS "http://127.0.0.1:${PORT}/api/health" >/dev/null 2>&1; then
    echo "Сервис ${SERVICE_NAME} запущен и отвечает!"
  else
    echo "Предупреждение: проверьте статус: systemctl status ${SERVICE_NAME}" >&2
  fi
else
  echo "systemd не обнаружен. Запустите вручную:"
  echo "  LISTEN_ADDR=:${PORT} ${BIN_PATH}"
fi

PUB_IP="$(curl -fsS --max-time 3 https://api.ipify.org 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}' || echo 'localhost')"
echo ""
echo "Готово! Приложение доступно:"
echo "  Локально:  http://localhost:${PORT}"
echo "  Внешний:   http://${PUB_IP}:${PORT}"
echo "  API:       http://localhost:${PORT}/api/health"
