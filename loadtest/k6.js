// Нагрузочный тест для защиты: k6 run -e BASE_URL=https://your.domain loadtest/k6.js
// /api/stress сжигает CPU -> HPA поднимает реплики hotel-service с 2 до 5.
import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  stages: [
    { duration: '1m', target: 20 },
    { duration: '3m', target: 80 },
    { duration: '1m', target: 0 },
  ],
  thresholds: { http_req_failed: ['rate<0.05'], http_req_duration: ['p(95)<2000'] },
};
const BASE = __ENV.BASE_URL || 'http://localhost:8001';

export default function () {
  check(http.get(`${BASE}/api/stress?ms=150`), { 'stress 200': (r) => r.status === 200 });
  check(http.get(`${BASE}/api/hotels?city=Astana`), { 'hotels 200': (r) => r.status === 200 });
  sleep(0.2);
}
