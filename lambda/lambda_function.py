import json
import time
import boto3
from datetime import datetime, timezone

ssm = boto3.client("ssm")
s3 = boto3.client("s3")

INSTANCE_ID = "i-04290833b5e241366"
APPROVED_SERVICE = "amazon-cloudwatch-agent"
S3_BUCKET = "cloudsentinel-incidents-12"


def run_ssm_command(commands, comment):
    response = ssm.send_command(
        InstanceIds=[INSTANCE_ID],
        DocumentName="AWS-RunShellScript",
        Parameters={"commands": commands},
        Comment=comment
    )

    command_id = response["Command"]["CommandId"]

    for attempt in range(10):
        time.sleep(3)

        try:
            result = ssm.get_command_invocation(
                CommandId=command_id,
                InstanceId=INSTANCE_ID
            )
        except ssm.exceptions.InvocationDoesNotExist:
            continue

        status = result["Status"]

        if status in ["Success", "Failed", "Cancelled", "TimedOut"]:
            return {
                "command_id": command_id,
                "status": status,
                "output": result.get("StandardOutputContent", ""),
                "error": result.get("StandardErrorContent", "")
            }

    return {
        "command_id": command_id,
        "status": "InProgress",
        "output": "Command is still running"
    }


def save_incident_to_s3(incident):
    timestamp = datetime.now(timezone.utc)
    file_name = timestamp.strftime("%Y/%m/%d/%H-%M-%S")

    s3_key = f"incidents/{file_name}-{incident['command_id']}.json"

    s3.put_object(
        Bucket=S3_BUCKET,
        Key=s3_key,
        Body=json.dumps(incident, indent=4),
        ContentType="application/json"
    )

    return s3_key


def lambda_handler(event, context):

    action = event.get("action")

    if action == "ssm-readonly-test":
        result = run_ssm_command(
            ["systemctl is-active amazon-cloudwatch-agent"],
            "CloudSentinel read-only service test"
        )

        return {
            "statusCode": 200,
            "body": json.dumps(result)
        }

    if action == "recover-cloudwatch-agent":

        service = event.get("service")

        if service != APPROVED_SERVICE:
            return {
                "statusCode": 400,
                "body": "Service is not approved for recovery"
            }

        result = run_ssm_command(
            [
                "sudo systemctl restart amazon-cloudwatch-agent",
                "sleep 2",
                "systemctl is-active amazon-cloudwatch-agent"
            ],
            "CloudSentinel approved service recovery"
        )

        incident = {
            "project": "CloudSentinel",
            "instance_id": INSTANCE_ID,
            "service": service,
            "recovery_status": result["status"],
            "command_id": result["command_id"],
            "output": result["output"],
            "error": result["error"],
            "timestamp": datetime.now(timezone.utc).isoformat()
        }

        incident["s3_record"] = save_incident_to_s3(incident)

        print(json.dumps(incident, indent=4))

        return {
            "statusCode": 200 if result["status"] == "Success" else 500,
            "body": json.dumps(incident)
        }

    return {
        "statusCode": 400,
        "body": "Unsupported action"
    }
