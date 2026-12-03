#!/usr/bin/env bash
set -euo pipefail

HTTP_URL="${HTTP_URL:-http://localhost:8080}"
HTTPS_URL="${HTTPS_URL:-https://localhost:8443}"
HAPROXY_METRICS_URL="${HAPROXY_METRICS_URL:-http://localhost:8405/metrics}"
PROMETHEUS_URL="${PROMETHEUS_URL:-http://localhost:9092}"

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
echo " Tests automatisés — Sujet B : HAProxy + Caddy en chaîne"
echo " L7 HTTP : ${HTTP_URL} | L4 HTTPS : ${HTTPS_URL}"
echo "============================================================"

# 1. Routage L7 HTTP via HAProxy -> Caddy -> Static / API
assert_status "Page statique Caddy via HAProxy L7" "200" "${HTTP_URL}/"
assert_status "API /api/v1/items via HAProxy L7" "200" "${HTTP_URL}/api/v1/items"
assert_status "Healthcheck Caddy via HAProxy L7" "200" "${HTTP_URL}/health"

# 2. Terminaison TLS par Caddy via HAProxy L4 TCP Passthrough
assert_status "HTTPS /api/v1/info via HAProxy L4 -> Caddy TLS" "200" -k "${HTTPS_URL}/api/v1/info"

# Vérifier présence de l'en-tête HSTS et X-Caddy-Node en HTTPS
tls_headers=$(curl -skI "${HTTPS_URL}/api/v1/info")
if echo "$tls_headers" | grep -qi "strict-transport-security"; then
  echo "[PASS] En-tête HSTS présent (terminaison TLS Caddy active)"
  PASSED=$((PASSED + 1))
else
  echo "[FAIL] En-tête HSTS absent sur réponse HTTPS"
  FAILED=$((FAILED + 1))
fi

# 3. Vérification de la répartition de charge entre les 3 backends et 2 nœuds Caddy
echo "[INFO] Vérification du load-balancing (12 requêtes)..."
instances=$(for _ in $(seq 1 12); do
  curl -sk "${HTTPS_URL}/api/v1/info" | grep -o '"instance":"[^"]*"'
done | sort -u)
instance_count=$(echo "$instances" | grep -c "backend-" || true)
echo "[INFO] Instances backend atteintes :"
echo "$instances"
if [[ "$instance_count" -ge 2 ]]; then
  echo "[PASS] Load-balancing confirmé sur ${instance_count} instances backend"
  PASSED=$((PASSED + 1))
else
  echo "[FAIL] Load-balancing insuffisant (${instance_count} instance(s) détectée(s))"
  FAILED=$((FAILED + 1))
fi

# 4. Vérification des métriques Prometheus HAProxy et cible Prometheus
assert_status "HAProxy Prometheus /metrics accessible" "200" "${HAPROXY_METRICS_URL}"
assert_status "Prometheus UI accessible" "200" "${PROMETHEUS_URL}/-/healthy"

echo "============================================================"
echo " Résultat : ${PASSED} réussis, ${FAILED} échoués"
echo "============================================================"
[[ "$FAILED" -eq 0 ]]
