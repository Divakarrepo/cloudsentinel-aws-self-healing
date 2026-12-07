# CloudSentinel — AWS Infrastructure Monitoring & Controlled Self-Healing

CloudSentinel is a hands-on AWS project that monitors a Linux EC2 instance, raises CloudWatch alarms, sends notifications through SNS, runs approved recovery commands through Systems Manager, and stores recovery records in Amazon S3.

> **Implementation status:** Linux monitoring, CloudWatch metrics/alarms, SNS notification testing, Lambda/SSM recovery, and S3 incident storage have been implemented and tested individually. A custom EventBridge test event successfully invoked Lambda. The production CloudWatch alarm → EventBridge → Lambda trigger path has **not yet been end-to-end verified**. Do not treat alarm-triggered automatic recovery as complete until that test is performed.

## Goals

- Monitor CPU, memory, disk, and a Linux service on EC2.
- Publish system metrics to a custom CloudWatch namespace.
- Visualize infrastructure health in a CloudWatch dashboard.
- Notify an administrator through SNS when configured alarms enter ALARM.
- Restrict recovery to an explicitly approved service.
- Execute recovery commands through AWS Systems Manager Run Command rather than inbound SSH.
- Store structured recovery records in a private S3 bucket.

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
    CW -. alarm state-change event .-> EB
    EB -. configured target; end-to-end trigger pending verification .-> Lambda
    Lambda --> SSM
    SSM --> EC2
    Lambda --> S3
```

The Lambda recovery action is currently validated by invoking a Lambda test event. The diagram shows the intended alarm-event integration; the live alarm-to-Lambda path still requires an end-to-end test.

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

### 3. Lambda and EventBridge

The Lambda source is stored at `lambda/lambda_function.py`. The `CloudSentinel-IncidentHandler` function uses Python and Boto3. A custom EventBridge test event was successfully routed to Lambda and verified in CloudWatch Logs.

The production EventBridge rule is configured to match CloudWatch alarm state changes for the three CloudSentinel alarms. Its real alarm-event path still needs end-to-end verification.

### 4. Controlled recovery through Systems Manager

Lambda can submit an `AWS-RunShellScript` command to the configured EC2 instance using Systems Manager. The recovery handler validates the requested service against an allowlist; currently, the approved service is `amazon-cloudwatch-agent`.

A Lambda test event with the action `recover-cloudwatch-agent` was executed successfully. The returned SSM command status was `Success`, and the service check returned `active`.

This is a controlled recovery test, not evidence that every alarm automatically triggers recovery.

### 5. S3 incident history

After a recovery execution, Lambda serializes the incident details as JSON and uploads the record to a private S3 bucket under a date-based key:

```text
incidents/YYYY/MM/DD/HH-MM-SS-COMMAND_ID.json
```

The upload was verified by checking the Lambda response and confirming the JSON object in S3.

## Example recovery record

Values below are illustrative; do not commit real account identifiers, instance IDs, command IDs, or operational logs.

```json
{
  "project": "CloudSentinel",
  "instance_id": "i-example",
  "service": "amazon-cloudwatch-agent",
  "recovery_status": "Success",
  "command_id": "example-command-id",
  "output": "active",
  "error": "",
  "timestamp": "2026-12-07T00:00:00+00:00"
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
| Custom EventBridge test rule → Lambda | Invocation and Lambda logs verified |
| Lambda → SSM read-only command | Run Command completed successfully |
| Lambda controlled service recovery | SSM status Success; service output `active` |
| Lambda → S3 incident upload | JSON object confirmed in private bucket |
| Real CloudWatch alarm → production EventBridge rule → Lambda | **Pending end-to-end verification** |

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

- Verify the real CloudWatch alarm state-change event invokes the production EventBridge rule and Lambda.
- Add a safe service-health signal and define which event is allowed to initiate recovery.
- Add idempotency and duplicate-event handling.
- Add structured failure handling and notification for recovery failures.
- Add sanitized architecture and test screenshots under `screenshots/`.
- Add setup and testing guides as the project documentation grows.

## Learning outcomes

This project demonstrates practical experience with Linux administration, AWS monitoring, IAM, event-driven architecture, server automation, controlled recovery, logging, and infrastructure troubleshooting.
