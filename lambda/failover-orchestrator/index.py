import boto3
import os
import json

PRIMARY_REGION = os.environ['PRIMARY_REGION']
DR_REGION = os.environ['DR_REGION']
RDS_REPLICA_ID = os.environ['RDS_REPLICA_ID']
ECS_CLUSTER = os.environ['ECS_CLUSTER']
ECS_SERVICE = os.environ['ECS_SERVICE']
SNS_TOPIC_ARN = os.environ['SNS_TOPIC_ARN']

rds_dr = boto3.client('rds', region_name=DR_REGION)
ecs_dr = boto3.client('ecs', region_name=DR_REGION)
sns = boto3.client('sns', region_name=DR_REGION)

def lambda_handler(event, context):
    """
    Orchestrate failover to DR region:
    1. Promote RDS read replica to master
    2. Scale up ECS service to full capacity
    3. Send notification
    """
    
    try:
        print(f"Failover initiated: {json.dumps(event)}")
        
        # Step 1: Promote RDS replica
        print(f"Promoting RDS replica: {RDS_REPLICA_ID}")
        rds_dr.promote_read_replica(
            DBInstanceIdentifier=RDS_REPLICA_ID,
            BackupRetentionPeriod=7
        )
        
        # Wait for promotion to complete (async - status will be 'available')
        waiter = rds_dr.get_waiter('db_instance_available')
        waiter.wait(DBInstanceIdentifier=RDS_REPLICA_ID)
        print("RDS replica promoted successfully")
        
        # Step 2: Scale up ECS service
        print(f"Scaling ECS service: {ECS_CLUSTER}/{ECS_SERVICE}")
        ecs_dr.update_service(
            cluster=ECS_CLUSTER,
            service=ECS_SERVICE,
            desiredCount=2  # Match primary region capacity
        )
        print("ECS service scaled to 2 tasks")
        
        # Step 3: Send SNS notification
        message = f"""
        DISASTER RECOVERY FAILOVER COMPLETED
        
        Primary Region: {PRIMARY_REGION} (FAILED)
        DR Region: {DR_REGION} (NOW ACTIVE)
        
        Actions Taken:
        - RDS replica promoted to master
        - ECS service scaled to 2 tasks
        
        Status: Application is now serving traffic from {DR_REGION}
        
        Next Steps:
        1. Investigate primary region failure
        2. Monitor DR region performance
        3. Plan failback when primary region is restored
        """
        
        sns.publish(
            TopicArn=SNS_TOPIC_ARN,
            Subject=f"FAILOVER COMPLETED: {DR_REGION} is now PRIMARY",
            Message=message
        )
        
        return {
            'statusCode': 200,
            'body': json.dumps({
                'message': 'Failover completed successfully',
                'region': DR_REGION,
                'rds_promoted': True,
                'ecs_scaled': True
            })
        }
        
    except Exception as e:
        error_message = f"Failover failed: {str(e)}"
        print(error_message)
        
        # Send failure notification
        sns.publish(
            TopicArn=SNS_TOPIC_ARN,
            Subject=f"FAILOVER FAILED: Action Required",
            Message=f"Automatic failover to {DR_REGION} failed.\n\nError: {str(e)}\n\nManual intervention required."
        )
        
        return {
            'statusCode': 500,
            'body': json.dumps({'error': str(e)})
        }


**lambda/failover-orchestrator/requirements.txt:**

boto3==1.34.0