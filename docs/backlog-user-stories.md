# Backlog & User Stories

Ce document recense le découpage agile des deux projets (livrable complémentaire de cadrage & conception).

## Epic 1 — Socle applicatif & DevOps commun

| ID | User Story | Critères d'acceptation | Statut |
| --- | --- | --- | --- |
| US-01 | En tant que développeur, je veux une API REST légère instrumentée (OpenAPI + `/metrics` + `/health`) afin de tester le routage, le cache et la sécurité. | Endpoints `/health`, `/api/v1/items`, `/api/v1/search`, `/api/v1/info`, `/admin/status`, `/metrics`, `/openapi.yaml` fonctionnels et testés. | Fait |
| US-02 | En tant qu'équipe, je veux un `Makefile` et une pipeline CI/CD GitHub Actions afin de valider automatiquement nos configurations à chaque commit. | `make validate` et workflow CI verts sur les deux stacks. | Fait |

## Epic 2 — Sujet A : Sécurité du périmètre avec Varnish + WAF

| ID | User Story | Critères d'acceptation | Statut |
| --- | --- | --- | --- |
| US-03 | En tant qu'administrateur sécurité, je veux restreindre l'accès à `/admin/*` et `PURGE` via des ACL Varnish afin de bloquer les accès non autorisés en périphérie. | Toute requête externe sur `/admin/status` reçoit `403 Forbidden` avant d'atteindre le WAF/backend. | Fait |
| US-04 | En tant qu'administrateur sécurité, je veux filtrer les scanners et chemins malveillants (`sqlmap`, `../`, `.env`) directement dans Varnish afin de préserver les ressources applicatives. | Les requêtes malveillantes reçoivent une réponse synthétique JSON `403` de Varnish. | Fait |
| US-05 | En tant qu'ingénieur SRE, je veux activer un rate-limiting dynamique par IP (`vmod_vsthrottle`) afin de mitiger les attaques DDoS basiques / brute-force. | Au-delà du seuil configuré, Varnish retourne `429 Too Many Requests` avec `Retry-After`. | Fait |
| US-06 | En tant qu'administrateur sécurité, je veux coupler Varnish avec ModSecurity (OWASP CRS) afin de bloquer les attaques applicatives complexes (SQLi, XSS, RCE). | Les payloads SQLi/XSS sur `/api/v1/search` sont bloqués en `403` et journalisés en JSON. | Fait |
| US-07 | En tant qu'opérateur, je veux visualiser le Cache Hit Ratio et les blocages de sécurité dans Grafana. | Dashboard `Sujet A` provisionné automatiquement sur `http://localhost:3001`. | Fait |

## Epic 3 — Sujet B : HAProxy + Caddy en chaîne

| ID | User Story | Critères d'acceptation | Statut |
| --- | --- | --- | --- |
| US-08 | En tant qu'architecte réseau, je veux configurer HAProxy en mode L4 TCP Passthrough (`:443`) et L7 HTTP (`:80`) afin d'équilibrer la charge vers plusieurs nœuds Caddy. | Trafic HTTPS et HTTP réparti sur `caddy-1` et `caddy-2` avec healthchecks actifs. | Fait |
| US-09 | En tant qu'ingénieur plateforme, je veux déléguer la terminaison TLS automatique et le routage avancé à Caddy afin de séparer les responsabilités. | Certificats TLS servis par Caddy (`tls internal`), HSTS actif, routage `/api/*`, `/docs`, `/`. | Fait |
| US-10 | En tant qu'ingénieur SRE, je veux centraliser les métriques Prometheus de HAProxy, Caddy et des backends dans Grafana afin d'observer toute la chaîne. | Cibles `haproxy`, `caddy` et `backends` UP dans Prometheus et visibles sur `http://localhost:3002`. | Fait |
