/**
 * MO 부하 테스트 - Stage 3: 한계점 지속 (진짜 터지는지 확인)
 *
 * 목적: Stage 2에서 찾은 한계 근처를 10분 유지하며 시간 경과에 따른 열화 관찰
 * 실행: k6 run --env BASE_URL=https://your-cloudfront.net --env TARGET_VUS=50 scripts/03-sustain.js
 *
 * TARGET_VUS: Stage 2에서 "5xx가 시작되거나 p95가 1초 넘긴 동접 수"로 설정
 *
 * 관찰 포인트:
 *   - 2분은 버텼는데 10분은 못 버티는가? (메모리 누수, 커넥션 풀 고갈)
 *   - JVM 힙 사용률이 시간에 따라 계속 올라가는가? (GC 못 따라잡는 상태)
 *   - 가용 메모리가 0에 수렴하는가? (OOM 임박)
 */
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const TARGET_VUS = parseInt(__ENV.TARGET_VUS || '50');

export const options = {
  stages: [
    { duration: '1m', target: TARGET_VUS },   // 램프업
    { duration: '10m', target: TARGET_VUS },   // 한계점 지속
    { duration: '1m', target: 0 },             // 정리
  ],
  thresholds: {
    http_req_duration: [{ threshold: 'p(95)<2000', abortOnFail: false }],
    http_req_failed: [{ threshold: 'rate<0.10', abortOnFail: false }],
  },
};

export function setup() {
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

  if (rand < 0.8) {
    const res = http.get(
      `${BASE_URL}/api/todos?completed=false&page=0&size=10`,
      { headers, tags: { name: 'GET_todos' } }
    );
    check(res, { 'todos 200': (r) => r.status === 200 });
  } else {
    const res = http.get(
      `${BASE_URL}/api/rankings/around`,
      { headers, tags: { name: 'GET_keepers' } }
    );
    check(res, { 'keepers 200': (r) => r.status === 200 });
  }

  sleep(1);
}
