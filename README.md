# Projet Web Avancé — Sécurité du Périmètre, Haute Disponibilité & Observabilité

Ce dépôt regroupe deux environnements Docker Compose indépendants et prêts à l'emploi répondant aux deux sujets du projet en binôme (Master 2 — Développement Web Avancé) :

- **Sujet A (`sujet-a-varnish/`)** : Sécurité du périmètre avec **Varnish Cache** (ACL strictes, filtrage HTTP, rate-limiting dynamique `vmod_vsthrottle`) couplé au **WAF ModSecurity (OWASP CRS)** + stack d'observabilité **Prometheus / Grafana**.
- **Sujet B (`sujet-b-haproxy-caddy/`)** : Architecture en chaîne **HAProxy (L4/L7)** + **Caddy (terminaison TLS automatique & routage avancé)** devant 3 réplicas d'API Node.js + stack d'observabilité **Prometheus / Grafana**.

---

## Arborescence du dépôt

```text
.
├── Makefile                          # Commandes unifiées (up, down, test, load, validate)
├── .github/workflows/ci.yml          # Pipeline CI/CD GitHub Actions
├── shared/
│   └── backend/                      # API REST Node.js/Express + prom-client + OpenAPI 3.0
├── sujet-a-varnish/
│   ├── docker-compose.yml            # Varnish + Exporter + ModSecurity WAF + Backend + Prom/Grafana
│   ├── varnish/                      # Dockerfile (varnish + vmod_vsthrottle) & default.vcl
│   ├── waf/                          # Règles personnalisées ModSecurity
│   ├── observability/                # Prometheus & Dashboard Grafana préconfiguré
│   └── tests/                        # Tests sécurité automatisés & script de charge
├── sujet-b-haproxy-caddy/
│   ├── docker-compose.yml            # HAProxy + 2x Caddy + 3x Backends + Prom/Grafana
│   ├── haproxy/                      # haproxy.cfg (L4 TLS Passthrough, L7 HTTP, Stats, Metrics)
│   ├── caddy/                        # Caddyfile (TLS internal, routage avancé) & site statique
│   ├── observability/                # Prometheus & Dashboard Grafana préconfiguré
│   └── tests/                        # Tests de chaîne/TLS/LB & script de charge
└── docs/
    ├── architecture.md               # Schémas d'architecture et séparation des responsabilités
    ├── backlog-user-stories.md       # Backlog agile et User Stories
    └── rapport-technique-template.md # Squelette du rapport technique (15–25 pages)
```

---

## Prérequis

- **Docker** et **Docker Compose v2** (`docker compose version`)
- **curl** et **bash** (pour les scripts de tests)
- Optionnel : **ApacheBench (`ab`)** pour les benchmarks de charge, **Node.js 20+** pour exécuter les tests unitaires backend en local

---

## Démarrage rapide (depuis zéro)

> Les deux environnements utilisent des ports distincts et peuvent être démarrés indépendamment ou simultanément sans conflit.

### Sujet A — Sécurité du périmètre avec Varnish + ModSecurity WAF

```bash
# 1. Construire et démarrer toute la stack Sujet A
make up-a

# 2. Exécuter la suite de tests automatisés (Cache, ACL, WAF SQLi/XSS, Rate-Limit 429)
make test-a

# 3. Lancer un test de charge / simulation DDoS
make load-a

# 4. Arrêter et nettoyer
make down-a
```

| Service (Sujet A) | URL locale | Rôle |
| --- | --- | --- |
| **Varnish (Entrée périmètre)** | `http://localhost:8081` | Filtrage ACL, Rate-Limiting (`vsthrottle`), Cache HIT/MISS |
| **WAF ModSecurity (debug)** | `http://localhost:8082` | Accès direct local au WAF pour comparaison |
| **Prometheus** | `http://localhost:9091` | Collecte métriques Varnish Exporter & Backend |
| **Grafana** | `http://localhost:3001` | Dashboard préconfiguré (`admin` / `admin`) |

### Sujet B — HAProxy + Caddy en chaîne

```bash
# 1. Construire et démarrer toute la stack Sujet B
make up-b

# 2. Exécuter la suite de tests automatisés (L4 TLS, L7 HTTP, Load-Balancing, Metrics)
make test-b

# 3. Lancer le benchmark et vérifier la répartition de charge
make load-b

# 4. Arrêter et nettoyer
make down-b
```

| Service (Sujet B) | URL locale | Rôle |
| --- | --- | --- |
| **HAProxy L4 (HTTPS/TLS)** | `https://localhost:8443` | TCP/TLS Passthrough vers `caddy-1` / `caddy-2` (TLS terminé par Caddy) |
| **HAProxy L7 (HTTP)** | `http://localhost:8080` | Load-balancing HTTP L7 (`leastconn`) + healthchecks |
| **HAProxy Stats UI** | `http://localhost:8404/stats` | Tableau de bord temps réel HAProxy |
| **HAProxy Prometheus** | `http://localhost:8405/metrics` | Métriques natives Prometheus |
| **Prometheus** | `http://localhost:9092` | Scrape HAProxy, Caddy 1/2 et Backends 1/2/3 |
| **Grafana** | `http://localhost:3002` | Dashboard préconfiguré (`admin` / `admin`) |

---

## Commandes de démonstration utiles

### Tester le Sujet A manuellement

```bash
# Trafic légitime (2e appel -> X-Cache: HIT)
curl -i http://localhost:8081/api/v1/items

# Blocage ACL Varnish sur /admin/status (403)
curl -i http://localhost:8081/admin/status

# Blocage User-Agent malveillant par Varnish (403)
curl -i -A "sqlmap/1.7" http://localhost:8081/api/v1/items

# Blocage SQL Injection par ModSecurity WAF (403)
curl -i --get --data-urlencode "q=1' OR '1'='1" http://localhost:8081/api/v1/search

# Blocage XSS par ModSecurity WAF (403)
curl -i --get --data-urlencode "q=<script>alert(1)</script>" http://localhost:8081/api/v1/search
```

### Tester le Sujet B manuellement

```bash
# Terminaison TLS par Caddy via HAProxy L4 (certificat interne auto-signé -> -k)
curl -sk https://localhost:8443/api/v1/info

# Vérifier le certificat TLS délivré par Caddy
openssl s_client -connect localhost:8443 -servername localhost </dev/null 2>/dev/null | openssl x509 -noout -issuer -subject

# Routage L7 HTTP via HAProxy
curl -s http://localhost:8080/api/v1/info
```

---

## Validation & Qualité

```bash
# Valider les docker-compose, scripts shell, JS et dashboards Grafana
make validate

# Exécuter les tests unitaires de l'API backend (nécessite Node.js 20+)
make test-backend
```

## Documentation complémentaire

- [Architecture détaillée](docs/architecture.md)
- [Backlog & User Stories](docs/backlog-user-stories.md)
- [Contrat OpenAPI 3.0](shared/backend/openapi.yaml)
- [Squelette du rapport technique](docs/rapport-technique-template.md)
# Projet_web_avance
# Projet_web_avance
