const express = require('express');
const client = require('prom-client');
const todosRouter = require('./routes/todos');
const { init } = require('./db');

const app = express();
const port = process.env.PORT || 3000;

// --- structured access logging (stdout -> picked up by awslogs/Fluent Bit) ---
app.use(express.json());
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    const log = {
      type: 'access',
      timestamp: new Date().toISOString(),
      method: req.method,
      path: req.originalUrl,
      status: res.statusCode,
      duration_ms: Date.now() - start,
    };
    console.log(JSON.stringify(log));
  });
  next();
});

// --- Prometheus application metrics ---
client.collectDefaultMetrics();
const httpRequestDuration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'Duration of HTTP requests in seconds',
  labelNames: ['method', 'route', 'status'],
  buckets: [0.01, 0.05, 0.1, 0.3, 0.5, 1, 2, 5],
});
const httpRequestsTotal = new client.Counter({
  name: 'http_requests_total',
  help: 'Total number of HTTP requests',
  labelNames: ['method', 'route', 'status'],
});
app.use((req, res, next) => {
  const end = httpRequestDuration.startTimer();
  res.on('finish', () => {
    const route = req.route ? req.route.path : req.path;
    const labels = { method: req.method, route, status: res.statusCode };
    end(labels);
    httpRequestsTotal.inc(labels);
  });
  next();
});

app.get('/metrics', async (req, res) => {
  res.set('Content-Type', client.register.contentType);
  res.end(await client.register.metrics());
});

// health checks used by the ALB target group and ECS
app.get('/health/live', (req, res) => res.json({ status: 'ok' }));
app.get('/health/ready', async (req, res) => {
  try {
    const { pool } = require('./db');
    await pool.query('SELECT 1');
    res.json({ status: 'ok' });
  } catch (err) {
    res.status(503).json({ status: 'unavailable', error: err.message });
  }
});

app.use('/api/todos', todosRouter);

// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  console.error(JSON.stringify({ type: 'error', message: err.message, stack: err.stack }));
  res.status(500).json({ error: 'internal server error' });
});

if (require.main === module) {
  init()
    .then(() => {
      app.listen(port, () => console.log(`todo-api listening on ${port}`));
    })
    .catch((err) => {
      console.error('failed to initialize database', err);
      process.exit(1);
    });
}

module.exports = app;
