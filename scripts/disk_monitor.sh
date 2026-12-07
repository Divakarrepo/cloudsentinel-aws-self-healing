#!/bin/bash

# CloudSentinel Disk Monitoring Script

THRESHOLD=80
FILESYSTEM="/"
LOG_FILE="/opt/cloudsentinel/logs/health_monitor.log"

# Collect disk utilization
DISK_USAGE=$(df -P "$FILESYSTEM" | awk 'NR==2 {gsub("%","",$5); print $5}')

# Generate timestamp
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

# Determine disk health
if [ -z "$DISK_USAGE" ]; then
    STATUS="UNKNOWN"
    MESSAGE="Unable to collect disk utilization"
elif [ "$DISK_USAGE" -ge "$THRESHOLD" ]; then
    STATUS="WARNING"
    MESSAGE="High disk utilization detected"
else
    STATUS="HEALTHY"
    MESSAGE="Disk utilization is normal"
fi

# Display result
echo "[$TIMESTAMP] [$STATUS] Disk Usage: ${DISK_USAGE}% - $MESSAGE"

# Save monitoring record
echo "[$TIMESTAMP] [$STATUS] Disk Usage: ${DISK_USAGE}% - $MESSAGE" >> "$LOG_FILE"
