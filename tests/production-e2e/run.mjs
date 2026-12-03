import { randomUUID } from 'node:crypto';
import { join } from 'node:path';
import { smoke } from './smoke.mjs';

try {
  const { ACCESS_TOKEN, PROJECT_ID, UI_ORIGIN, TRACE_BUCKET, RUNNER_TEMP, GITHUB_RUN_ID, GITHUB_RUN_ATTEMPT } = process.env;
  delete process.env.ACCESS_TOKEN;
  if (!ACCESS_TOKEN || !PROJECT_ID || !TRACE_BUCKET || !RUNNER_TEMP || new URL(UI_ORIGIN).origin !== UI_ORIGIN || !UI_ORIGIN.startsWith('https://')) {
    throw new Error('Missing configuration');
  }
  const authorization = `Bearer ${ACCESS_TOKEN}`;
  const response = await fetch(`https://secretmanager.googleapis.com/v1/projects/${encodeURIComponent(PROJECT_ID)}/secrets/test-user-client-secret/versions/1:access`, {
    headers: { authorization }, redirect: 'error', signal: AbortSignal.timeout(30000),
  });
  if (!response.ok) {
    throw new Error('Secret unavailable');
  }
  const secret = Buffer.from((await response.json()).payload.data, 'base64').toString('utf8');
  if (!secret) {
    throw new Error('Empty credential');
  }
  const passed = await smoke({
    origin: UI_ORIGIN, secret, traceRoot: join(RUNNER_TEMP, 'production-e2e'),
    report: (attempt, outcome) => console.log(`Authenticated jobs list: attempt ${attempt}: ${outcome}`),
    upload: async (attempt, body) => {
      const name = `${GITHUB_RUN_ID}/${GITHUB_RUN_ATTEMPT}/${attempt}-${randomUUID()}.zip`;
      const query = new URLSearchParams({ uploadType: 'media', name, ifGenerationMatch: '0' });
      const result = await fetch(`https://storage.googleapis.com/upload/storage/v1/b/${encodeURIComponent(TRACE_BUCKET)}/o?${query}`, {
        method: 'POST', headers: { authorization, 'content-type': 'application/zip' }, body,
        redirect: 'error', signal: AbortSignal.timeout(30000),
      });
      await result.body?.cancel();
      if (!result.ok) {
        throw new Error('Trace upload failed');
      }
    },
  });
  process.exitCode = passed ? 0 : 1;
} catch {
  console.error('Authenticated jobs list: setup failed');
  process.exitCode = 1;
}
