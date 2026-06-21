/**
 * MO 부하 테스트 - Stage 1: 베이스라인 측정
 *
 * 목적: 정상 상태에서의 응답 시간 기록 (비교 기준)
 * 실행: k6 run --env BASE_URL=https://your-cloudfront.net scripts/01-baseline.js
 */
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

export const options = {
  vus: 5,
  duration: '2m',
  thresholds: {
    http_req_duration: ['p(95)<500'],
    http_req_failed: ['rate<0.01'],
  },
};

export function setup() {
  const res = http.post(`${BASE_URL}/api/auth/login`,
    JSON.stringify({ email: 'gptjd3@daum.net', password: '-' }),
    { headers: { 'Content-Type': 'application/json' } }
  );

  const token = res.json('accessToken');
  check(res, { 'login success': (r) => r.status === 200 });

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
