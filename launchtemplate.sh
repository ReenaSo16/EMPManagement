#!/bin/bash
set -e

# Variables
AWS_REGION="ap-south-1"
KEY_NAME="newkey"
SECURITY_GROUP_ID="sg-0a885a0a408814314"
SUBNET_IDS="subnet-008527a2e50007cdf,subnet-02e113678fe13545a,subnet-039ddc8c43091ba87"
LAUNCH_TEMPLATE_NAME="my-launch-chi-server"
ASG_NAME="my-auto-scaling-chi"
INSTANCE_TYPE="t3.micro"
AMI_ID="ami-0d0ad8bb301edb745"

# 1. Check if Launch Template exists
echo "Checking for existing Launch Template..."
if aws ec2 describe-launch-templates --launch-template-names "$LAUNCH_TEMPLATE_NAME" --region "$AWS_REGION" > /dev/null 2>&1; then
  echo "Launch Template exists. Creating new version..."

  aws ec2 create-launch-template-version \
    --launch-template-name "$LAUNCH_TEMPLATE_NAME" \
    --launch-template-data "{
      \"ImageId\": \"$AMI_ID\",
      \"InstanceType\": \"$INSTANCE_TYPE\",
      \"KeyName\": \"$KEY_NAME\",
      \"SecurityGroupIds\": [\"$SECURITY_GROUP_ID\"]
    }" \
    --region "$AWS_REGION"

  # Get latest version number
  LT_VERSION=$(aws ec2 describe-launch-template-versions \
    --launch-template-name "$LAUNCH_TEMPLATE_NAME" \
    --query 'LaunchTemplateVersions[-1].VersionNumber' \
    --output text \
    --region "$AWS_REGION")
else
  echo "Creating Launch Template..."

  aws ec2 create-launch-template \
    --launch-template-name "$LAUNCH_TEMPLATE_NAME" \
    --launch-template-data "{
      \"ImageId\": \"$AMI_ID\",
      \"InstanceType\": \"$INSTANCE_TYPE\",
      \"KeyName\": \"$KEY_NAME\",
      \"SecurityGroupIds\": [\"$SECURITY_GROUP_ID\"]
    }" \
    --region "$AWS_REGION"

  LT_VERSION=1
fi

# 2. Create or Update Auto Scaling Group
echo "Creating/Updating Auto Scaling Group..."
if aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names "$ASG_NAME" \
  --region "$AWS_REGION" | grep -q "$ASG_NAME"; then

  echo "ASG exists, updating..."
  aws autoscaling update-auto-scaling-group \
    --auto-scaling-group-name "$ASG_NAME" \
    --launch-template "LaunchTemplateName=$LAUNCH_TEMPLATE_NAME,Version=$LT_VERSION" \
    --min-size 1 \
    --max-size 2 \
    --desired-capacity 1 \
    --vpc-zone-identifier "$SUBNET_IDS" \
    --region "$AWS_REGION"
else
  echo "Creating ASG..."
  aws autoscaling create-auto-scaling-group \
    --auto-scaling-group-name "$ASG_NAME" \
    --launch-template "LaunchTemplateName=$LAUNCH_TEMPLATE_NAME,Version=$LT_VERSION" \
    --min-size 1 \
    --max-size 2 \
    --desired-capacity 1 \
    --vpc-zone-identifier "$SUBNET_IDS" \
    --region "$AWS_REGION"
fi

# 3. Trigger Auto Scaling Instance Refresh
echo "Triggering Auto Scaling Instance Refresh..."
aws autoscaling start-instance-refresh \
  --auto-scaling-group-name "$ASG_NAME" \
  --preferences MinHealthyPercentage=0,InstanceWarmup=0 \
  --region "$AWS_REGION"

echo "✅ Auto Scaling Setup Complete."
