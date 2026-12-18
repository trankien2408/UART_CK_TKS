#!/usr/bin/env bash
# Khoi dong cau noi tao 2 cong Terminal ao (/tmp/ttySPI va /tmp/ttyUART) tu 1 cap ESP32
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PORT="${1:-/dev/ttyUSB0}"
BAUD="${2:-115200}"

if [[ ! -e "$PORT" ]]; then
    echo "Khong tim thay cong $PORT. Cac cong USB dang cam:" >&2
    ls -l /dev/ttyUSB* /dev/ttyACM* 2>/dev/null || echo "  (Chua co cong USB nao)" >&2
    exit 1
fi

exec python3 "$SCRIPT_DIR/dual_terminal_bridge.py" "$PORT" "$BAUD"
