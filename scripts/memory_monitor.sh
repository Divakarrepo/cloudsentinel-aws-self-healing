#!/bin/bash

# CloudSentinel Memory Monitoring Script

THRESHOLD=80
LOG_FILE="/opt/cloudsentinel/logs/health_monitor.log"

# Collect memory information
MEMORY_DATA=$(free -m)

TOTAL_MEMORY=$(echo "$MEMORY_DATA" | awk '/^Mem:/ {print $2}')
AVAILABLE_MEMORY=$(echo "$MEMORY_DATA" | awk '/^Mem:/ {print $7}')

# Calculate memory utilization
MEMORY_USAGE=$(awk -v total="$TOTAL_MEMORY" \
-v available="$AVAILABLE_MEMORY" \
'BEGIN {if (total > 0) printf "%.2f", ((total-available)/total)*100; else print "0.00"}')

# Generate timestamp
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

# Determine memory health
if awk -v usage="$MEMORY_USAGE" -v limit="$THRESHOLD" \
'BEGIN {exit !(usage >= limit)}'
then
    STATUS="WARNING"
    MESSAGE="High memory utilization detected"
else
    STATUS="HEALTHY"
    MESSAGE="Memory utilization is normal"
fi

# Display result
echo "[$TIMESTAMP] [$STATUS] RAM Usage: ${MEMORY_USAGE}% - $MESSAGE"

# Save monitoring record
echo "[$TIMESTAMP] [$STATUS] RAM Usage: ${MEMORY_USAGE}% - $MESSAGE" >> "$LOG_FILE"
