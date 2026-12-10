# Three-Tier Architecture on AWS

A highly available three-tier web architecture built by hand in the AWS console: a custom VPC with public and private subnets across two Availability Zones, an Application Load Balancer in front, EC2 application servers in private subnets managed by an Auto Scaling Group, and a MySQL RDS database in isolated private subnets.

## Architecture

```
                      Internet
                          |
                 [ Internet Gateway ]
                          |
      +-------------------+--------------------+
      |  Public subnets (AZ-a, AZ-b)           |
      |  Application Load Balancer, NAT GW     |   <- Presentation tier
      +-------------------+--------------------+
                          |  HTTP 80 (alb-sg -> app-sg)
      +-------------------+--------------------+
      |  Private app subnets (AZ-a, AZ-b)      |
      |  EC2 in an Auto Scaling Group (2-4)    |   <- Application tier
      +-------------------+--------------------+
                          |  MySQL 3306 (app-sg -> db-sg)
      +-------------------+--------------------+
      |  Private DB subnets (AZ-a, AZ-b)       |
      |  RDS MySQL                             |   <- Database tier
      +----------------------------------------+
```

Region: `eu-north-1` (Stockholm). VPC CIDR: `10.0.0.0/16`.

## Components

| Layer | Component | Placement |
|---|---|---|
| Presentation | Application Load Balancer (internet-facing) | 2 public subnets |
| Application | EC2 `t3.micro` (Amazon Linux 2023, Apache + PHP) in an Auto Scaling Group, min 2, max 4 | 2 private app subnets |
| Database | RDS MySQL (`db.t3.micro`, 20 GiB) | 2 private DB subnets (DB subnet group) |
| Networking | Custom VPC, internet gateway, NAT gateway for outbound-only access from private subnets | n/a |

## Network isolation: security groups

Each tier only accepts traffic from the tier in front of it.

| Security group | Inbound rule | Source |
|---|---|---|
| `alb-sg` | HTTP 80 | `0.0.0.0/0` |
| `app-sg` | HTTP 80 | `alb-sg` |
| `db-sg` | MySQL/Aurora 3306 | `app-sg` |

The database has no public access, and the app servers have no public IPs. Administrative access goes through AWS Systems Manager Session Manager (IAM role `AmazonSSMManagedInstanceCore`), so no SSH port is open.

## Build steps

1. **VPC:** create it with the "VPC and more" wizard: 2 AZs, 2 public subnets, 4 private subnets, NAT gateway, DNS hostnames enabled. Rename the private subnets to `app-a`, `app-b`, `db-a`, `db-b`.
2. **Security groups:** create `alb-sg`, `app-sg`, `db-sg` in that order with the rules above.
3. **RDS:** create a DB subnet group from the two DB subnets, then a MySQL instance with public access off, `db-sg` attached, and initial database `appdb`.
4. **IAM role:** create an EC2 role with `AmazonSSMManagedInstanceCore`.
5. **Launch template:** Amazon Linux 2023, `t3.micro`, `app-sg`, the IAM instance profile, and the script in `user-data/app-server-user-data.sh` (fill in the RDS endpoint and password).
6. **Target group:** HTTP 80, health check path `/`, no manual targets.
7. **Load balancer:** internet-facing ALB in the two public subnets with `alb-sg`, listener HTTP 80 forwarding to the target group.
8. **Auto Scaling Group:** launch template above, the two app subnets, attached to the target group with ELB health checks on, desired 2 / min 2 / max 4, target tracking at 50% average CPU.

## Testing

- **Load balancing:** opening the ALB DNS name and refreshing shows the instance ID and AZ changing between servers, plus `Database: CONNECTED`.
- **Fault tolerance:** terminating one app instance did not take the site down. The ALB stopped routing to it, and the Auto Scaling Group launched a replacement (see the activity history screenshot in `docs/`).

## Limitations (honest notes)

- **The database is Single-AZ.** My account was on the AWS free plan, which disabled the Multi-AZ options in RDS. The app tier is highly available, but the database is a single point of failure. To make it Multi-AZ, upgrade the plan and use *Modify, Multi-AZ, Create a standby instance*, or choose Multi-AZ at creation time.
- **Credentials in user data.** The lab script embeds the database password. In production, store it in AWS Secrets Manager and grant the instance role access to it.
- **HTTP only.** The listener is port 80. A production setup would add an ACM certificate and an HTTPS listener with an HTTP-to-HTTPS redirect.
- **Single NAT gateway** (if you chose one) is a cost-saving compromise. One NAT gateway per AZ removes that single point of failure.

## Cost and cleanup

NAT gateways, the load balancer and RDS bill by the hour. Delete in this order when you are done:

1. Auto Scaling group (terminates the instances)
2. Load balancer, then target group
3. RDS database (skip the final snapshot for a lab)
4. NAT gateway(s), wait for **Deleted**, then release the Elastic IPs
5. VPC (removes subnets, route tables, internet gateway)
6. Optional: launch template, security groups, IAM role

## What I learned

- How public and private subnets, route tables, internet gateways and NAT gateways fit together
- Why chaining security groups (each tier trusts only the previous one) is stronger than IP-based rules
- How an Auto Scaling Group with ELB health checks replaces failed instances automatically
- The difference between a highly available application tier and a database that still needs Multi-AZ

## Screenshots

See the `docs/` folder.
