#!/usr/bin/env bash
# Terminal 2: Kenh UART Peer <-> FPGA UART vat ly (go dong chu + Enter -> UART_RX -> hien o Terminal 1)
set -euo pipefail

PORT="/tmp/ttyUART"
BAUD="${1:-115200}"
if [[ ! -e "$PORT" ]]; then
    echo "Chua thay $PORT! Hay chay start_dual_bridge.sh truoc:" >&2
    echo "  bash UART/esp32_spi_master/start_dual_bridge.sh /dev/ttyUSB0" >&2
    exit 1
fi

echo "=================================================================="
echo " TERMINAL 2 — UART PEER / ESP32 UART2 ($PORT)"
echo "  - Go dong van ban + ENTER -> ESP32 TX2 -> FPGA UART_RX -> SPI -> Terminal 1"
echo "  - Dong du lieu tu Terminal 1 se qua FPGA UART_TX -> RX2 -> hien tai day"
echo "  - Terminal ready (baud khoi tao: $BAUD — tu dong cap nhat khi doi 'baud <rate>' o Bridge)"
echo "  - Thoat picocom: nhan Ctrl+A roi nhan X"
echo "=================================================================="
exec picocom -q -b "$BAUD" "$PORT"
