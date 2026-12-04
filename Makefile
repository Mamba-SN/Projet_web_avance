.PHONY: help up-a down-a logs-a test-a load-a up-b down-b logs-b test-b load-b up-all down-all test-backend validate clean

COMPOSE_A := docker compose -f sujet-a-varnish/docker-compose.yml
COMPOSE_B := docker compose -f sujet-b-haproxy-caddy/docker-compose.yml

help: ## Affiche l'aide des commandes disponibles
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

# --- Sujet A : Varnish + ModSecurity WAF ---
up-a: ## Démarre l'environnement Sujet A (Varnish + WAF + Prometheus + Grafana)
	docker build --network=host -t sujet-a-backend:local shared/backend
	docker build --network=host -t sujet-a-varnish:local sujet-a-varnish/varnish
	docker build --network=host -t sujet-a-varnish-exporter:local sujet-a-varnish/varnish-exporter
	$(COMPOSE_A) up -d

down-a: ## Arrête l'environnement Sujet A
	$(COMPOSE_A) down -v

logs-a: ## Affiche les logs en direct du Sujet A
	$(COMPOSE_A) logs -f

test-a: ## Exécute les tests automatisés de sécurité du Sujet A
	bash sujet-a-varnish/tests/test_security.sh

load-a: ## Lance le test de charge / simulation DDoS du Sujet A
	bash sujet-a-varnish/tests/load_test.sh

# --- Sujet B : HAProxy + Caddy en chaîne ---
up-b: ## Démarre l'environnement Sujet B (HAProxy + Caddy + 3 Backends + Observabilité)
	$(COMPOSE_B) up -d --build

down-b: ## Arrête l'environnement Sujet B
	$(COMPOSE_B) down -v

logs-b: ## Affiche les logs en direct du Sujet B
	$(COMPOSE_B) logs -f

test-b: ## Exécute les tests automatisés de la chaîne HAProxy + Caddy (Sujet B)
	bash sujet-b-haproxy-caddy/tests/test_chain.sh

load-b: ## Lance le test de charge et répartition du Sujet B
	bash sujet-b-haproxy-caddy/tests/load_test.sh

# --- Pilotage global & Qualité ---
up-all: up-a up-b ## Démarre les deux projets simultanément (sans conflit de ports)

down-all: down-a down-b ## Arrête les deux projets et supprime les volumes

test-backend: ## Exécute les tests unitaires de l'API Node.js partagée
	cd shared/backend && npm install && npm test

validate: ## Valide les fichiers Docker Compose, scripts shell et dashboards JSON
	$(COMPOSE_A) config -q
	$(COMPOSE_B) config -q
	bash -n sujet-a-varnish/tests/test_security.sh
	bash -n sujet-a-varnish/tests/load_test.sh
	bash -n sujet-b-haproxy-caddy/tests/test_chain.sh
	bash -n sujet-b-haproxy-caddy/tests/load_test.sh
	node --check shared/backend/src/server.js
	python3 -m json.tool sujet-a-varnish/observability/grafana/provisioning/dashboards/sujet-a-varnish-security.json > /dev/null
	python3 -m json.tool sujet-b-haproxy-caddy/observability/grafana/provisioning/dashboards/sujet-b-haproxy-caddy.json > /dev/null
	@echo "[OK] Toutes les validations statiques ont réussi."

clean: down-all ## Nettoyage complet des conteneurs et volumes des deux projets
