# Multi-Region Disaster Recovery System

Production-grade AWS disaster recovery architecture with automatic failover across US regions.

## Architecture Overview

This system implements a **warm standby** DR strategy with cross-region replication and automated failover.

**Primary Region (us-east-1):**
- Application Load Balancer serving production traffic
- 2+ ECS Fargate tasks running the application
- RDS PostgreSQL Multi-AZ primary database
- S3 bucket with versioning enabled

**DR Region (us-west-2):**
- Application Load Balancer on standby
- 1 ECS Fargate task (minimal capacity, scales up on failover)
- RDS PostgreSQL read replica (promotes to master on failover)
- S3 bucket receiving replicated objects

**Global Components:**
- Route 53 DNS with failover routing policy
- Health checks monitoring both regions (30-second intervals)
- Lambda orchestrator for automated failover
- EventBridge triggering failover on health check failures

## Failover Behavior

### Automatic Failover Sequence (< 5 minutes)

1. **Detection (90 seconds)**: Route 53 health check fails 3 consecutive times
2. **DNS Failover (60 seconds)**: Route 53 switches traffic to DR region ALB
3. **Database Promotion (2 minutes)**: Lambda promotes RDS replica to master
4. **Scale-Up (1 minute)**: ECS service increases from 1 → 2+ tasks
5. **Notification**: SNS sends email/Slack alert to ops team

### Recovery Metrics

- **RTO (Recovery Time Objective)**: 5 minutes
- **RPO (Recovery Point Objective)**: 5 minutes (RDS replication lag)
- **Data Loss**: Minimal (cross-region replication is async but fast)

## Cost Breakdown

**Primary Region (us-east-1):**
- NAT Gateway: $32/month
- ALB: $16/month
- ECS Fargate (2 tasks): $20/month
- RDS Multi-AZ db.t3.micro: $30/month
- **Subtotal: ~$98/month**

**DR Region (us-west-2):**
- NAT Gateway: $32/month
- ALB: $16/month
- ECS Fargate (1 task): $10/month
- RDS Replica db.t3.micro: $15/month
- **Subtotal: ~$73/month**

**Global:**
- Route 53 health checks: $1/month
- S3 CRR data transfer: $0.02/GB
- Lambda (failover): < $1/month

**Total: ~$175/month** (warm standby is cost-effective)

## Prerequisites

- AWS CLI configured
- Terraform >= 1.0
- Docker
- Registered domain in Route 53
- GitHub repository with secrets configured

## Deployment

### 1. Configure Environment

Edit `terraform/environments/us-east-1.tfvars`:
```hcl
domain_name = "yourdomain.com"
alert_email = "ops@yourdomain.com"
```

### 2. Deploy Infrastructure
```bash
cd terraform
terraform init
terraform apply -var-file=environments/us-east-1.tfvars
```

### 3. Confirm SNS Subscription

Check your email for SNS subscription confirmation and click the link.

### 4. Deploy Application

Push to `main` branch to trigger GitHub Actions deployment to both regions.

## Testing Failover

### Simulate Primary Region Failure
```bash
# Stop all ECS tasks in primary region
aws ecs update-service \
  --cluster dr-app-cluster-us-east-1 \
  --service dr-app-service-us-east-1 \
  --desired-count 0 \
  --region us-east-1
```

**Expected behavior:**
1. Within 90 seconds, Route 53 health check fails
2. DNS switches to us-west-2
3. Lambda promotes RDS replica
4. ECS scales to 2 tasks
5. You receive email notification

### Verify Failover
```bash
# Check DNS resolution
dig app.yourdomain.com

# Check ECS service (should show 2 tasks)
aws ecs describe-services \
  --cluster dr-app-cluster-us-west-2 \
  --services dr-app-service-us-west-2 \
  --region us-west-2

# Check RDS status (should be 'available' and not a replica)
aws rds describe-db-instances \
  --db-instance-identifier dr-app-db-replica \
  --region us-west-2 \
  --query 'DBInstances[0].[DBInstanceStatus,ReadReplicaSourceDBInstanceIdentifier]'
```

### Failback to Primary
```bash
# Restore primary ECS service
aws ecs update-service \
  --cluster dr-app-cluster-us-east-1 \
  --service dr-app-service-us-east-1 \
  --desired-count 2 \
  --region us-east-1

# Route 53 will automatically switch back once health checks pass
```

## Monitoring

### CloudWatch Dashboards
```bash
# View primary region metrics
aws cloudwatch get-dashboard \
  --dashboard-name dr-app-primary \
  --region us-east-1

# View DR region metrics
aws cloudwatch get-dashboard \
  --dashboard-name dr-app-dr \
  --region us-west-2
```

### Health Check Status
```bash
# Check primary health
aws route53 get-health-check-status \
  --health-check-id <primary-health-check-id>

# Check DR health
aws route53 get-health-check-status \
  --health-check-id <dr-health-check-id>
```

### RDS Replication Lag
```bash
aws rds describe-db-instances \
  --db-instance-identifier dr-app-db-replica \
  --region us-west-2 \
  --query 'DBInstances[0].StatusInfos'
```

## Disaster Recovery Runbook

### Scenario 1: Planned Failover (Maintenance)
```bash
# 1. Announce maintenance window
# 2. Switch Route 53 to DR manually (update weight or failover policy)
# 3. Perform primary region maintenance
# 4. Restore primary region
# 5. Switch Route 53 back to primary
```

### Scenario 2: Unplanned Outage

**Automatic** (no manual intervention required):
- Route 53 detects failure → Lambda orchestrates failover

**Manual (if Lambda fails)**:
```bash
# 1. Promote replica manually
aws rds promote-read-replica \
  --db-instance-identifier dr-app-db-replica \
  --region us-west-2

# 2. Scale ECS
aws ecs update-service \
  --cluster dr-app-cluster-us-west-2 \
  --service dr-app-service-us-west-2 \
  --desired-count 2 \
  --region us-west-2

# 3. Update Route 53 manually (if automatic failover didn't trigger)
aws route53 change-resource-record-sets ...
```

### Scenario 3: Data Corruption
```bash
# Restore from RDS snapshot
aws rds restore-db-instance-from-db-snapshot \
  --db-instance-identifier dr-app-db-restored \
  --db-snapshot-identifier <snapshot-id>
```

## Destroying Resources
```bash
# Important: RDS has deletion protection
cd terraform

# Disable deletion protection first
terraform destroy -target=module.rds -var-file=environments/us-east-1.tfvars

# Then destroy everything
terraform destroy -var-file=environments/us-east-1.tfvars
```

## Troubleshooting

**Failover not triggering:**
- Check health check status: `aws route53 get-health-check-status`
- Verify EventBridge rule is enabled
- Check Lambda CloudWatch logs

**RDS replication lag high:**
- Check network connectivity between regions
- Monitor `ReplicaLag` CloudWatch metric
- Consider increasing instance size

**ECS tasks not starting in DR:**
- Verify ECR image exists in DR region
- Check ECS task execution role permissions
- Review CloudWatch logs for task failures