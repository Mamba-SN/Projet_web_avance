const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const app = require('../src/server');

let server;
let baseUrl;

test.before(async () => {
  server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  baseUrl = `http://127.0.0.1:${port}`;
});

test.after(async () => {
  await new Promise((resolve) => server.close(resolve));
});

test('GET /health returns 200 ok', async () => {
  const res = await fetch(`${baseUrl}/health`);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.status, 'ok');
  assert.ok(body.instance);
});

test('GET /api/v1/items returns cacheable items list', async () => {
  const res = await fetch(`${baseUrl}/api/v1/items`);
  assert.equal(res.status, 200);
  assert.match(res.headers.get('cache-control') || '', /max-age=60/);
  const body = await res.json();
  assert.ok(Array.isArray(body.data));
  assert.ok(body.count >= 5);
});

test('POST /api/v1/items creates a new item', async () => {
  const res = await fetch(`${baseUrl}/api/v1/items`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ name: 'Test Component', category: 'ci' }),
  });
  assert.equal(res.status, 201);
  const body = await res.json();
  assert.equal(body.data.name, 'Test Component');
});

test('GET /api/v1/search filters items by query', async () => {
  const res = await fetch(`${baseUrl}/api/v1/search?q=varnish`);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.ok(body.count >= 1);
});

test('GET /metrics exposes Prometheus metrics', async () => {
  const res = await fetch(`${baseUrl}/metrics`);
  assert.equal(res.status, 200);
  const text = await res.text();
  assert.match(text, /backend_http_requests_total/);
});
