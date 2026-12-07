# CloudSentinel — AWS Infrastructure Monitoring & Controlled Self-Healing

CloudSentinel is a hands-on AWS project that monitors a Linux EC2 instance, raises CloudWatch alarms, sends notifications through SNS, processes alarm events with EventBridge and Lambda, runs an explicitly approved recovery action through Systems Manager, and stores incident records in Amazon S3.

> **Implementation status:** Linux monitoring, CloudWatch metrics/alarms, SNS notifications, the production CloudWatch alarm → EventBridge → Lambda → S3 incident-record path, a controlled Lambda → SSM recovery test, and S3 storage have been tested. Alarm-triggered incident recording is automated. Service recovery remains a separate, explicitly invoked controlled action; CPU, memory, and disk alarms do not automatically restart services.

## Goals

- Monitor CPU, memory, disk, and a Linux service on EC2.
- Publish system metrics to a custom CloudWatch namespace.
- Visualize infrastructure health in a CloudWatch dashboard.
- Notify an administrator through SNS when configured alarms enter ALARM.
- Process CloudWatch alarm state-change events through EventBridge and Lambda.
- Restrict recovery to an explicitly approved service.
- Execute recovery commands through AWS Systems Manager Run Command rather than inbound SSH.
- Store structured alarm and recovery records in a private S3 bucket.

## Architecture

```mermaid
flowchart TD
    EC2[Ubuntu EC2 instance]
    Scripts[Bash health checks<br/>CPU • Memory • Disk • Service]
    Agent[CloudWatch Agent]
    CW[CloudWatch metrics, dashboard & alarms]
    SNS[Amazon SNS email topic]
    EB[Amazon EventBridge alarm rule]
    Lambda[AWS Lambda incident handler]
    SSM[AWS Systems Manager Run Command]
    S3[Private Amazon S3 incident records]

    EC2 --> Scripts
    Scripts --> EC2
    EC2 --> Agent
    Agent --> CW
    CW --> SNS
    CW -->|ALARM state-change event| EB
    EB -->|Verified production target| Lambda
    Lambda -->|Alarm incident record| S3
    Lambda -.->|Separate approved recovery action| SSM
    SSM -.-> EC2
    Lambda -->|Recovery record| S3
```

The production CloudWatch alarm → EventBridge → Lambda → S3 path was verified using a real CloudWatch CPU alarm transition. The CPU threshold was temporarily lowered for the test and then restored to 80%. The separate controlled recovery action was tested by invoking Lambda with an approved service action; it is not automatically triggered by resource-usage alarms.

## Technology stack

| Area | Technology |
|---|---|
| Compute | Amazon EC2, Ubuntu 24.04 |
| Monitoring | Amazon CloudWatch Agent, custom metrics, alarms, dashboard |
| Notifications | Amazon SNS |
| Event routing | Amazon EventBridge |
| Automation | AWS Lambda, Python, Boto3 |
| Remote operations | AWS Systems Manager Run Command |
| Incident archive | Amazon S3 |
| Host monitoring | Bash, Linux utilities, cron |
| Source control | Git, GitHub |

## Implemented components

### 1. Linux monitoring

Bash scripts are stored under `scripts/` in this repository and run from `/opt/cloudsentinel/scripts/` on the EC2 instance:

- `cpu_monitor.sh` — calculates CPU utilization using `mpstat`.
- `memory_monitor.sh` — calculates memory utilization using `free`.
- `disk_monitor.sh` — checks root filesystem utilization using `df`.
- `service_monitor.sh` — checks the CloudWatch Agent service state.
- `health_check.sh` — runs the individual health checks.

The master health check is scheduled through cron every five minutes. Logs are written under `/opt/cloudsentinel/logs/` on the EC2 instance and should not be committed.

### 2. CloudWatch monitoring

The CloudWatch Agent configuration is stored at `cloudwatch/agent-config.json`. It publishes metrics in the `CloudSentinel` namespace, including CPU idle/user/system, memory used percentage, and disk used percentage. A dashboard named `CloudSentinel-Infrastructure-Dashboard` visualizes the metrics.

Configured alarms:

- `CloudSentinel-High-CPU`
- `CloudSentinel-High-Memory`
- `CloudSentinel-High-Disk`

The alarms use an 80% threshold and are configured to notify the `CloudSentinel-Alerts` SNS topic. SNS email delivery was tested.

### 3. Production EventBridge and Lambda incident processing

The Lambda source is stored at `lambda/lambda_function.py`. The `CloudSentinel-IncidentHandler` function uses Python and Boto3.

The production EventBridge rule `CloudSentinel-Alarm-Rule` is enabled and matches ALARM state-change events for the three CloudSentinel alarms. The real production path was verified by temporarily lowering the CPU alarm threshold, observing the alarm enter ALARM, confirming Lambda invocation, and confirming a new JSON incident object in S3. The CPU threshold was then restored to 80%, and the alarm returned to OK.

For a matching CloudWatch alarm event, Lambda records the alarm name, state, reason, event time and identifiers in S3. Non-ALARM state changes are ignored by the handler.

### 4. Controlled recovery through Systems Manager

Lambda can submit an `AWS-RunShellScript` command to the configured EC2 instance using Systems Manager. The recovery handler validates the requested service against an allowlist; currently, the approved service is `amazon-cloudwatch-agent`.

A Lambda test event with the action `recover-cloudwatch-agent` was executed successfully. The returned SSM command status was `Success`, and the service check returned `active`.

This is a separate, explicitly invoked controlled recovery test. CPU, memory, and disk alarms currently create incident records only; they do not automatically restart services.

### 5. S3 incident history

Lambda stores structured JSON records in the private S3 bucket. Alarm events and recovery actions use separate prefixes:

```text
incidents/
├── alarms/YYYY/MM/DD/HH-MM-SS-LAMBDA_REQUEST_ID.json
└── recovery/YYYY/MM/DD/HH-MM-SS-COMMAND_ID.json
```

Both the production alarm-event upload and the controlled recovery upload were verified by confirming their JSON objects in S3.

## Example alarm incident record

Values below are illustrative; do not commit real account identifiers, instance IDs, request IDs, or operational logs.

```json
{
  "project": "CloudSentinel",
  "event_type": "CloudWatch Alarm State Change",
  "event_id": "example-event-id",
  "alarm_name": "CloudSentinel-High-CPU",
  "alarm_state": "ALARM",
  "alarm_reason": "Example threshold reason",
  "event_time": "2026-12-07T00:00:00Z",
  "instance_id": "i-example",
  "lambda_request_id": "example-request-id",
  "recorded_at": "2026-12-07T00:00:01+00:00"
}
```

## Repository layout

```text
cloudsentinel-aws-self-healing/
├── README.md
├── .gitignore
├── LICENSE
├── scripts/
│   ├── cpu_monitor.sh
│   ├── memory_monitor.sh
│   ├── disk_monitor.sh
│   ├── service_monitor.sh
│   └── health_check.sh
├── lambda/
│   └── lambda_function.py
├── cloudwatch/
│   └── agent-config.json
└── screenshots/                 # Add sanitized screenshots manually
    ├── 01-cloudwatch-dashboard.png
    ├── 02-cloudwatch-alarms.png
    ├── 03-lambda-recovery.png
    ├── 04-s3-incident-record.png
    └── 05-eventbridge-rule.png
```

The screenshots directory and image files are a suggested manual addition; they are not included until you create and commit them.

## Validation performed

| Test | Observed result |
|---|---|
| Linux health-check scripts | CPU, memory, disk, and service checks reported healthy |
| Cron execution | Scheduled health-check logs verified |
| CloudWatch Agent | Service active; metrics published |
| CloudWatch alarms | CPU, memory, and disk alarms reached OK |
| SNS email | Test notification received |
| Production CloudWatch alarm → EventBridge → Lambda | Real CPU alarm transition invoked Lambda |
| Lambda alarm event → S3 | Alarm JSON object confirmed under `incidents/alarms/` |
| Lambda → SSM read-only command | Run Command completed successfully |
| Lambda controlled service recovery | SSM status Success; service output `active` |
| Lambda recovery event → S3 | Recovery JSON object confirmed under `incidents/recovery/` |
| Temporary EventBridge test rule | Deleted after production-path verification |
| CPU alarm test configuration | Original 80% threshold restored; alarm returned to OK |

## Security notes

- Use IAM roles rather than storing AWS access keys in source code.
- Keep the S3 incident bucket private and Block Public Access enabled.
- Grant Lambda only the S3 permissions and object prefix it needs.
- Limit SSM recovery permissions to the intended document and managed instance.
- Keep the recovery allowlist explicit; do not accept arbitrary shell commands from events.
- Do not commit AWS account IDs, credentials, access keys, private keys, real instance IDs, command IDs, email addresses, or unredacted console screenshots.
- Review CloudTrail, Lambda logs, and S3 lifecycle settings as the project evolves.

## Cost and cleanup

AWS services used here may incur charges, including EC2, EBS, CloudWatch custom metrics/alarms, SNS, Lambda, and S3. Check the AWS Billing console regularly. When the project is no longer needed, remove resources deliberately: EventBridge rules and targets, Lambda functions and roles/policies, CloudWatch alarms/dashboards, SNS topics/subscriptions, S3 objects/bucket, and EC2 resources. Preserve any evidence needed for your portfolio before deleting resources.

## Next improvements

- Add a dedicated service-health signal and carefully define which event is allowed to initiate recovery.
- Add idempotency and duplicate-event handling.
- Add structured failure handling and notification for recovery failures.
- Tighten IAM permissions and move configuration values into Lambda environment variables.
- Add sanitized architecture and test screenshots under `screenshots/`.
- Add setup and testing guides as the project documentation grows.

## Learning outcomes

This project demonstrates practical experience with Linux administration, AWS monitoring, IAM, event-driven architecture, server automation, controlled recovery, logging, and infrastructure troubleshooting.
