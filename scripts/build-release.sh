#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="${ROOT_DIR}/dist"
BACKEND_DIR="${ROOT_DIR}/backend"

rm -rf "$DIST_DIR" "${BACKEND_DIR}/embedded_frontend"
mkdir -p "$DIST_DIR"
cp -r "${ROOT_DIR}/frontend" "${BACKEND_DIR}/embedded_frontend"
trap 'rm -rf "${BACKEND_DIR}/embedded_frontend"' EXIT

TARGETS=(
  "linux amd64 pop-density-lab-linux-amd64"
  "linux arm64 pop-density-lab-linux-arm64"
  "windows amd64 pop-density-lab-windows-amd64.exe"
  "darwin amd64 pop-density-lab-darwin-amd64"
  "darwin arm64 pop-density-lab-darwin-arm64"
)

cd "$BACKEND_DIR"
for item in "${TARGETS[@]}"; do
  read -r GOOS GOARCH OUT <<<"$item"
  echo "Building ${OUT} (${GOOS}/${GOARCH})..."
  CGO_ENABLED=0 GOOS="$GOOS" GOARCH="$GOARCH" \
    go build -tags embed_frontend -trimpath -ldflags="-s -w" -o "${DIST_DIR}/${OUT}" .
done

cd "$DIST_DIR"
sha256sum pop-density-lab-* > sha256sums.txt
ls -lh "$DIST_DIR"
