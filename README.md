# MO 모니터링 인프라 (Terraform)

Prometheus + Grafana를 별도 EC2에 분리하여 부하 테스트 시 측정 환경을 격리합니다.

## 아키텍처

```
[앱 EC2]                          [모니터링 EC2]
 Spring Boot (:8080) ──────────→  Prometheus (:9090)
 Postgres    (:5432)              Grafana    (:3000)
 Redis       (:6379)
 Node Exporter (:9100) ────────→  (scrape)
 Pushgateway   (:9091) ────────→  (scrape)
```

## 사전 준비

1. AWS CLI 설정 완료 (`aws configure`)
2. Terraform 설치 (>= 1.5.0)
3. 기존 앱 EC2의 VPC ID, 서브넷 ID, 시큐리티 그룹 ID, 프라이빗 IP 확인

## 사용법

```bash
# 1. 변수 파일 생성
cp terraform.tfvars.example terraform.tfvars
# terraform.tfvars를 실제 값으로 수정

# 2. 초기화 및 배포
terraform init
terraform plan
terraform apply

# 3. 대시보드 업로드 (apply 완료 후 출력되는 next_steps 참고)
scp -i ~/.ssh/<키이름>.pem \
  monitoring/grafana-dashboard.json \
  ec2-user@<모니터링IP>:/home/ec2-user/monitoring/grafana-dashboard.json

ssh -i ~/.ssh/<키이름>.pem ec2-user@<모니터링IP> \
  "cd ~/monitoring && docker compose restart grafana"

# 4. 파기 (부하 테스트 완료 후)
terraform destroy
```

## 앱 EC2 쪽 변경 필요 사항

Prometheus가 외부에서 스크랩하므로, 앱 compose에서 pushgateway와
node-exporter의 포트를 호스트에 바인딩해야 합니다.

docker-compose.prod.yml에서 아래 주석을 해제하세요:

```yaml
  pushgateway:
    # ...
    ports:
      - "9091:9091"   # ← 주석 해제

  node-exporter:
    # ...
    ports:
      - "9100:9100"   # ← 주석 해제
```

그리고 prometheus, grafana 서비스를 중지합니다:

```bash
docker compose stop prometheus grafana
```

> 시큐리티 그룹은 Terraform이 자동으로 앱 SG에 인바운드 룰을 추가합니다.
> 모니터링 EC2에서만 9091, 9100, 8080 접근이 허용됩니다.
