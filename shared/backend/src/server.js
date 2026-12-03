const express = require('express');
const fs = require('fs');
const os = require('os');
const path = require('path');
const client = require('prom-client');

const app = express();
const PORT = parseInt(process.env.PORT || '3000', 10);
const INSTANCE_ID = process.env.INSTANCE_ID || os.hostname();
const SERVICE_NAME = process.env.SERVICE_NAME || 'backend-api';

// Désactiver l'en-tête X-Powered-By par bonne pratique sécurité
app.disable('x-powered-by');
app.use(express.json({ limit: '100kb' }));

// --- Métriques Prometheus ---
const register = new client.Registry();
client.collectDefaultMetrics({ register, prefix: 'backend_' });

const httpRequestsTotal = new client.Counter({
  name: 'backend_http_requests_total',
  help: 'Nombre total de requêtes HTTP reçues par le backend',
  labelNames: ['method', 'route', 'status_code', 'instance'],
  registers: [register],
});

const httpRequestDuration = new client.Histogram({
  name: 'backend_http_request_duration_seconds',
  help: 'Durée des requêtes HTTP en secondes',
  labelNames: ['method', 'route', 'status_code', 'instance'],
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2],
  registers: [register],
});

// Middleware d'instrumentation & traçabilité
app.use((req, res, next) => {
  const start = process.hrtime.bigint();
  res.setHeader('X-Backend-Instance', INSTANCE_ID);

  res.on('finish', () => {
    const durationSec = Number(process.hrtime.bigint() - start) / 1e9;
    const route = req.route ? req.route.path : req.path;
    const labels = {
      method: req.method,
      route,
      status_code: String(res.statusCode),
      instance: INSTANCE_ID,
    };
    httpRequestsTotal.inc(labels);
    httpRequestDuration.observe(labels, durationSec);
  });

  next();
});

// Données en mémoire pour les démonstrations CRUD et cache
const items = [
  { id: 1, name: 'Varnish Cache', category: 'perimeter-security', status: 'active' },
  { id: 2, name: 'ModSecurity WAF', category: 'waf', status: 'active' },
  { id: 3, name: 'HAProxy Load Balancer', category: 'load-balancing', status: 'active' },
  { id: 4, name: 'Caddy TLS Server', category: 'tls-routing', status: 'active' },
  { id: 5, name: 'Prometheus & Grafana', category: 'observability', status: 'active' },
];
let nextId = items.length + 1;

// --- Endpoints Santé & Observabilité ---
app.get('/health', (_req, res) => {
  res.status(200).json({
    status: 'ok',
    service: SERVICE_NAME,
    instance: INSTANCE_ID,
    uptime_seconds: Math.round(process.uptime()),
    timestamp: new Date().toISOString(),
  });
});

app.get('/ready', (_req, res) => {
  res.status(200).json({ ready: true, instance: INSTANCE_ID });
});

app.get('/metrics', async (_req, res) => {
  res.setHeader('Content-Type', register.contentType);
  res.end(await register.metrics());
});

// --- Documentation OpenAPI ---
app.get('/openapi.yaml', (_req, res) => {
  const specPath = path.join(__dirname, '..', 'openapi.yaml');
  if (!fs.existsSync(specPath)) {
    return res.status(404).json({ error: 'OpenAPI specification not found' });
  }
  res.setHeader('Content-Type', 'application/yaml; charset=utf-8');
  return res.sendFile(specPath);
});

app.get('/docs', (_req, res) => {
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.send(`<!DOCTYPE html>
<html lang="fr">
<head>
  <meta charset="UTF-8" />
  <title>API Documentation — Projet Web Avancé</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 820px; margin: 2rem auto; padding: 0 1rem; color: #1e293b; }
    code { background: #f1f5f9; padding: 0.15rem 0.4rem; border-radius: 4px; }
    pre { background: #0f172a; color: #e2e8f0; padding: 1rem; border-radius: 8px; overflow-x: auto; }
    a { color: #2563eb; }
  </style>
</head>
<body>
  <h1>API Backend — Projet Web Avancé</h1>
  <p>Instance active : <code>${INSTANCE_ID}</code></p>
  <p>Contrat OpenAPI 3.0 : <a href="/openapi.yaml">/openapi.yaml</a></p>
  <h2>Endpoints disponibles</h2>
  <ul>
    <li><code>GET /health</code> — État de santé du conteneur</li>
    <li><code>GET /api/v1/info</code> — Détails de l'instance et des en-têtes proxy (X-Forwarded-*)</li>
    <li><code>GET /api/v1/items</code> — Liste des composants (cacheable par Varnish)</li>
    <li><code>GET /api/v1/items/:id</code> — Détail d'un composant</li>
    <li><code>POST /api/v1/items</code> — Création d'un composant</li>
    <li><code>GET /api/v1/search?q=...</code> — Recherche (endpoint de test WAF SQLi/XSS)</li>
    <li><code>GET /admin/status</code> — Route sensible protégée par ACL Varnish</li>
    <li><code>GET /metrics</code> — Métriques au format Prometheus</li>
  </ul>
</body>
</html>`);
});

// --- Routes Métier API v1 ---
app.get('/api/v1/info', (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  res.json({
    service: SERVICE_NAME,
    instance: INSTANCE_ID,
    hostname: os.hostname(),
    timestamp: new Date().toISOString(),
    request: {
      method: req.method,
      path: req.originalUrl,
      ip: req.ip,
      headers: {
        host: req.headers['host'] || null,
        'x-forwarded-for': req.headers['x-forwarded-for'] || null,
        'x-forwarded-proto': req.headers['x-forwarded-proto'] || null,
        'x-real-ip': req.headers['x-real-ip'] || null,
        'x-proxy-layer': req.headers['x-proxy-layer'] || null,
        'x-caddy-node': req.headers['x-caddy-node'] || null,
        'user-agent': req.headers['user-agent'] || null,
      },
    },
  });
});

app.get('/api/v1/items', (_req, res) => {
  // Explicitement cacheable pendant 60s pour démontrer Varnish HIT/MISS
  res.setHeader('Cache-Control', 'public, max-age=60');
  res.json({
    instance: INSTANCE_ID,
    count: items.length,
    generated_at: new Date().toISOString(),
    data: items,
  });
});

app.get('/api/v1/items/:id', (req, res) => {
  const id = Number(req.params.id);
  const item = items.find((entry) => entry.id === id);
  if (!item) {
    return res.status(404).json({ error: 'Item not found', id });
  }
  res.setHeader('Cache-Control', 'public, max-age=60');
  return res.json({ instance: INSTANCE_ID, data: item });
});

app.post('/api/v1/items', (req, res) => {
  const { name, category = 'general', status = 'active' } = req.body || {};
  if (!name || typeof name !== 'string' || name.trim().length < 2) {
    return res.status(400).json({ error: 'Field "name" is required (min 2 chars)' });
  }
  const newItem = { id: nextId++, name: name.trim(), category, status };
  items.push(newItem);
  res.setHeader('Cache-Control', 'no-store');
  return res.status(201).json({ instance: INSTANCE_ID, data: newItem });
});

app.get('/api/v1/search', (req, res) => {
  const q = String(req.query.q || '').trim().toLowerCase();
  const results = q
    ? items.filter(
        (item) =>
          item.name.toLowerCase().includes(q) ||
          item.category.toLowerCase().includes(q)
      )
    : items;

  res.setHeader('Cache-Control', 'no-store');
  res.json({
    instance: INSTANCE_ID,
    query: req.query.q || '',
    count: results.length,
    results,
  });
});

// --- Route sensible (destinée à être filtrée par les ACL Varnish) ---
app.get('/admin/status', (_req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  res.json({
    restricted: true,
    instance: INSTANCE_ID,
    memory_mb: Math.round(process.memoryUsage().rss / 1024 / 1024),
    uptime_seconds: Math.round(process.uptime()),
    total_items: items.length,
  });
});

// Gestion 404 JSON
app.use((req, res) => {
  res.status(404).json({
    error: 'Not Found',
    path: req.originalUrl,
    instance: INSTANCE_ID,
  });
});

if (require.main === module) {
  app.listen(PORT, '0.0.0.0', () => {
    console.log(`[${INSTANCE_ID}] ${SERVICE_NAME} listening on port ${PORT}`);
  });
}

module.exports = app;
