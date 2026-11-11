// k6 load test — "deadline-rush" login spike (AS- / LB- evidence).
//
// The submission app verifies passwords with bcrypt (cost 12) on every
// POST /login. bcrypt is deliberately CPU-expensive, so a realistic burst of
// students logging in near the deadline saturates the 2x t3.micro fleet and
// pushes ASG average CPU past the 50% target-tracking threshold, triggering a
// genuine HTTP-driven scale-out. When the spike ends, CPU falls and the ASG
// scales back in.
//
//   export BASE_URL=http://<alb-dns-name>
//   k6 run scripts/load_test.js
//
import http from "k6/http";
import { check, sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://localhost:8080";

// A seeded student (exists in the users table, so bcrypt.checkpw runs).
const LOGIN_USER = __ENV.LOGIN_USER || "alice";
const LOGIN_PASS = __ENV.LOGIN_PASS || "<DEMO_PASSWORD>";

export const options = {
  scenarios: {
    // Primary driver: CPU-heavy bcrypt logins (bounded ramp).
    login_spike: {
      executor: "ramping-vus",
      exec: "loginFlow",
      startVUs: 0,
      stages: [
        { duration: "1m", target: 40 }, // ramp up to the rush
        { duration: "8m", target: 40 }, // sustain -> CPU > 50% -> scale out
        { duration: "1m", target: 0 },  // deadline passes -> ramp down -> scale in
      ],
      gracefulStop: "15s",
    },
    // Secondary: steady unauthenticated health traffic (load-balancing / LB-).
    health_traffic: {
      executor: "constant-vus",
      exec: "healthCheck",
      vus: 5,
      duration: "10m",
    },
  },
  // Stress/scaling driver, not an SLA gate — don't abort under load.
  thresholds: {},
};

// CPU-heavy: each iteration is one bcrypt verification server-side.
export function loginFlow() {
  const res = http.post(
    `${BASE_URL}/login`,
    { username: LOGIN_USER, password: LOGIN_PASS },
    { redirects: 0 } // don't follow the post-login 302; keep the cost = 1 bcrypt
  );
  check(res, {
    "login handled (200/302)": (r) => r.status === 200 || r.status === 302,
  });
}

// Cheap: health check for load-balancing evidence.
export function healthCheck() {
  const res = http.get(`${BASE_URL}/health`);
  check(res, {
    "status 200": (r) => r.status === 200,
    "has X-Instance-Id": (r) => r.headers["X-Instance-Id"] !== undefined,
  });
  sleep(1);
}
