// k6 load test — bounded ramp to ~50 VUs over 5 minutes.
// Drives the ALB so target-tracking CPU scaling and load balancing are visible
// on the CloudWatch dashboard (AS- / LB- evidence).
//
//   export BASE_URL=http://<alb-dns-name>
//   k6 run scripts/load_test.js
//
import http from "k6/http";
import { check, sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://localhost:8080";

export const options = {
  scenarios: {
    ramp: {
      executor: "ramping-vus",
      startVUs: 0,
      stages: [
        { duration: "1m", target: 50 }, // ramp up
        { duration: "3m", target: 50 }, // hold
        { duration: "1m", target: 0 },  // ramp down
      ],
      gracefulStop: "15s",
    },
  },
  thresholds: {
    http_req_failed: ["rate<0.05"],
    http_req_duration: ["p(95)<2000"],
  },
};

export default function () {
  // Mix of health checks and the login page (cheap, unauthenticated).
  const res = http.get(`${BASE_URL}/health`);
  check(res, {
    "status 200": (r) => r.status === 200,
    "has X-Instance-Id": (r) => r.headers["X-Instance-Id"] !== undefined,
  });
  http.get(`${BASE_URL}/login`);
  sleep(1);
}
