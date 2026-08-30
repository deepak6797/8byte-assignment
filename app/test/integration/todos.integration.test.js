// Integration test: exercises the real Postgres wire protocol.
// CI spins up a postgres service container (see .github/workflows/ci.yml);
// locally run: docker run -e POSTGRES_PASSWORD=postgres -p 5432:5432 -d postgres:16
const request = require('supertest');
const { init, pool } = require('../../src/db');

let app;

beforeAll(async () => {
  await init();
  app = require('../../src/index');
});

afterAll(async () => {
  await pool.query('DROP TABLE IF EXISTS todos');
  await pool.end();
});

describe('todo-api integration tests (real database)', () => {
  test('GET /health/ready reports the database is reachable', async () => {
    const res = await request(app).get('/health/ready');
    expect(res.status).toBe(200);
  });

  test('create and fetch a todo round-trips through postgres', async () => {
    const created = await request(app).post('/api/todos').send({ title: 'integration todo' });
    expect(created.status).toBe(201);

    const list = await request(app).get('/api/todos');
    expect(list.status).toBe(200);
    expect(list.body.some((t) => t.title === 'integration todo')).toBe(true);
  });

  test('marking a todo done persists', async () => {
    const created = await request(app).post('/api/todos').send({ title: 'to complete' });
    const patched = await request(app).patch(`/api/todos/${created.body.id}/done`);
    expect(patched.status).toBe(200);
    expect(patched.body.done).toBe(true);
  });
});
