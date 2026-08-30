const request = require('supertest');

jest.mock('../../src/db', () => {
  const todos = [{ id: 1, title: 'seed', done: false, created_at: new Date().toISOString() }];
  return {
    init: jest.fn().mockResolvedValue(),
    pool: {
      query: jest.fn(async (sql, params) => {
        if (sql.startsWith('SELECT 1')) return { rows: [{ '?column?': 1 }] };
        if (sql.startsWith('SELECT * FROM todos')) return { rows: todos };
        if (sql.startsWith('INSERT')) {
          const todo = { id: todos.length + 1, title: params[0], done: false, created_at: new Date().toISOString() };
          todos.push(todo);
          return { rows: [todo] };
        }
        if (sql.startsWith('UPDATE')) {
          const todo = todos.find((t) => t.id === Number(params[0]));
          if (!todo) return { rows: [] };
          todo.done = true;
          return { rows: [todo] };
        }
        return { rows: [] };
      }),
    },
  };
});

const app = require('../../src/index');

describe('todo-api unit tests', () => {
  test('GET /health/live returns ok', async () => {
    const res = await request(app).get('/health/live');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
  });

  test('GET /api/todos returns seeded todo', async () => {
    const res = await request(app).get('/api/todos');
    expect(res.status).toBe(200);
    expect(Array.isArray(res.body)).toBe(true);
    expect(res.body[0].title).toBe('seed');
  });

  test('POST /api/todos requires a title', async () => {
    const res = await request(app).post('/api/todos').send({});
    expect(res.status).toBe(400);
  });

  test('POST /api/todos creates a todo', async () => {
    const res = await request(app).post('/api/todos').send({ title: 'write tests' });
    expect(res.status).toBe(201);
    expect(res.body.title).toBe('write tests');
  });

  test('PATCH /api/todos/:id/done marks todo complete', async () => {
    const res = await request(app).patch('/api/todos/1/done');
    expect(res.status).toBe(200);
    expect(res.body.done).toBe(true);
  });

  test('GET /metrics exposes prometheus metrics', async () => {
    const res = await request(app).get('/metrics');
    expect(res.status).toBe(200);
    expect(res.text).toContain('http_requests_total');
  });
});
