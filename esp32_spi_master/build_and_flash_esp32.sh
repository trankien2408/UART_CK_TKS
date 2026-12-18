#!/usr/bin/env bash
# Bien dich va nap firmware SPI Master cho ESP32 bang arduino-cli
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ARDUINO_CLI="${ARDUINO_CLI:-/home/kien/.local/bin/arduino-cli}"
FQBN="${ESP32_FQBN:-esp32:esp32:esp32}"
BUILD_DIR="$SCRIPT_DIR/build"

if [[ ! -x "$ARDUINO_CLI" ]]; then
    ARDUINO_CLI="$(command -v arduino-cli || true)"
fi
if [[ -z "$ARDUINO_CLI" ]]; then
    echo "Khong tim thay arduino-cli!" >&2
    exit 1
fi

if [[ "${1:-}" == "--compile-only" ]]; then
    echo "=== Bien dich ESP32 sketch ($FQBN) ==="
    "$ARDUINO_CLI" compile --fqbn "$FQBN" --output-dir "$BUILD_DIR" "$SCRIPT_DIR"
    echo "=== Bien dich thanh cong! File bin nam trong $BUILD_DIR ==="
    exit 0
fi

PORT="${1:-/dev/ttyUSB0}"
if [[ ! -e "$PORT" ]]; then
    echo "Khong tim thay cong $PORT. Hay cam cap USB ESP32 hoac truyen dung cong (vd: $0 /dev/ttyUSB0)." >&2
    ls -l /dev/ttyUSB* /dev/ttyACM* 2>/dev/null || true
    exit 1
fi

echo "=== Bien dich & Nap ESP32 len $PORT ($FQBN) ==="
"$ARDUINO_CLI" compile --fqbn "$FQBN" --output-dir "$BUILD_DIR" "$SCRIPT_DIR"
"$ARDUINO_CLI" upload -p "$PORT" --fqbn "$FQBN" --input-dir "$BUILD_DIR"
echo "=== Nap ESP32 thanh cong! ==="
