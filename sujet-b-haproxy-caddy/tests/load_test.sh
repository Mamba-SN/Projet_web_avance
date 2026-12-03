#!/usr/bin/env bash
set -euo pipefail

HTTP_URL="${HTTP_URL:-http://localhost:8080}"
HTTPS_URL="${HTTPS_URL:-https://localhost:8443}"
REQUESTS="${REQUESTS:-300}"
CONCURRENCY="${CONCURRENCY:-30}"

echo "============================================================"
echo " Test de charge — Sujet B : HAProxy (L4/L7) + Caddy"
echo " Requêtes : ${REQUESTS} | Concurrence : ${CONCURRENCY}"
echo "============================================================"

if command -v ab >/dev/null 2>&1; then
  echo "--- Phase 1 : L7 HTTP (${HTTP_URL}/api/v1/info) ---"
  ab -n "${REQUESTS}" -c "${CONCURRENCY}" "${HTTP_URL}/api/v1/info"
else
  echo "[INFO] ApacheBench (ab) absent — fallback sur curl parallèle"
  seq 1 "${REQUESTS}" | xargs -n1 -P"${CONCURRENCY}" -I{} \
    curl -s -o /dev/null -w "%{http_code}\n" "${HTTP_URL}/api/v1/info" | sort | uniq -c
fi

echo "--- Phase 2 : Distribution L4 HTTPS (${HTTPS_URL}/api/v1/info) ---"
seq 1 60 | xargs -n1 -P10 -I{} \
  curl -sk "${HTTPS_URL}/api/v1/info" | grep -o '"instance":"[^"]*"' | sort | uniq -c
