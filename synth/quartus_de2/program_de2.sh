#!/usr/bin/env bash
# Script nap bitstream .sof xuong kit Altera DE2-115 qua USB-Blaster
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
QUARTUS_BIN="/home/kien/Documents/tools/altera_lite/25.1std/quartus/bin"
export PATH="$QUARTUS_BIN:$PATH"

CABLE="${1:-1}"
DEVICE="${2:-1}"
SOF="$SCRIPT_DIR/output_files/de2_115_spi2apb_uart.sof"

if [[ ! -s "$SOF" ]]; then
    echo "Khong tim thay file .sof tai $SOF" >&2
    exit 1
fi

echo "=== Kiem tra USB-Blaster JTAG ==="
jtagconfig --debug || true

echo "=== Nap $SOF xuong cable=$CABLE device=$DEVICE ==="
quartus_pgm -m jtag -c "$CABLE" -o "p;${SOF}@${DEVICE}"
echo "=== Nap thanh cong! Nhan KEY0 de reset mach neu can. ==="
