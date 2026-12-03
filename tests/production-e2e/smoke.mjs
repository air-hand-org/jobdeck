import { mkdir, mkdtemp, readFile, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { chromium } from 'playwright';

export async function smoke({ origin, secret, traceRoot, upload, report }) {
  for (let attempt = 1; attempt <= 2; attempt++) {
    let browser;
    let context;
    let tracing = false;
    let passed = false;
    try {
      browser = await chromium.launch();
      context = await browser.newContext({ serviceWorkers: 'block' });
      await context.route('**/*', route => new URL(route.request().url()).origin === origin
        ? route.continue() : route.abort());
      await context.tracing.start({ screenshots: false, snapshots: true, sources: false });
      tracing = true;
      const page = await context.newPage();
      page.setDefaultTimeout(15000);
      await page.goto(`${origin}/account/login`);
      if (new URL(page.url()).origin !== origin) {
        throw new Error('Unexpected login origin');
      }
      await page.getByLabel('Id:', { exact: true }).fill('test-user');
      await page.getByLabel('Password:', { exact: true }).fill(secret);
      await page.getByRole('button', { name: 'Login', exact: true }).click();
      await page.getByRole('link', { name: 'Logout', exact: true }).waitFor();
      await page.goto(`${origin}/jobs`);
      await page.getByRole('heading', { name: 'Jobs list', exact: true }).waitFor();
      passed = true;
    } catch {
      // Playwright errors can contain URLs, DOM excerpts, or credential values.
    } finally {
      try {
        if (tracing && passed) {
          await context.tracing.stop();
        } else if (tracing) {
          await mkdir(traceRoot, { recursive: true, mode: 0o700 });
          const dir = await mkdtemp(join(traceRoot, 'attempt-'));
          try {
            const path = join(dir, 'trace.zip');
            await context.tracing.stop({ path });
            await upload(attempt, await readFile(path));
          } finally {
            await rm(dir, { recursive: true, force: true });
          }
        }
      } catch {
        report(attempt, 'trace unavailable');
        passed = false;
      } finally {
        try {
          await browser?.close();
        } catch {
          passed = false;
        }
      }
    }
    report(attempt, passed ? 'passed' : 'failed');
    if (passed) {
      return true;
    }
  }
  return false;
}
