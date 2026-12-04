#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8085}"
PASSED=0
FAILED=0

assert_status() {
  local name="$1"
  local expected="$2"
  shift 2
  local actual
  actual=$(curl -s -o /dev/null -w "%{http_code}" "$@")
  if [[ "$actual" == "$expected" ]]; then
    echo "[PASS] ${name} -> HTTP ${actual}"
    PASSED=$((PASSED + 1))
  else
    echo "[FAIL] ${name} -> attendu HTTP ${expected}, reçu HTTP ${actual}"
    FAILED=$((FAILED + 1))
  fi
}

echo "============================================================"
echo " Tests automatisés — Sujet A : Varnish + ModSecurity WAF"
echo " Cible : ${BASE_URL}"
echo "============================================================"

# 1. Santé et trafic légitime
assert_status "Healthcheck backend via Varnish + WAF" "200" "${BASE_URL}/health"
assert_status "API GET /api/v1/items (trafic légitime)" "200" "${BASE_URL}/api/v1/items"

# 2. Vérification du cache Varnish (MISS puis HIT)
cache_header=$(curl -sI "${BASE_URL}/api/v1/items" | grep -i '^X-Cache:' | tr -d '\r' || true)
echo "[INFO] En-tête cache sur 2e appel : ${cache_header:-absent}"
if echo "${cache_header}" | grep -qi "HIT"; then
  echo "[PASS] Cache Varnish HIT détecté"
  PASSED=$((PASSED + 1))
else
  echo "[FAIL] Cache Varnish HIT attendu sur /api/v1/items"
  FAILED=$((FAILED + 1))
fi

# 3. Filtrage ACL Varnish sur /admin/status
assert_status "ACL Varnish bloque /admin/status" "403" "${BASE_URL}/admin/status"

# 4. Filtrage méthode HTTP non autorisée
assert_status "Varnish bloque méthode TRACE (405)" "405" -X TRACE "${BASE_URL}/api/v1/items"

# 5. Filtrage requêtes HTTP malveillantes en périphérie (Varnish)
assert_status "Varnish bloque User-Agent scanner (sqlmap)" "403" -A "sqlmap/1.7" "${BASE_URL}/api/v1/items"
assert_status "Varnish bloque Path Traversal (../)" "403" --path-as-is "${BASE_URL}/../../etc/passwd"
assert_status "Varnish bloque accès fichier sensible (.env)" "403" "${BASE_URL}/.env"

# 6. Filtrage WAF ModSecurity (OWASP CRS + règles personnalisées)
assert_status "WAF ModSecurity bloque SQL Injection (OWASP CRS)" "403" \
  --get --data-urlencode "q=1' OR '1'='1' UNION SELECT null,version()--" \
  "${BASE_URL}/api/v1/search"

assert_status "WAF ModSecurity bloque XSS (OWASP CRS)" "403" \
  --get --data-urlencode "q=<script>alert('xss')</script>" \
  "${BASE_URL}/api/v1/search"

assert_status "WAF ModSecurity bloque règle personnalisée (X-Attack-Test)" "403" \
  -H "X-Attack-Test: blockme" "${BASE_URL}/api/v1/info"

# 7. Protection DDoS / Rate-limiting dynamique Varnish (vsthrottle)
echo "[INFO] Test du rate-limiting Varnish (envoi de 15 requêtes rapides sur /api/v1/search)..."
got_429=0
for i in $(seq 1 15); do
  code=$(curl -s -o /dev/null -w "%{http_code}" "${BASE_URL}/api/v1/search?q=test${i}")
  if [[ "$code" == "429" ]]; then
    got_429=1
    break
  fi
done

if [[ "$got_429" -eq 1 ]]; then
  echo "[PASS] Rate-limiting Varnish déclenché (HTTP 429 Too Many Requests)"
  PASSED=$((PASSED + 1))
else
  echo "[FAIL] Rate-limiting Varnish (429) non déclenché"
  FAILED=$((FAILED + 1))
fi

echo "============================================================"
echo " Résultat : ${PASSED} réussis, ${FAILED} échoués"
echo "============================================================"
[[ "$FAILED" -eq 0 ]]
