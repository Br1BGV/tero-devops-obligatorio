const { spawn } = require('node:child_process');
const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

function waitForHealth(port) {
  const started = Date.now();
  return new Promise((resolve, reject) => {
    const attempt = () => {
      const req = http.get({ hostname: '127.0.0.1', port, path: '/health' }, (res) => {
        let body = '';
        res.on('data', (chunk) => { body += chunk; });
        res.on('end', () => resolve(body));
      });
      req.on('error', () => {
        if (Date.now() - started > 5000) reject(new Error('health no respondió'));
        else setTimeout(attempt, 100);
      });
    };
    attempt();
  });
}

test('GET /health responde OK', async () => {
  const port = 18081;
  const child = spawn(process.execPath, ['dist/app.js'], {
    env: {
      ...process.env,
      PORT: String(port),
      ADMIN_JWT_SECRET: 'test-secret',
      ADMIN_USERNAME: 'admin',
      ADMIN_PASSWORD: 'admin',
      DB_PASSWORD: 'test-secret',
    },
    stdio: 'inherit',
  });
  try {
    const body = await waitForHealth(port);
    assert.equal(body, 'OK');
  } finally {
    child.kill('SIGTERM');
  }
});
