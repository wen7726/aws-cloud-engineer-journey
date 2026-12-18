"""Read-only audit of the exact Week 6 lab after cleanup. Errors are not empty results."""
import concurrent.futures
import datetime
import json
import os
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent
OUT = ROOT / "evidence" / "runtime"
STATE = json.loads((OUT / "cleanup-targets.json").read_text())
VPC = STATE["vpc"]
REGION = STATE["region"]

CHECKS = {
    "asg": ["autoscaling", "describe-auto-scaling-groups", "--auto-scaling-group-names", STATE["asg"], "--query", "AutoScalingGroups[].AutoScalingGroupName"],
    "instances": ["ec2", "describe-instances", "--filters", f"Name=vpc-id,Values={VPC}", "Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down", "--query", "Reservations[].Instances[].InstanceId"],
    "volumes_in_region": ["ec2", "describe-volumes", "--query", "Volumes[].VolumeId"],
    "nat": ["ec2", "describe-nat-gateways", "--filter", f"Name=vpc-id,Values={VPC}", "--query", "NatGateways[?State!='deleted'].NatGatewayId"],
    "elastic_ip": ["ec2", "describe-addresses", "--query", f"Addresses[?AllocationId=='{STATE['eip']}'].AllocationId"],
    "vpc": ["ec2", "describe-vpcs", "--filters", f"Name=vpc-id,Values={VPC}", "--query", "Vpcs[].VpcId"],
    "subnets": ["ec2", "describe-subnets", "--filters", f"Name=vpc-id,Values={VPC}", "--query", "Subnets[].SubnetId"],
    "route_tables": ["ec2", "describe-route-tables", "--filters", f"Name=vpc-id,Values={VPC}", "--query", "RouteTables[].RouteTableId"],
    "security_groups": ["ec2", "describe-security-groups", "--filters", f"Name=vpc-id,Values={VPC}", "--query", "SecurityGroups[].GroupId"],
    "network_interfaces": ["ec2", "describe-network-interfaces", "--filters", f"Name=vpc-id,Values={VPC}", "--query", "NetworkInterfaces[].NetworkInterfaceId"],
    "internet_gateway": ["ec2", "describe-internet-gateways", "--filters", f"Name=internet-gateway-id,Values={STATE['igw']}", "--query", "InternetGateways[].InternetGatewayId"],
    "load_balancer": ["elbv2", "describe-load-balancers", "--query", f"LoadBalancers[?LoadBalancerArn=='{STATE['load_balancer']}'].LoadBalancerArn"],
    "target_group": ["elbv2", "describe-target-groups", "--query", f"TargetGroups[?TargetGroupArn=='{STATE['target_group']}'].TargetGroupArn"],
    "launch_template": ["ec2", "describe-launch-templates", "--query", f"LaunchTemplates[?LaunchTemplateId=='{STATE['launch_template']}'].LaunchTemplateId"],
    "iam_role": ["iam", "list-roles", "--query", f"Roles[?RoleName=='{STATE['iam_role']}'].RoleName"],
    "instance_profile": ["iam", "list-instance-profiles", "--query", f"InstanceProfiles[?InstanceProfileName=='{STATE['instance_profile']}'].InstanceProfileName"],
    "tracking_alarms": ["cloudwatch", "describe-alarms", "--alarm-name-prefix", "TargetTracking-training-w6-asg-", "--query", "MetricAlarms[].AlarmName"],
}


def aws(args):
    result = subprocess.run(["aws", *args, "--region", REGION, "--output", "json", "--no-cli-pager"], capture_output=True, text=True, timeout=90)
    if result.returncode:
        raise RuntimeError(result.stderr.strip())
    return json.loads(result.stdout)


def check(entry):
    name, args = entry
    try:
        rows = aws(args)
        return name, {"status": "PASS" if rows == [] else "REMAINING", "resources": rows}
    except Exception as exc:
        return name, {"status": "UNKNOWN", "error": str(exc)}


if __name__ == "__main__":
    identity = aws(["sts", "get-caller-identity"])
    expected = os.environ.get("EXPECTED_AWS_ACCOUNT_ID")
    assert expected and identity["Account"] == expected, "Set EXPECTED_AWS_ACCOUNT_ID to your account; audit aborted"
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        checks = dict(pool.map(check, CHECKS.items()))
    passed = all(x["status"] == "PASS" for x in checks.values())
    report = {"checked_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "account": identity["Account"], "region": REGION, "scope": "Week 6 tracked resources; volumes additionally checked region-wide", "passed": passed, "checks": checks}
    (OUT / "cleanup-verification.json").write_text(json.dumps(report, indent=2) + "\n")
    for name, result in checks.items():
        print(f"{name}: {result['status']}")
    raise SystemExit(0 if passed else 1)
