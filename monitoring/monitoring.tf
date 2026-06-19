locals {
  monitoring_bucket_name = "mo-monitoring-${data.aws_caller_identity.current.account_id}"
}

# ──────────────────────────────────────────────
# S3 버킷 (모니터링 에셋 전용)
# ──────────────────────────────────────────────
resource "aws_s3_bucket" "monitoring_assets" {
  bucket        = local.monitoring_bucket_name
  force_destroy = true

  tags = {
    Name    = local.monitoring_bucket_name
    Project = "MO"
    Role    = "monitoring"
  }
}

resource "aws_s3_bucket_public_access_block" "monitoring_assets" {
  bucket = aws_s3_bucket.monitoring_assets.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "grafana_dashboard" {
  bucket       = aws_s3_bucket.monitoring_assets.id
  key          = "grafana-dashboard.json"
  source       = "${path.module}/grafana-dashboard.json"
  etag         = filemd5("${path.module}/grafana-dashboard.json")
  content_type = "application/json"
}

# ──────────────────────────────────────────────
# IAM Role (모니터링 EC2용)
# ──────────────────────────────────────────────
resource "aws_iam_role" "monitoring" {
  name = "mo-monitoring-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })

  tags = {
    Project = "MO"
    Role    = "monitoring"
  }
}

resource "aws_iam_role_policy" "monitoring_s3_read" {
  name = "mo-monitoring-s3-read"
  role = aws_iam_role.monitoring.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:GetObject"]
      Resource = "${aws_s3_bucket.monitoring_assets.arn}/*"
    }]
  })
}

resource "aws_iam_instance_profile" "monitoring" {
  name = "mo-monitoring-profile"
  role = aws_iam_role.monitoring.name
}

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
  iam_instance_profile   = aws_iam_instance_profile.monitoring.name

  associate_public_ip_address = true

  root_block_device {
    volume_size = 30 # Prometheus TSDB 저장 여유
    volume_type = "gp3"
    delete_on_termination = true  # EC2 삭제할 때 디스크도 같이 지워지게 설정 (비용 아끼기)
  }

  user_data = templatefile("${path.module}/templates/user_data.sh", {
    app_ec2_private_ip        = var.app_ec2_private_ip
    grafana_admin_password    = var.grafana_admin_password
    prometheus_retention_time = "${var.prometheus_retention_days}d"
    prometheus_retention_size = var.prometheus_retention_size
    bucket_name               = aws_s3_bucket.monitoring_assets.id
  })

  tags = {
    Name    = "mo-monitoring"
    Project = "MO"
    Role    = "monitoring"
  }
}
