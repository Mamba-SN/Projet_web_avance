vcl 4.1;

import std;
import vsthrottle;

# =============================================================================
# Sujet A : Sécurité du périmètre avec Varnish
# - Filtrage strict par ACL et règles HTTP malveillantes
# - Protection DDoS basique via rate-limiting dynamique (vmod_vsthrottle)
# - Couplage en amont du WAF ModSecurity (OWASP CRS)
# =============================================================================

# Backend principal : le WAF ModSecurity (Nginx + OWASP CRS) qui relaie vers l'API
backend waf_backend {
    .host = "waf";
    .port = "8080";
    .connect_timeout = 3s;
    .first_byte_timeout = 15s;
    .between_bytes_timeout = 5s;
    .probe = {
        .url = "/health";
        .timeout = 2s;
        .interval = 5s;
        .window = 5;
        .threshold = 3;
    }
}

# --- Listes de contrôle d'accès (ACL) ---

# Adresses autorisées à accéder aux routes d'administration (/admin/*)
acl admin_allowlist {
    "127.0.0.1";
    "::1";
}

# Adresses autorisées à purger le cache (méthode PURGE)
acl purge_allowlist {
    "127.0.0.1";
    "::1";
    "172.16.0.0"/12;
    "192.168.0.0"/16;
}

# Liste noire d'IP explicitement bloquées (exemple RFC 5737)
acl blocked_ips {
    "198.51.100.10";
    "203.0.113.42";
}

sub vcl_recv {
    # Routage vers le WAF ModSecurity
    set req.backend_hint = waf_backend;

    # Conserver l'IP client réelle pour le WAF et le backend
    if (req.restarts == 0) {
        if (req.http.X-Forwarded-For) {
            set req.http.X-Forwarded-For = req.http.X-Forwarded-For + ", " + client.ip;
        } else {
            set req.http.X-Forwarded-For = client.ip;
        }
        set req.http.X-Real-IP = client.ip;
    }

    # Autoriser le healthcheck interne sans rate-limiting
    if (req.url == "/health") {
        return (pass);
    }

    # 1. Blocage des IPs en liste noire
    if (client.ip ~ blocked_ips) {
        return (synth(403, "Forbidden: IP blacklisted by perimeter ACL"));
    }

    # 2. Filtrage strict des méthodes HTTP autorisées
    if (req.method == "PURGE") {
        if (!client.ip ~ purge_allowlist) {
            return (synth(403, "Forbidden: PURGE not allowed from your IP"));
        }
        return (purge);
    }

    if (req.method != "GET" &&
        req.method != "HEAD" &&
        req.method != "POST" &&
        req.method != "PUT" &&
        req.method != "DELETE" &&
        req.method != "OPTIONS") {
        return (synth(405, "Method Not Allowed"));
    }

    # 3. Protection des routes sensibles (/admin/*) par ACL stricte
    if (req.url ~ "^/admin(/|$)") {
        if (!client.ip ~ admin_allowlist) {
            return (synth(403, "Forbidden: Admin route restricted by ACL"));
        }
        return (pass);
    }

    # 4. Filtrage des requêtes HTTP malveillantes en périphérie
    # 4a. Scanners de vulnérabilités / User-Agents suspects
    if (req.http.User-Agent ~ "(?i)(sqlmap|nikto|nmap|masscan|acunetix|nessus|dirbuster|gobuster|wpscan|havij|zgrab)") {
        return (synth(403, "Forbidden: Malicious User-Agent blocked"));
    }

    # 4b. Path traversal, octets nuls et fichiers sensibles
    if (req.url ~ "(?i)(\.\./|%2e%2e|%00|/etc/passwd|/etc/shadow|\.env|\.git|wp-admin|wp-login\.php|phpmyadmin)") {
        return (synth(403, "Forbidden: Malicious path pattern blocked"));
    }

    # 4c. En-tête Host manquant en HTTP/1.1
    if (!req.http.Host && req.proto == "HTTP/1.1") {
        return (synth(400, "Bad Request: Missing Host header"));
    }

    # 5. Protection DDoS basique : Rate-Limiting dynamique (vmod_vsthrottle)
    # Clé par IP client (permet aussi de distinguer les endpoints sensibles)
    set req.http.X-Client-Key = client.ip;

    # Règle stricte pour les recherches et requêtes d'écriture : 10 req / 10s (blocage 15s)
    if (req.url ~ "^/api/v1/search" || req.method == "POST" || req.method == "PUT" || req.method == "DELETE") {
        if (vsthrottle.is_denied("strict:" + req.http.X-Client-Key, 10, 10s, 15s)) {
            return (synth(429, "Too Many Requests: Strict rate limit exceeded"));
        }
    }

    # Règle globale par IP : 30 req / 10s (blocage 15s)
    if (vsthrottle.is_denied("global:" + req.http.X-Client-Key, 30, 10s, 15s)) {
        return (synth(429, "Too Many Requests: Global rate limit exceeded"));
    }

    # Nettoyage de l'en-tête interne avant transmission au WAF
    unset req.http.X-Client-Key;

    # 6. Politique de cache : ne cacher que GET/HEAD sur les endpoints publics non dynamiques
    if (req.method != "GET" && req.method != "HEAD") {
        return (pass);
    }

    if (req.url ~ "^/api/v1/(info|search)" || req.url ~ "^/metrics") {
        return (pass);
    }

    return (hash);
}

sub vcl_backend_response {
    # Ne jamais mettre en cache les erreurs ou réponses privées/no-store
    if (beresp.status >= 400 || beresp.http.Cache-Control ~ "(?i)(no-cache|no-store|private)") {
        set beresp.uncacheable = true;
        set beresp.ttl = 0s;
        return (deliver);
    }

    # Durée de grâce (grace mode) pour la résilience en cas de panne temporaire du backend
    set beresp.grace = 2m;
    return (deliver);
}

sub vcl_deliver {
    # En-têtes de diagnostic pour la démonstration (HIT / MISS)
    if (obj.hits > 0) {
        set resp.http.X-Cache = "HIT";
        set resp.http.X-Cache-Hits = obj.hits;
    } else {
        set resp.http.X-Cache = "MISS";
    }
    set resp.http.X-Perimeter-Proxy = "varnish-perimeter";

    # Durcissement des en-têtes HTTP de réponse
    set resp.http.X-Content-Type-Options = "nosniff";
    set resp.http.X-Frame-Options = "DENY";
    set resp.http.Referrer-Policy = "strict-origin-when-cross-origin";
    set resp.http.Permissions-Policy = "geolocation=(), microphone=(), camera=()";

    # Masquer les informations techniques internes
    unset resp.http.Server;
    unset resp.http.Via;
    unset resp.http.X-Powered-By;
    unset resp.http.X-Varnish;

    return (deliver);
}

sub vcl_synth {
    set resp.http.Content-Type = "application/json; charset=utf-8";
    set resp.http.X-Perimeter-Proxy = "varnish-perimeter";

    if (resp.status == 429) {
        set resp.http.Retry-After = "15";
    }

    synthetic({"{ "error": ""} + resp.reason + {"", "status": "} + resp.status + {", "source": "varnish-perimeter" }"});
    return (deliver);
}
