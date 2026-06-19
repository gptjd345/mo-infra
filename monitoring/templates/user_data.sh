#!/bin/bash
set -euo pipefail

# ──────────────────────────────────────────────
# 1. Docker 설치
# ──────────────────────────────────────────────
dnf update -y
dnf install -y docker
systemctl enable docker
systemctl start docker

# Docker Compose plugin
mkdir -p /usr/local/lib/docker/cli-plugins
curl -SL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64" \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# ec2-user가 docker 사용 가능하도록
usermod -aG docker ec2-user

# ──────────────────────────────────────────────
# 2. 모니터링 설정 파일 생성
# ──────────────────────────────────────────────
MONITOR_DIR=/home/ec2-user/monitoring
mkdir -p $MONITOR_DIR/provisioning

# --- prometheus.yml ---
cat > $MONITOR_DIR/prometheus.yml << 'PROMEOF'
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: 'spring-boot'
    metrics_path: '/actuator/prometheus'
    static_configs:
      - targets: ['${app_ec2_private_ip}:8080']

  - job_name: 'pushgateway'
    honor_labels: true
    static_configs:
      - targets: ['${app_ec2_private_ip}:9091']

  - job_name: 'node-exporter'
    static_configs:
      - targets: ['${app_ec2_private_ip}:9100']
PROMEOF

# --- Grafana datasource provisioning ---
cat > $MONITOR_DIR/provisioning/datasource.yml << 'DSEOF'
apiVersion: 1

datasources:
  - name: Prometheus
    type: prometheus
    uid: prometheus
    url: http://prometheus:9090
    isDefault: true
    editable: false
DSEOF

# --- Grafana dashboard provisioning ---
cat > $MONITOR_DIR/provisioning/dashboard.yml << 'DBEOF'
apiVersion: 1

providers:
  - name: MO
    folder: MO
    type: file
    options:
      path: /etc/grafana/dashboards
DBEOF

# --- docker-compose.monitoring.yml ---
cat > $MONITOR_DIR/docker-compose.yml << 'COMPEOF'
version: "3.8"

services:
  prometheus:
    image: prom/prometheus
    restart: always
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.retention.time=${prometheus_retention_time}'
      - '--storage.tsdb.retention.size=${prometheus_retention_size}'
      - '--web.enable-lifecycle'
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    networks:
      - monitoring

  grafana:
    image: grafana/grafana
    restart: always
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=${grafana_admin_password}
    volumes:
      - grafana_data:/var/lib/grafana
      - ./provisioning/datasource.yml:/etc/grafana/provisioning/datasources/datasource.yml:ro
      - ./provisioning/dashboard.yml:/etc/grafana/provisioning/dashboards/dashboard.yml:ro
      - ./grafana-dashboard.json:/etc/grafana/dashboards/mo-dashboard.json:ro
    depends_on:
      - prometheus
    networks:
      - monitoring

volumes:
  prometheus_data:
  grafana_data:

networks:
  monitoring:
    driver: bridge
COMPEOF

# 소유권 정리
chown -R ec2-user:ec2-user $MONITOR_DIR

# ──────────────────────────────────────────────
# 3. Grafana 대시보드 다운로드
# ──────────────────────────────────────────────
aws s3 cp s3://${bucket_name}/grafana-dashboard.json $MONITOR_DIR/grafana-dashboard.json

# ──────────────────────────────────────────────
# 4. 모니터링 스택 기동
# ──────────────────────────────────────────────
cd $MONITOR_DIR
docker compose up -d
