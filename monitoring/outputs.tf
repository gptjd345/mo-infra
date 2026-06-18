output "monitoring_public_ip" {
  description = "모니터링 EC2 퍼블릭 IP"
  value       = aws_instance.monitoring.public_ip
}

output "monitoring_instance_id" {
  description = "모니터링 EC2 인스턴스 ID"
  value       = aws_instance.monitoring.id
}

output "grafana_url" {
  description = "Grafana 접속 URL"
  value       = "http://${aws_instance.monitoring.public_ip}:3000"
}

output "next_steps" {
  description = "인스턴스 생성 후 할 일"
  value       = <<-EOT

    1. 대시보드 JSON 업로드:
       scp -i ~/.ssh/${var.key_name}.pem \
         monitoring/grafana-dashboard.json \
         ec2-user@${aws_instance.monitoring.public_ip}:/home/ec2-user/monitoring/grafana-dashboard.json

    2. Grafana에 대시보드 마운트 반영:
       ssh -i ~/.ssh/${var.key_name}.pem ec2-user@${aws_instance.monitoring.public_ip} \
         "cd ~/monitoring && docker compose restart grafana"

    3. Grafana 접속: ${aws_instance.monitoring.public_ip}:3000
       ID: admin / PW: (terraform.tfvars에 설정한 값)

    4. 앱 EC2에서 Prometheus/Grafana 컨테이너 중지:
       ssh into app-ec2
       docker compose stop prometheus grafana
       (node-exporter, pushgateway는 유지)

  EOT
}
