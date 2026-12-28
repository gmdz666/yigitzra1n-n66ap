#!/bin/sh
# Chạy 1 lần khi mới tải project về Mac (khi export từ workspace, exec-bit có thể bị mất):
#   bash fix-permissions.sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$ROOT"
find . -type d -exec chmod u+rwx {} +
find . -type f -name '*.sh' -exec chmod u+x {} +
find . -type f -name 'yigitzra1n-gui' -exec chmod u+x {} + 2>/dev/null || true
if [ -d tools/host_bin ]; then
  find tools/host_bin -type f -exec chmod u+x {} + 2>/dev/null || true
fi
if command -v xattr >/dev/null 2>&1; then
  xattr -dr com.apple.quarantine "$ROOT" 2>/dev/null || true
fi
echo "[+] Xong. Chạy: ./yigitzra1n.sh --no-update doctor"
