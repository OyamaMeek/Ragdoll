import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { mkdir, mkdtemp, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import {
  cancelPendingCodexLogin,
  checkAutomaticAttempt,
  codexAccounts,
  extractChatGPTAuth,
  parseUsageApiResponse,
} from '../src/codex-accounts.ts';

function makeJwt(payload: Record<string, unknown>): string {
  const header = Buffer.from(JSON.stringify({ alg: 'none', typ: 'JWT' })).toString('base64url');
  const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
  return `${header}.${body}.sig`;
}

function makeAuthJson(params: {
  email: string;
  accountId: string;
  planType?: string;
  accessExp?: number;
  refreshToken?: string;
  lastRefresh?: string;
  accessTag?: string;
}) {
  const now = Math.floor(Date.now() / 1000);
  const accessToken = makeJwt({
    exp: params.accessExp ?? now + 3600,
    tag: params.accessTag ?? 'initial',
    'https://api.openai.com/auth': { chatgpt_account_id: params.accountId },
  });
  const idToken = makeJwt({
    email: params.email,
    aud: 'app_EMoamEEZ73f0CkXaXp7hrann',
    exp: now + 3600,
    'https://api.openai.com/auth': {
      chatgpt_account_id: params.accountId,
      chatgpt_plan_type: params.planType ?? 'plus',
    },
  });
  return {
    OPENAI_API_KEY: null,
    auth_mode: 'chatgpt',
    last_refresh: params.lastRefresh ?? new Date(now * 1000).toISOString(),
    tokens: {
      access_token: accessToken,
      id_token: idToken,
      refresh_token: params.refreshToken ?? 'rt-initial',
      account_id: params.accountId,
    },
  };
}

async function makeTempEnv(t: { after: (fn: () => Promise<void> | void) => void }) {
  const base = join(import.meta.dirname, '../../.cache');
  await mkdir(base, { recursive: true });
  const root = await mkdtemp(join(base, 'codex-accounts-'));
  const dataDir = join(root, 'data');
  const codexHome = join(root, 'codex');
  await mkdir(dataDir, { recursive: true });
  await mkdir(codexHome, { recursive: true });
  t.after(async () => {
    cancelPendingCodexLogin();
    await rm(root, { recursive: true, force: true });
  });
  return { root, dataDir, codexHome };
}

async function startMockServers(
  t: { after: (fn: () => Promise<void> | void) => void },
  handlers: {
    onToken?: (body: URLSearchParams) => { status?: number; json: Record<string, unknown> };
    onUsage?: (authHeader: string, accountHeader: string) => { status?: number; json: Record<string, unknown> };
    onResponses?: (authHeader: string, accountHeader: string) => { status?: number; body: string };
  },
) {
  const server = createServer((req, res) => {
    const chunks: Buffer[] = [];
    req.on('data', chunk => chunks.push(chunk));
    req.on('end', () => {
      const url = new URL(req.url ?? '/', 'http://127.0.0.1');
      if (req.method === 'POST' && url.pathname === '/oauth/token' && handlers.onToken) {
        const result = handlers.onToken(new URLSearchParams(Buffer.concat(chunks).toString('utf8')));
        const payload = JSON.stringify(result.json);
        res.writeHead(result.status ?? 200, { 'Content-Type': 'application/json' });
        res.end(payload);
        return;
      }
      if (req.method === 'GET' && url.pathname === '/backend-api/wham/usage' && handlers.onUsage) {
        const result = handlers.onUsage(String(req.headers.authorization ?? ''), String(req.headers['chatgpt-account-id'] ?? ''));
        const payload = JSON.stringify(result.json);
        res.writeHead(result.status ?? 200, { 'Content-Type': 'application/json' });
        res.end(payload);
        return;
      }
      if (req.method === 'POST' && url.pathname === '/backend-api/codex/responses' && handlers.onResponses) {
        const result = handlers.onResponses(String(req.headers.authorization ?? ''), String(req.headers['chatgpt-account-id'] ?? ''));
        res.writeHead(result.status ?? 200, { 'Content-Type': 'text/event-stream' });
        res.end(result.body);
        return;
      }
      res.writeHead(404);
      res.end('not found');
    });
  });
  await new Promise<void>(resolve => server.listen(0, '127.0.0.1', resolve));
  const port = (server.address() as AddressInfo).port;
  t.after(() => new Promise<void>(resolve => server.close(() => resolve())));
  return `http://127.0.0.1:${port}`;
}

test('automatic Codex activation rechecks persisted consent and rejects canceled or stale attempts', async t => {
  const { dataDir } = await makeTempEnv(t);
  const path = join(dataDir, 'codex-auto-activation.json');
  const persist = (enabled: boolean, attemptID: string) => writeFile(path, JSON.stringify({ a: { enabled, attemptID } }));
  await persist(true, 'current');
  await checkAutomaticAttempt(dataDir, 'a', 'current');
  await assert.rejects(checkAutomaticAttempt(dataDir, 'a', 'old'), /关闭|失效/);
  await persist(false, 'current');
  await assert.rejects(checkAutomaticAttempt(dataDir, 'a', 'current'), /关闭|失效/);
  await writeFile(path, 'broken');
  await assert.rejects(checkAutomaticAttempt(dataDir, 'a', 'current'), /状态/);
});

test('usage parser validates official wham/usage payloads and auth extraction validates identities', () => {
  const parsed = parseUsageApiResponse({
    plan_type: 'plus',
    rate_limit: {
      primary_window: { used_percent: 12, limit_window_seconds: 18000, reset_at: 2000000000 },
      secondary_window: { used_percent: 45, limit_window_seconds: 604800, reset_at: 2000500000 },
    },
  }, 1700000000);
  assert.equal(parsed.planType, 'plus');
  assert.equal(parsed.usage.fetchedAt, 1700000000);
  assert.equal(parsed.usage.fiveHour?.usedPercent, 12);
  assert.equal(parsed.usage.oneWeek?.usedPercent, 45);
  assert.throws(() => parseUsageApiResponse({ rate_limit: { primary_window: { used_percent: -1, limit_window_seconds: 18000, reset_at: 200 } } }), /额度/);
  assert.throws(() => extractChatGPTAuth({ auth_mode: 'api_key', tokens: {} }), /ChatGPT/);
});

test('list discovers current CODEX_HOME auth, absorbs rotated refresh tokens, and excludes credentials', async t => {
  const { dataDir, codexHome } = await makeTempEnv(t);
  const firstAuth = makeAuthJson({
    email: 'alpha@example.com',
    accountId: 'acct-alpha',
    refreshToken: 'PRIVATE_REFRESH_1',
    lastRefresh: '2026-12-01T10:00:00Z',
  });
  await writeFile(join(codexHome, 'auth.json'), JSON.stringify(firstAuth));

  const first = await codexAccounts('list', '', undefined, { dataDir, codexHome });
  assert.equal(first.accounts.length, 1);
  assert.equal(first.accounts[0].email, 'alpha@example.com');
  assert.equal(first.accounts[0].isCurrent, true);
  assert.equal(JSON.stringify(first).includes('PRIVATE_REFRESH_1'), false);
  assert.equal(JSON.stringify(first).includes('access_token'), false);
  const mode = (await stat(join(dataDir, 'codex-accounts.json'))).mode & 0o777;
  assert.equal(mode, 0o600);

  const rotatedAuth = makeAuthJson({
    email: 'alpha@example.com',
    accountId: 'acct-alpha',
    refreshToken: 'PRIVATE_REFRESH_2',
    lastRefresh: '2026-12-02T10:00:00Z',
    accessTag: 'rotated',
  });
  await writeFile(join(codexHome, 'auth.json'), JSON.stringify(rotatedAuth));
  const second = await codexAccounts('list', '', undefined, { dataDir, codexHome });
  assert.equal(second.accounts.length, 1);
  assert.equal(second.accounts[0].id, first.accounts[0].id);
  const savedStore = JSON.parse(await readFile(join(dataDir, 'codex-accounts.json'), 'utf8'));
  assert.equal(savedStore.accounts[0].authJson.tokens.refresh_token, 'PRIVATE_REFRESH_2');
});

test('refresh retries once after OAuth token refresh on 401 and persists rotated tokens back to CODEX_HOME', async t => {
  const { dataDir, codexHome } = await makeTempEnv(t);
  const auth = makeAuthJson({
    email: 'refresh@example.com',
    accountId: 'acct-refresh',
    refreshToken: 'rt-old',
    accessTag: 'stale-access',
  });
  await writeFile(join(codexHome, 'auth.json'), JSON.stringify(auth));

  let refreshCalls = 0;
  let usageCalls = 0;
  const freshAuth = makeAuthJson({
    email: 'refresh@example.com',
    accountId: 'acct-refresh',
    planType: 'pro',
    refreshToken: 'rt-new',
    accessTag: 'fresh-access',
  });

  const origin = await startMockServers(t, {
    onToken(form) {
      refreshCalls++;
      assert.equal(form.get('grant_type'), 'refresh_token');
      assert.equal(form.get('refresh_token'), 'rt-old');
      return {
        json: {
          access_token: freshAuth.tokens.access_token,
          id_token: freshAuth.tokens.id_token,
          refresh_token: 'rt-new',
        },
      };
    },
    onUsage(authHeader, accountHeader) {
      usageCalls++;
      assert.equal(accountHeader, 'acct-refresh');
      if (authHeader === `Bearer ${auth.tokens.access_token}`) {
        return { status: 401, json: { error: 'token expired PRIVATE_ERR' } };
      }
      assert.equal(authHeader, `Bearer ${freshAuth.tokens.access_token}`);
      return {
        json: {
          plan_type: 'pro',
          rate_limit: {
            primary_window: { used_percent: 25, limit_window_seconds: 18000, reset_at: 2000000000 },
            secondary_window: { used_percent: 60, limit_window_seconds: 604800, reset_at: 2000500000 },
          },
        },
      };
    },
  });

  const refreshed = await codexAccounts('refresh', '', undefined, {
    dataDir,
    codexHome,
    oauthOrigin: origin,
    chatgptOrigin: origin,
  });
  assert.equal(refreshCalls, 1);
  assert.equal(usageCalls, 2);
  assert.equal(refreshed.accounts.length, 1);
  assert.equal(refreshed.accounts[0].planType, 'pro');
  assert.equal(refreshed.accounts[0].fiveHour?.usedPercent, 25);
  assert.equal(refreshed.accounts[0].oneWeek?.usedPercent, 60);
  assert.equal(refreshed.accounts[0].usageError, null);

  const liveAuth = JSON.parse(await readFile(join(codexHome, 'auth.json'), 'utf8'));
  assert.equal(liveAuth.tokens.refresh_token, 'rt-new');
  assert.equal(liveAuth.tokens.access_token, freshAuth.tokens.access_token);
  assert.equal((await stat(join(codexHome, 'auth.json'))).mode & 0o777, 0o600);
});

test('refresh sanitizes auth failures without mentioning Codex Tools or leaking tokens', async t => {
  const { dataDir, codexHome } = await makeTempEnv(t);
  const auth = makeAuthJson({
    email: 'expired@example.com',
    accountId: 'acct-expired',
    refreshToken: 'SECRET_RT_LEAK',
  });
  await writeFile(join(codexHome, 'auth.json'), JSON.stringify(auth));

  const origin = await startMockServers(t, {
    onToken() {
      return { status: 400, json: { error: 'invalid_grant', detail: 'SECRET_RT_LEAK' } };
    },
    onUsage() {
      return { status: 401, json: { error: 'unauthorized SECRET_RT_LEAK' } };
    },
  });

  const refreshed = await codexAccounts('refresh', '', undefined, {
    dataDir,
    codexHome,
    oauthOrigin: origin,
    chatgptOrigin: origin,
  });
  assert.equal(refreshed.accounts.length, 1);
  assert.ok(refreshed.accounts[0].usageError?.includes('重新登录'));
  assert.equal(refreshed.accounts[0].usageError?.includes('Codex Tools'), false);
  assert.equal(JSON.stringify(refreshed).includes('SECRET_RT_LEAK'), false);
});

test('PKCE OAuth login adds second account without switching current login, switches, warms up independently, and removes', async t => {
  const { dataDir, codexHome } = await makeTempEnv(t);
  const firstAuth = makeAuthJson({ email: 'first@example.com', accountId: 'acct-first', refreshToken: 'rt-first' });
  const secondAuth = makeAuthJson({ email: 'second@example.com', accountId: 'acct-second', refreshToken: 'rt-second' });
  await writeFile(join(codexHome, 'auth.json'), JSON.stringify(firstAuth));

  let warmupCalled = false;
  const origin = await startMockServers(t, {
    onToken(form) {
      assert.equal(form.get('grant_type'), 'authorization_code');
      assert.equal(form.get('code'), 'test-code-2');
      assert.ok(form.get('code_verifier'));
      return {
        json: {
          access_token: secondAuth.tokens.access_token,
          id_token: secondAuth.tokens.id_token,
          refresh_token: secondAuth.tokens.refresh_token,
        },
      };
    },
    onUsage(_authHeader, accountHeader) {
      if (accountHeader === 'acct-second') {
        const used = warmupCalled ? 5 : 0;
        return {
          json: {
            plan_type: 'plus',
            rate_limit: {
              primary_window: { used_percent: used, limit_window_seconds: 18000, reset_at: Math.floor(Date.now() / 1000) + 18000 },
              secondary_window: { used_percent: 10, limit_window_seconds: 604800, reset_at: Math.floor(Date.now() / 1000) + 604800 },
            },
          },
        };
      }
      return {
        json: {
          plan_type: 'plus',
          rate_limit: {
            primary_window: { used_percent: 30, limit_window_seconds: 18000, reset_at: Math.floor(Date.now() / 1000) + 18000 },
            secondary_window: { used_percent: 20, limit_window_seconds: 604800, reset_at: Math.floor(Date.now() / 1000) + 604800 },
          },
        },
      };
    },
    onResponses(_authHeader, accountHeader) {
      assert.equal(accountHeader, 'acct-second');
      warmupCalled = true;
      return {
        body: 'data: {"type":"response.completed","response":{"status":"completed"}}\n\n',
      };
    },
  });

  const opts = { dataDir, codexHome, oauthOrigin: origin, chatgptOrigin: origin, oauthPort: 0 };
  const started = await codexAccounts('startLogin', '', undefined, opts);
  assert.ok('authUrl' in started && typeof started.authUrl === 'string');
  const authUrl = new URL(started.authUrl);
  const redirectUri = authUrl.searchParams.get('redirect_uri')!;
  const state = authUrl.searchParams.get('state')!;
  assert.ok(redirectUri.startsWith('http://localhost:'));
  assert.equal(authUrl.searchParams.get('code_challenge_method'), 'S256');

  const waitPromise = codexAccounts('waitLogin', '', undefined, opts);
  const callbackRes = await fetch(`${redirectUri}?code=test-code-2&state=${encodeURIComponent(state)}`);
  assert.equal(callbackRes.status, 200);
  const loggedIn = await waitPromise;
  assert.equal('status' in loggedIn ? loggedIn.status : '', 'loggedIn');
  assert.equal(loggedIn.accounts.length, 2);

  const firstSummary = loggedIn.accounts.find(a => a.email === 'first@example.com')!;
  const secondSummary = loggedIn.accounts.find(a => a.email === 'second@example.com')!;
  assert.equal(firstSummary.isCurrent, true);
  assert.equal(secondSummary.isCurrent, false);
  assert.equal(secondSummary.fiveHour?.usedPercent, 0);

  // Independent warmup on second account must NOT switch CODEX_HOME/auth.json
  const warmed = await codexAccounts('warmup', secondSummary.id, undefined, opts);
  assert.equal('status' in warmed ? warmed.status : '', 'activated');
  assert.equal(warmupCalled, true);
  assert.equal(warmed.accounts.find(a => a.id === firstSummary.id)?.isCurrent, true);
  assert.equal(warmed.accounts.find(a => a.id === secondSummary.id)?.fiveHour?.usedPercent, 5);

  // Switch to second account
  const switched = await codexAccounts('switch', secondSummary.id, undefined, opts);
  assert.equal('status' in switched ? switched.status : '', 'switched');
  assert.equal(switched.accounts.find(a => a.id === secondSummary.id)?.isCurrent, true);
  assert.equal(switched.accounts.find(a => a.id === firstSummary.id)?.isCurrent, false);
  const activeDisk = JSON.parse(await readFile(join(codexHome, 'auth.json'), 'utf8'));
  assert.equal(activeDisk.tokens.account_id, 'acct-second');

  // Cannot remove current account, can remove non-current account
  await assert.rejects(codexAccounts('remove', secondSummary.id, undefined, opts), /当前/);
  const removed = await codexAccounts('remove', firstSummary.id, undefined, opts);
  assert.equal('status' in removed ? removed.status : '', 'removed');
  assert.equal(removed.accounts.length, 1);
  assert.equal(removed.accounts[0].id, secondSummary.id);
});

test('OAuth login supports concurrent cancellation and rejects mismatched relogin account', async t => {
  const { dataDir, codexHome } = await makeTempEnv(t);
  const firstAuth = makeAuthJson({ email: 'first@example.com', accountId: 'acct-first' });
  const otherAuth = makeAuthJson({ email: 'other@example.com', accountId: 'acct-other' });
  await writeFile(join(codexHome, 'auth.json'), JSON.stringify(firstAuth));

  const origin = await startMockServers(t, {
    onToken() {
      return {
        json: {
          access_token: otherAuth.tokens.access_token,
          id_token: otherAuth.tokens.id_token,
          refresh_token: otherAuth.tokens.refresh_token,
        },
      };
    },
  });

  const opts = { dataDir, codexHome, oauthOrigin: origin, chatgptOrigin: origin, oauthPort: 0 };
  const listed = await codexAccounts('list', '', undefined, opts);
  const firstId = listed.accounts[0].id;

  // Cancel while waitLogin is pending
  await codexAccounts('startLogin', '', undefined, opts);
  const waitCancelled = codexAccounts('waitLogin', '', undefined, opts);
  const cancelled = await codexAccounts('cancelLogin', '', undefined, opts);
  assert.equal('status' in cancelled ? cancelled.status : '', 'cancelled');
  const waitResult = await waitCancelled;
  assert.equal('status' in waitResult ? waitResult.status : '', 'cancelled');

  // Relogin with wrong account rejects
  const startedRelogin = await codexAccounts('startLogin', firstId, undefined, opts);
  const authUrl = new URL((startedRelogin as { authUrl: string }).authUrl);
  const redirectUri = authUrl.searchParams.get('redirect_uri')!;
  const state = authUrl.searchParams.get('state')!;
  const waitRelogin = assert.rejects(codexAccounts('waitLogin', '', undefined, opts), /不一致/);
  const cb = await fetch(`${redirectUri}?code=wrong-acct&state=${encodeURIComponent(state)}`);
  assert.equal(cb.status, 400);
  await waitRelogin;
});

test('Codex account actions reject unknown methods and missing IDs', async t => {
  const { dataDir, codexHome } = await makeTempEnv(t);
  await assert.rejects(codexAccounts('delete', '', undefined, { dataDir, codexHome }), /操作/);
  await assert.rejects(codexAccounts('warmup', '', undefined, { dataDir, codexHome }), /账号/);
  await assert.rejects(codexAccounts('switch', '', undefined, { dataDir, codexHome }), /账号/);
  await assert.rejects(codexAccounts('remove', '', undefined, { dataDir, codexHome }), /账号/);
});
