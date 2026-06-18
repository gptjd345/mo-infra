# ──────────────────────────────────────────────
# 모니터링 EC2 시큐리티 그룹
# ──────────────────────────────────────────────
resource "aws_security_group" "monitoring" {
  name_prefix = "mo-monitoring-"
  description = "Prometheus + Grafana monitoring instance"
  vpc_id      = var.vpc_id

  # SSH
  ingress {
    description = "SSH from my IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # Grafana UI
  ingress {
    description = "Grafana from my IP"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # 아웃바운드: 전체 허용 (앱 EC2 스크랩 + 패키지 설치)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "mo-monitoring-sg"
    Project = "MO"
    Role    = "monitoring"
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ──────────────────────────────────────────────
# 앱 EC2 SG에 모니터링 스크랩 인바운드 추가
# - 8080: Spring Boot Actuator/Prometheus 엔드포인트
# - 9091: Pushgateway
# - 9100: Node Exporter
# ──────────────────────────────────────────────
resource "aws_security_group_rule" "app_allow_prometheus_actuator" {
  type                     = "ingress"
  description              = "Prometheus scrape Spring Boot actuator"
  from_port                = 8080
  to_port                  = 8080
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.monitoring.id
  security_group_id        = var.app_security_group_id
}

resource "aws_security_group_rule" "app_allow_prometheus_pushgateway" {
  type                     = "ingress"
  description              = "Prometheus scrape Pushgateway"
  from_port                = 9091
  to_port                  = 9091
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.monitoring.id
  security_group_id        = var.app_security_group_id
}

resource "aws_security_group_rule" "app_allow_prometheus_node_exporter" {
  type                     = "ingress"
  description              = "Prometheus scrape Node Exporter"
  from_port                = 9100
  to_port                  = 9100
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.monitoring.id
  security_group_id        = var.app_security_group_id
}

# ──────────────────────────────────────────────
# 모니터링 EC2 인스턴스
# ──────────────────────────────────────────────
resource "aws_instance" "monitoring" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.instance_type
  key_name               = var.key_name
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.monitoring.id]

  associate_public_ip_address = true

  root_block_device {
    volume_size = 20 # Prometheus TSDB 저장 여유
    volume_type = "gp3"
  }

  user_data = templatefile("${path.module}/templates/user_data.sh", {
    app_ec2_private_ip       = var.app_ec2_private_ip
    grafana_admin_password   = var.grafana_admin_password
    prometheus_retention_time = "${var.prometheus_retention_days}d"
    prometheus_retention_size = var.prometheus_retention_size
  })

  tags = {
    Name    = "mo-monitoring"
    Project = "MO"
    Role    = "monitoring"
  }
}
