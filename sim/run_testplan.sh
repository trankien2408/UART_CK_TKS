#!/usr/bin/env bash
# Script chay kiem tra toan bo Testplan va Ma tran UART Spec 1.1
set -euo pipefail

SIM_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SIM_DIR"

echo "=== Bien dich RTL va Testbench bang iverilog ==="
iverilog -g2012 -f rtl.f ../tb/tb_testplan_full.v -o sim_testplan_full

echo "=== Chay mo phong vvp ==="
vvp sim_testplan_full
