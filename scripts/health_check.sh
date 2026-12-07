#!/bin/bash

# CloudSentinel - Master Health Check

SCRIPT_DIR="/opt/cloudsentinel/scripts"

echo "======================================"
echo "       CLOUDSENTINEL HEALTH REPORT"
echo "======================================"

echo ""
echo "[1] CPU MONITORING"
"$SCRIPT_DIR/cpu_monitor.sh"

echo ""
echo "[2] MEMORY MONITORING"
"$SCRIPT_DIR/memory_monitor.sh"

echo ""
echo "[3] DISK MONITORING"
"$SCRIPT_DIR/disk_monitor.sh"

echo ""
echo "[4] SERVICE MONITORING"
"$SCRIPT_DIR/service_monitor.sh"

echo ""
echo "======================================"
echo "       HEALTH CHECK COMPLETED"
echo "======================================"
