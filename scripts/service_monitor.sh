#!/bin/bash

# CloudSentinel Service Monitoring Script

SERVICES=(
    "snap.amazon-ssm-agent.amazon-ssm-agent.service"
)

LOG_FILE="/opt/cloudsentinel/logs/health_monitor.log"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

for SERVICE in "${SERVICES[@]}"; do

    if systemctl is-active --quiet "$SERVICE"; then
        STATUS="HEALTHY"
        MESSAGE="Service is running"
    else
        STATUS="WARNING"
        MESSAGE="Service is not running"
    fi

    OUTPUT="[$TIMESTAMP] [$STATUS] Service: $SERVICE - $MESSAGE"

    echo "$OUTPUT"
    echo "$OUTPUT" >> "$LOG_FILE"

done
