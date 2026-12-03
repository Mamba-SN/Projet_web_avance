# Rapport Technique — Sécurité du Périmètre, Haute Disponibilité & Observabilité

> **Squelette prêt à compléter** (objectif : 15 à 25 pages une fois enrichi de vos captures d'écran Grafana/HAProxy, extraits de logs ModSecurity, résultats de benchmarks `ab` et analyses critiques).

## Informations générales

- **Formation** : Master 2 — Développement Web Avancé
- **Binôme** : [Nom Prénom 1] & [Nom Prénom 2]
- **Date** : [Date de rendu]
- **Dépôt Git** : [Lien GitHub / GitLab]

---

## 1. Introduction & Contexte (1–2 pages)

- Problématiques modernes des infrastructures web : exposition aux attaques DDoS/OWASP, gestion du cycle de vie TLS, haute disponibilité et observabilité temps réel.
- Présentation synthétique des deux sujets complémentaires :
  - **Sujet A** : Défense en profondeur en périphérie avec Varnish Cache et ModSecurity WAF.
  - **Sujet B** : Séparation des responsabilités entre répartition de charge (HAProxy) et terminaison TLS / routage applicatif (Caddy), avec observabilité Prometheus/Grafana.

## 2. Socle Applicatif & Méthodologie DevOps (2–3 pages)

- Architecture de l'API Node.js/Express partagée (`shared/backend/`) et contrat OpenAPI 3.0.
- Conteneurisation Docker multi-services, isolation réseau, principes de sécurité (utilisateur non-root, healthchecks).
- Automatisation : `Makefile`, scripts de tests de régression et pipeline CI/CD GitHub Actions.

## 3. Sujet A — Sécurité du Périmètre avec Varnish & ModSecurity (5–7 pages)

### 3.1 Architecture & Flux de requêtes
- Insérer le schéma d'architecture (`docs/architecture.md`) et justifier l'ordre **Varnish -> WAF -> Backend** (absorption de charge/DDoS et cache avant le coût CPU d'inspection du WAF).

### 3.2 Configuration Varnish (`default.vcl`)
- Gestion des ACL (`admin_allowlist`, `purge_allowlist`, `blocked_ips`).
- Filtrage des requêtes HTTP malveillantes (méthodes, User-Agents, Path Traversal, fichiers sensibles).
- Protection DDoS dynamique via `vmod_vsthrottle` (seuils globaux et seuils stricts par endpoint, code `429` et `Retry-After`).
- Politique de cache (`HIT`/`MISS`, mode `grace`) et durcissement des en-têtes HTTP.

### 3.3 Intégration du WAF ModSecurity (OWASP CRS)
- Architecture Nginx + ModSecurity v3 + OWASP Core Rule Set (Paranoia Level, Anomaly Scoring).
- Règles personnalisées (`waf/custom-rules.conf`) et analyse des logs d'audit JSON.

### 3.4 Validation, Audit de Sécurité & Résultats de Charge
- Tableau récapitulatif des tests automatisés (`make test-a`).
- Résultats du test de charge (`make load-a`) : comparaison latence/débit avec cache HIT vs MISS et déclenchement du rate-limiting.
- Captures d'écran du dashboard Grafana (`http://localhost:3001`).

## 4. Sujet B — Architecture HAProxy + Caddy en Chaîne (5–7 pages)

### 4.1 Architecture & Séparation des Responsabilités
- Insérer le schéma d'architecture (`docs/architecture.md`).
- Analyse comparative : pourquoi chaîner HAProxy (L4/L7) et Caddy (TLS + routage) ?

### 4.2 Couche Front-end : HAProxy (`haproxy.cfg`)
- Mode **L4 TCP Passthrough (`:443`)** : inspection SNI (`req_ssl_hello_type 1`), healthchecks `ssl-hello-chk`, zéro déchiffrement TLS sur HAProxy.
- Mode **L7 HTTP (`:80`)** : algorithme `leastconn`, `option forwardfor`, ACL de routage, healthchecks HTTP.
- Exposition des statistiques (`:8404/stats`) et du service natif Prometheus (`:8405/metrics`).

### 4.3 Couche Back-end : Caddy (`Caddyfile`)
- Terminaison TLS automatique (`tls internal` en dev/démo, transition transparente vers ACME/Let's Encrypt en production).
- Routage applicatif avancé (`/api/*`, `/docs`, `/static`), compression `zstd`/`gzip`, en-têtes HSTS et répartition sur 3 réplicas backend.

### 4.4 Observabilité & Benchmarks
- Chaîne complète Prometheus -> Grafana (`http://localhost:3002`).
- Résultats des tests automatisés (`make test-b`) et de charge (`make load-b`) : preuve de distribution équitable sur les 2 nœuds Caddy et les 3 backends.
- Test de résilience / tolérance aux pannes (arrêt d'un conteneur `caddy-2` ou `backend-3` pendant la charge et observation du basculement automatique).

## 5. Analyse Comparative, Limites & Perspectives (2–3 pages)

- Retour d'expérience sur les compromis performance vs sécurité (latence ajoutée par le WAF, gestion du `X-Forwarded-For` / PROXY protocol en L4).
- Pistes d'évolution en production :
  - Combinaison des deux architectures (Varnish/WAF + HAProxy + Caddy).
  - Déploiement Kubernetes / Ingress, certificats Let's Encrypt DNS-01, alerting Prometheus Alertmanager, intégration CrowdSec.

## 6. Conclusion (1 page)

- Synthèse des compétences acquises et bilan du travail en binôme.
