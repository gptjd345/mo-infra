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

1. AWS CLI 설정 완료 — 인프라 관리용 프로파일 (`mo-infra`) 등록
   ```bash
   # ~/.aws/credentials 에 추가
   [mo-infra]
   aws_access_key_id = ...
   aws_secret_access_key = ...
   ```
2. Terraform 설치 (>= 1.5.0)
3. k6 설치
   ```bash
   brew install k6
   ```
4. 기존 앱 EC2의 VPC ID, 서브넷 ID, 시큐리티 그룹 ID, 프라이빗 IP 확인

## 사용법

```bash
# mo 프로젝트의 인프라 구성을 위한 IAM
export AWS_PROFILE=mo-infra

# 1. 변수 파일 생성 (variables.tf 참고하여 직접 작성)
vi monitoring/terraform.tfvars

# 2. 초기화 및 배포
terraform init
terraform plan
terraform apply

# 3. 파기 (부하 테스트 완료 후)
terraform destroy
```

> 대시보드는 apply 시 S3에 자동 업로드되고, EC2 기동 시 자동으로 다운로드됩니다.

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

## 부하 테스트 실행

```bash
# Stage 1 — 베이스라인 (2분, 5 VUs)
k6 run --env BASE_URL=http://<앱EC2-IP>:8080 load-test/scripts/baseline.js

# Stage 2 — 램프업 (21분, 10→100 VUs 계단식)
k6 run --env BASE_URL=http://<앱EC2-IP>:8080 load-test/scripts/rampup.js

# Stage 3 — 한계점 지속 (12분, TARGET_VUS는 rampup 결과 보고 결정)
k6 run --env BASE_URL=http://<앱EC2-IP>:8080 --env TARGET_VUS=50 load-test/scripts/sustain.js
```

시나리오: `GET /api/todos` 80% · `GET /api/rankings/around` 20%

Grafana 캡처 포인트:
- baseline 종료 직후 — 기준선 수치 기록
- rampup 각 유지 구간 끝무렵 — p95 응답시간·CPU·에러율 변화 확인
- sustain 시작·중간(5분)·종료 직전 — 시간에 따른 메모리/힙 열화 확인
