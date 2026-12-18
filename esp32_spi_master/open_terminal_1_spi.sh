#!/usr/bin/env bash
# Terminal 1: Kenh SPI Master <-> FPGA UART (go dong chu + Enter -> SPI gui -> hien o Terminal 2)
set -euo pipefail

PORT="/tmp/ttySPI"
BAUD="${1:-115200}"
if [[ ! -e "$PORT" ]]; then
    echo "Chua thay $PORT! Hay chay start_dual_bridge.sh truoc:" >&2
    echo "  bash UART/esp32_spi_master/start_dual_bridge.sh /dev/ttyUSB0" >&2
    exit 1
fi

echo "=================================================================="
echo " TERMINAL 1 — SPI MASTER ($PORT)"
echo "  - Go dong van ban + ENTER -> ESP32 gui qua SPI -> FPGA UART_TX -> Terminal 2"
echo "  - Dong du lieu tu Terminal 2 se qua FPGA UART_RX -> SPI -> hien tai day"
echo "  - Terminal ready (baud khoi tao: $BAUD — tu dong cap nhat khi doi 'baud <rate>' o Bridge)"
echo "  - Thoat picocom: nhan Ctrl+A roi nhan X"
echo "=================================================================="
exec picocom -q -b "$BAUD" "$PORT"
