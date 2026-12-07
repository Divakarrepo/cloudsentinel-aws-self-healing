#!/bin/bash

# CloudSentinel CPU Monitoring Script

THRESHOLD=80
LOG_FILE="/opt/cloudsentinel/logs/health_monitor.log"

# Collect CPU utilization
CPU_IDLE=$(mpstat 1 1 | awk '/Average:/ && $2 == "all" {print $NF}')

# Calculate CPU usage
CPU_USAGE=$(awk -v idle="$CPU_IDLE" 'BEGIN {printf "%.2f", 100-idle}')

# Current timestamp
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

# Determine CPU health
if awk -v usage="$CPU_USAGE" -v limit="$THRESHOLD" \
    'BEGIN {exit !(usage >= limit)}'
then
    STATUS="WARNING"
    MESSAGE="High CPU utilization detected"
else
    STATUS="HEALTHY"
    MESSAGE="CPU utilization is normal"
fi

# Display result
echo "[$TIMESTAMP] [$STATUS] CPU Usage: ${CPU_USAGE}% - $MESSAGE"

# Save result
echo "[$TIMESTAMP] [$STATUS] CPU Usage: ${CPU_USAGE}% - $MESSAGE" >> "$LOG_FILE"
