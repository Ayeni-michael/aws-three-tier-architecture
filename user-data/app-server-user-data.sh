#!/bin/bash
# EC2 launch template user data (Amazon Linux 2023)
# Replace YOUR-RDS-ENDPOINT and YOUR-DB-PASSWORD before use.
# Lab only: in production, read credentials from AWS Secrets Manager instead.

dnf install -y httpd php php-mysqlnd
systemctl enable --now httpd

cat > /var/www/html/index.php << 'PHPEOF'
<?php
$token = trim(shell_exec('curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60"'));
$id = shell_exec("curl -s -H 'X-aws-ec2-metadata-token: $token' http://169.254.169.254/latest/meta-data/instance-id");
$az = shell_exec("curl -s -H 'X-aws-ec2-metadata-token: $token' http://169.254.169.254/latest/meta-data/placement/availability-zone");
echo "<h1>Three-Tier App</h1>";
echo "<p>Instance: $id<br>AZ: $az</p>";

mysqli_report(MYSQLI_REPORT_OFF);
$db = @new mysqli("YOUR-RDS-ENDPOINT", "admin", "YOUR-DB-PASSWORD", "appdb");
echo $db->connect_errno ? "<p>Database: FAILED ({$db->connect_error})</p>" : "<p>Database: CONNECTED</p>";
PHPEOF
