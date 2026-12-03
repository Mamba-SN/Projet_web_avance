# Architecture des Projets — Sujet A & Sujet B

Ce document présente l'architecture technique, les flux réseau et la séparation des responsabilités des deux environnements.

---

## 1. Sujet A — Sécurité du périmètre avec Varnish + ModSecurity WAF

### Schéma d'architecture

```mermaid
flowchart LR
    Client["Client / Attaquant"] -->|HTTP :8081| Varnish["Varnish Cache 7\nACL + Filtrage HTTP\nRate-Limit vsthrottle\nCache HIT/MISS"]
    Varnish -->|Trafic autorisé :8080| WAF["ModSecurity WAF\nNginx + OWASP CRS\nRègles SQLi / XSS / RCE"]
    WAF -->|Trafic sain :3000| Backend["API Backend Node.js\nExpress + /metrics"]

    Varnish -.->|VSM partagé| VExp["varnish_exporter :9131"]
    Prom["Prometheus :9091"] -->|Scrape| VExp
    Prom -->|Scrape| Backend
    Grafana["Grafana :3001"] -->|Requêtes PromQL| Prom
```

### Séparation des responsabilités (Défense en profondeur)

| Couche | Composant | Responsabilités |
| --- | --- | --- |
| **Périmètre L7 / Edge** | Varnish Cache (`default.vcl`) | ACL IP (`admin_allowlist`, `purge_allowlist`, `blocked_ips`), filtrage méthodes HTTP, blocage scanners/User-Agents et Path Traversal, rate-limiting dynamique (`vmod_vsthrottle`), cache haute performance, durcissement des en-têtes HTTP. |
| **WAF Applicatif** | ModSecurity v3 + OWASP CRS | Inspection approfondie du corps et des paramètres HTTP (SQLi, XSS, LFI, Command Injection), règles personnalisées, journalisation d'audit JSON. |
| **Application** | Backend Node.js/Express | Logique métier REST, exposition OpenAPI, métriques applicatives Prometheus. |
| **Observabilité** | Varnish Exporter + Prometheus + Grafana | Suivi du taux de cache (Hit Ratio), volume de blocages synthétiques (403/429), trafic atteignant réellement le backend. |

---

## 2. Sujet B — HAProxy + Caddy en chaîne

### Schéma d'architecture

```mermaid
flowchart LR
    Client["Client HTTPS / HTTP"] -->|L4 TLS :8443| HAProxy["HAProxy 3.0\nL4 TCP Passthrough\nL7 HTTP Load Balancer\nStats :8404 / Metrics :8405"]
    Client -->|L7 HTTP :8080| HAProxy

    HAProxy -->|Round-Robin / LeastConn| Caddy1["Caddy 1\nTerminaison TLS auto\nRoutage /api /static /docs\nMetrics :2019"]
    HAProxy -->|Round-Robin / LeastConn| Caddy2["Caddy 2\nTerminaison TLS auto\nRoutage /api /static /docs\nMetrics :2019"]

    Caddy1 --> B1["backend-1 :3000"]
    Caddy1 --> B2["backend-2 :3000"]
    Caddy1 --> B3["backend-3 :3000"]
    Caddy2 --> B1
    Caddy2 --> B2
    Caddy2 --> B3

    Prom["Prometheus :9092"] -->|Scrape :8405| HAProxy
    Prom -->|Scrape :2019| Caddy1
    Prom -->|Scrape :2019| Caddy2
    Prom -->|Scrape :3000| B1
    Prom -->|Scrape :3000| B2
    Prom -->|Scrape :3000| B3
    Grafana["Grafana :3002"] -->|PromQL| Prom
```

### Séparation des responsabilités

| Couche | Composant | Responsabilités |
| --- | --- | --- |
| **Front-end Load Balancer** | HAProxy 3.0 | Équilibrage de charge haute performance en **L4 TCP Passthrough** (`:443`, sans déchiffrer TLS) et en **L7 HTTP** (`:80`), healthchecks actifs (`ssl-hello-chk` et `httpchk`), exposition native des métriques Prometheus (`:8405/metrics`) et Stats UI (`:8404/stats`). |
| **Back-end TLS & Routage** | Caddy 2.8 (x2) | **Terminaison TLS automatique** (`tls internal` en local, ACME/Let's Encrypt en production), compression `zstd`/`gzip`, en-têtes de sécurité (HSTS), routage avancé (`/api/*`, `/docs`, `/static`), répartition secondaire vers le pool applicatif, métriques Prometheus (`:2019/metrics`). |
| **Pool Applicatif** | Backend Node.js (x3) | Traitement métier sans état, exposition de l'identifiant d'instance (`X-Backend-Instance`) pour prouver la distribution de charge, métriques `/metrics`. |
| **Observabilité** | Prometheus + Grafana | Corrélation des métriques sur toute la chaîne : sessions HAProxy, santé des nœuds Caddy, requêtes par nœud Caddy, distribution par réplica backend. |
