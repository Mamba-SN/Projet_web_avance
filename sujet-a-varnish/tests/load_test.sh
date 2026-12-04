#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8085}"
REQUESTS="${REQUESTS:-200}"
CONCURRENCY="${CONCURRENCY:-20}"

echo "============================================================"
echo " Test de charge & simulation DDoS — Sujet A (Varnish + WAF)"
echo " Cible : ${BASE_URL}/api/v1/items"
echo " Requêtes : ${REQUESTS} | Concurrence : ${CONCURRENCY}"
echo "============================================================"

if command -v ab >/dev/null 2>&1; then
  ab -n "${REQUESTS}" -c "${CONCURRENCY}" "${BASE_URL}/api/v1/items"
else
  echo "[INFO] ApacheBench (ab) absent — fallback sur curl parallèle"
  seq 1 "${REQUESTS}" | xargs -n1 -P"${CONCURRENCY}" -I{} \
    curl -s -o /dev/null -w "%{http_code}\n" "${BASE_URL}/api/v1/items" | sort | uniq -c
fi
