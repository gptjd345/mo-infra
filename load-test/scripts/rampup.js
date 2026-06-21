/**
 * MO 부하 테스트 - Stage 2: 계단식 램프업 (한계점 탐색)
 *
 * 목적: 동접을 단계적으로 올리며 "어디서 꺾이는가" 측정
 * 실행: k6 run --env BASE_URL=https://your-cloudfront.net scripts/02-rampup.js
 *
 * Grafana에서 확인할 것:
 *   - HTTP 처리량이 꺾이는 동접 수
 *   - 5xx 에러가 시작되는 동접 수
 *   - CPU / 가용 메모리의 단계별 변화
 */
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

export const options = {
  stages: [
    // [1단계] 10명 체급 확인 (총 1분 30초)
    { duration: '30s', target: 10 },
    { duration: '1m',  target: 10 },

    // [2단계] 40명 구간 점프 - 슬슬 반응 오기 시작함 (총 1분 30초)
    { duration: '30s', target: 40 },
    { duration: '1m',  target: 40 },

    // [3단계] 70명 구간 - 스왑 메모리 털리기 시작하는 마지노선 (총 1분 30초)
    { duration: '30s', target: 70 },
    { duration: '1m',  target: 70 },

    // [4단계] 100명 구간 - 지옥의 훈련 및 임계점 돌파 (총 1분 30초)
    { duration: '30s', target: 100 },
    { duration: '1m',  target: 100 },

    // 정리 (30초)
    { duration: '30s', target: 0 },
  ],
  thresholds: {
    // 실패해도 테스트는 끝까지 돌림 (abortOnFail: false)
    // 한계점을 찾는 게 목적이라 중간에 멈추면 안 됨
    'http_req_duration{name:GET_todos}': [{ threshold: 'p(95)<1000', abortOnFail: false }],
    'http_req_duration{name:GET_keepers}': [{ threshold: 'p(95)<1000', abortOnFail: false }],
    http_req_failed: [{ threshold: 'rate<0.05', abortOnFail: false }],
  },
};

export function setup() {
  // 1. 로그인
  const loginRes = http.post(`${BASE_URL}/api/auth/login`,
    JSON.stringify({ email: 'gptjd3@daum.net', password: '-' }),
    { headers: { 'Content-Type': 'application/json' } }
  );

  const token = loginRes.json('accessToken');
  check(loginRes, { 'login success': (r) => r.status === 200 });

  if (!token) {
    console.error('로그인 실패 — 테스트 중단');
    return {};
  }

  return { token };
}

export default function (data) {
  if (!data.token) return;

  const headers = {
    Authorization: `Bearer ${data.token}`,
  };

  const rand = Math.random();

  // ── 80% 읽기: 할일 조회 (Postgres) ──
  if (rand < 0.8) {
    const res = http.get(
      `${BASE_URL}/api/todos?completed=false&page=0&size=10`,
      { headers, tags: { name: 'GET_todos' } }
    );
    check(res, { 'todos 200': (r) => r.status === 200 });
  }
  // ── 20% 읽기: 랭킹 조회 (Redis ZSET) ──
  else {
    const res = http.get(
      `${BASE_URL}/api/rankings/around`,
      { headers, tags: { name: 'GET_keepers' } }
    );
    check(res, { 'keepers 200': (r) => r.status === 200 });
  }

  sleep(1);
}
