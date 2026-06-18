variable "aws_region" {
  description = "AWS 리전"
  type        = string
  default     = "ap-northeast-2"
}

variable "app_ec2_private_ip" {
  description = "앱 EC2의 프라이빗 IP (Prometheus가 스크랩할 대상)"
  type        = string
}

variable "app_security_group_id" {
  description = "앱 EC2의 시큐리티 그룹 ID (인바운드 룰 추가용)"
  type        = string
}

variable "vpc_id" {
  description = "기존 VPC ID"
  type        = string
}

variable "subnet_id" {
  description = "모니터링 EC2를 배치할 퍼블릭 서브넷 ID"
  type        = string
}

variable "key_name" {
  description = "SSH 접속용 키 페어 이름"
  type        = string
}

variable "grafana_admin_password" {
  description = "Grafana 관리자 비밀번호"
  type        = string
  sensitive   = true
}

variable "my_ip" {
  description = "Grafana/SSH 접속을 허용할 내 IP (예: 203.0.113.10/32)"
  type        = string
}

variable "instance_type" {
  description = "모니터링 EC2 인스턴스 타입"
  type        = string
  default     = "t3.micro"
}

variable "prometheus_retention_days" {
  description = "Prometheus 데이터 보존 기간 (일)"
  type        = number
  default     = 7
}

variable "prometheus_retention_size" {
  description = "Prometheus 데이터 보존 용량"
  type        = string
  default     = "512MB"
}
