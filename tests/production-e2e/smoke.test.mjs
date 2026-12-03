import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtemp, readdir, rm, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { smoke } from './smoke.mjs';

const secret = 'synthetic-password-marker';
const cookie = 'synthetic-cookie-marker';

for (const [name, failures] of [['success', 0], ['retry', 1], ['failure', 2]]) {
  test(name, async () => {
    const root = await mkdtemp(join(tmpdir(), 'jobdeck-smoke-'));
    let logins = 0;
    const server = createServer(async (req, res) => {
      res.setHeader('content-type', 'text/html');
      if (req.method === 'POST') {
        let body = '';
        for await (const chunk of req) {
          body += chunk;
        }
        if (new URLSearchParams(body).get('password') !== secret) {
          res.writeHead(403).end();
          return;
        }
        logins++;
        res.setHeader('set-cookie', `session=${cookie}; HttpOnly; Path=/`);
        res.end('<a href="/logout">Logout</a>');
      } else if (req.url === '/jobs' && req.headers.cookie === `session=${cookie}`) {
        if (logins <= failures) {
          req.socket.destroy();
        } else {
          res.end('<h1>Jobs list</h1>');
        }
      } else {
        res.end('<form method="post"><label>Id:<input name="id"></label><label>Password:<input name="password" type="password"></label><button>Login</button></form>');
      }
    });
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    try {
      const uploads = [];
      const reports = [];
      const result = await smoke({
        origin: `http://127.0.0.1:${server.address().port}`, secret, traceRoot: root,
        upload: (attempt, zip) => uploads.push({ attempt, zip }),
        report: (attempt, outcome) => reports.push([attempt, outcome]),
      });
      assert.equal(result, failures < 2);
      assert.deepEqual(uploads.map(({ attempt }) => attempt), Array.from({ length: failures }, (_, i) => i + 1));
      assert.deepEqual(reports, failures === 0 ? [[1, 'passed']] : [[1, 'failed'], [2, failures === 1 ? 'passed' : 'failed']]);
      assert.deepEqual(await readdir(root), []);
      for (const { attempt, zip } of uploads) {
        const file = join(root, `${attempt}.zip`);
        await writeFile(file, zip);
        const extracted = execFileSync('unzip', ['-p', file], { encoding: 'utf8' });
        assert.equal(extracted.includes(cookie), true, 'Trace must be treated as credential-bearing');
      }
    } finally {
      server.closeAllConnections();
      await new Promise(resolve => server.close(resolve));
      await rm(root, { recursive: true, force: true });
    }
  });
}
