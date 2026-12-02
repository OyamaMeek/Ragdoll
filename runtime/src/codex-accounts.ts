import { execFile } from 'node:child_process';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { chmod, mkdir, open, readFile, realpath, rename, unlink } from 'node:fs/promises';
import { createServer } from 'node:http';
import type { IncomingMessage, Server, ServerResponse } from 'node:http';
import type { AddressInfo } from 'node:net';
import { homedir } from 'node:os';
import { basename, dirname, isAbsolute, join } from 'node:path';
import { promisify } from 'node:util';
import { object, string } from './types.ts';
import { warmupCodexAuth } from './codex-warmup.ts';
import { readScheduledMessage, queueDesktopMessage } from './codex-desktop.ts';

const execute = promisify(execFile);

const DEFAULT_OAUTH_ORIGIN = 'https://auth.openai.com';
const DEFAULT_CHATGPT_ORIGIN = 'https://chatgpt.com';
const DEFAULT_OAUTH_CLIENT_ID = 'app_EMoamEEZ73f0CkXaXp7hrann';
const DEFAULT_OAUTH_SCOPE = 'openid profile email offline_access api.connectors.read api.connectors.invoke';
const DEFAULT_OAUTH_ORIGINATOR = 'codex_cli_rs';
const DEFAULT_OAUTH_PORT = 1455;
const DEFAULT_LOGIN_TIMEOUT_MS = 300_000;
const RESPONSE_LIMIT = 1024 * 1024;
const ACCESS_TOKEN_REFRESH_LEAD_SECS = 60;
const REFRESH_CONCURRENCY = 4;

const AUTH_EXPIRED_MESSAGE = '登录已失效，请点击“重新登录”刷新授权。';
const USAGE_NETWORK_MESSAGE = '额度读取失败，请检查网络后刷新重试。';

export interface QuotaWindow {
  usedPercent: number;
  resetAt: number | null;
}

export interface CodexAccountUsage {
  fetchedAt: number;
  fiveHour: QuotaWindow | null;
  oneWeek: QuotaWindow | null;
}

export interface CodexAccountSummary {
  id: string;
  label: string;
  email: string;
  planType: string;
  isCurrent: boolean;
  fiveHour: QuotaWindow | null;
  oneWeek: QuotaWindow | null;
  fetchedAt: number | null;
  usageError: string | null;
}

interface StoredCodexAccount {
  id: string;
  label: string;
  principalId: string;
  email: string;
  accountId: string;
  planType: string;
  authJson: Record<string, unknown>;
  usage: CodexAccountUsage | null;
  usageError: string | null;
  addedAt: number;
  updatedAt: number;
}

interface AccountsStoreFile {
  version: 1;
  accounts: StoredCodexAccount[];
}

export interface CodexAccountsOptions {
  dataDir?: string;
  codexHome?: string;
  oauthOrigin?: string;
  chatgptOrigin?: string;
  oauthPort?: number;
  loginTimeoutMs?: number;
}

interface ExtractedAuth {
  id: string;
  principalId: string;
  accountId: string;
  email: string;
  label: string;
  planType: string;
  accessToken: string;
  idToken: string;
  refreshToken: string;
  lastRefreshSec: number | null;
}

interface PendingLogin {
  state: string;
  codeVerifier: string;
  redirectUri: string;
  reloginId: string;
  dataDir: string;
  codexHome: string;
  oauthOrigin: string;
  chatgptOrigin: string;
  servers: Server[];
  timer: NodeJS.Timeout;
  processing: boolean;
  settled: boolean;
  promise: Promise<{ status: 'loggedIn' | 'cancelled'; accountId?: string }>;
  resolve: (value: { status: 'loggedIn' | 'cancelled'; accountId?: string }) => void;
  reject: (error: Error) => void;
}

class AuthExpiredError extends Error {
  constructor(message = AUTH_EXPIRED_MESSAGE) {
    super(message);
    this.name = 'AuthExpiredError';
  }
}

class UsageRequestError extends Error {
  constructor(message = USAGE_NETWORK_MESSAGE) {
    super(message);
    this.name = 'UsageRequestError';
  }
}

let busy = false;
let pendingLogin: PendingLogin | null = null;

function resolveDataDir(options?: CodexAccountsOptions): string {
  const dir = options?.dataDir;
  if (dir) {
    if (!isAbsolute(dir)) throw new Error('Ragdoll 账号数据目录必须为绝对路径');
    return dir;
  }
  return join(homedir(), 'Library/Application Support/Ragdoll');
}

function resolveCodexHome(options?: CodexAccountsOptions): string {
  const home = options?.codexHome || process.env.CODEX_HOME || join(homedir(), '.codex');
  if (!isAbsolute(home)) throw new Error('Codex 数据目录必须为绝对路径');
  return home;
}

function storePath(dataDir: string): string {
  return join(dataDir, 'codex-accounts.json');
}

function codexAuthPath(codexHome: string): string {
  return join(codexHome, 'auth.json');
}

function decodeJwtPayload(token: string): Record<string, unknown> | null {
  const parts = token.split('.');
  if (parts.length < 2 || !parts[1]) return null;
  try {
    const parsed = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
    return parsed && typeof parsed === 'object' && !Array.isArray(parsed) ? parsed as Record<string, unknown> : null;
  } catch {
    return null;
  }
}

function parseTimestampSeconds(value: unknown): number | null {
  if (typeof value === 'number' && Number.isFinite(value) && value >= 0) {
    return value >= 1_000_000_000_000 ? Math.floor(value / 1000) : Math.floor(value);
  }
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (!trimmed) return null;
    if (/^\d+$/.test(trimmed)) {
      const num = Number(trimmed);
      if (Number.isFinite(num) && num >= 0) {
        return num >= 1_000_000_000_000 ? Math.floor(num / 1000) : Math.floor(num);
      }
    }
    const ms = Date.parse(trimmed);
    if (Number.isFinite(ms) && ms >= 0) return Math.floor(ms / 1000);
  }
  return null;
}

function normalizeLastRefresh(value: unknown): string | undefined {
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (!trimmed) return undefined;
    if (!/^\d+$/.test(trimmed) && Number.isFinite(Date.parse(trimmed))) return trimmed;
  }
  const secs = parseTimestampSeconds(value);
  return secs != null ? new Date(secs * 1000).toISOString() : undefined;
}

function stableAccountId(principalId: string, accountId: string): string {
  return createHash('sha256').update(`${principalId.trim()}|${accountId.trim()}`).digest('hex').slice(0, 24);
}

export function extractChatGPTAuth(auth: unknown): ExtractedAuth {
  const root = object(auth);
  const mode = string(root.auth_mode).trim().toLowerCase();
  if (mode && mode !== 'chatgpt' && mode !== 'chatgpt_auth_tokens') {
    throw new Error('当前登录不是 ChatGPT 账号，不支持多账号额度管理');
  }
  const tokens = object(root.tokens);
  const accessToken = string(tokens.access_token).trim();
  const idToken = string(tokens.id_token).trim();
  if (!accessToken || !idToken || /\s/.test(accessToken) || /\s/.test(idToken)) {
    throw new Error('缺少有效的 ChatGPT 登录凭据');
  }
  const claims = decodeJwtPayload(idToken);
  const authClaims = object(claims?.['https://api.openai.com/auth']);
  const email = string(claims?.email).trim();
  const accountId = string(tokens.account_id).trim() || string(authClaims.chatgpt_account_id).trim();
  if (!accountId || /\s/.test(accountId)) {
    throw new Error('无法从登录凭据中识别 ChatGPT 账号 ID');
  }
  const planType = string(authClaims.chatgpt_plan_type).trim();
  const principalId =
    (email ? email.toLowerCase() : '') ||
    string(authClaims.chatgpt_user_id).trim() ||
    string(authClaims.user_id).trim() ||
    string(claims?.sub).trim() ||
    accountId;
  const refreshToken = string(tokens.refresh_token).trim();
  return {
    id: stableAccountId(principalId, accountId),
    principalId,
    accountId,
    email,
    label: email || accountId,
    planType,
    accessToken,
    idToken,
    refreshToken,
    lastRefreshSec: parseTimestampSeconds(root.last_refresh),
  };
}

function normalizeAuthJson(auth: unknown, extracted?: ExtractedAuth): Record<string, unknown> {
  const root = object(auth);
  const info = extracted ?? extractChatGPTAuth(root);
  const tokens = { ...object(root.tokens) };
  tokens.access_token = info.accessToken;
  tokens.id_token = info.idToken;
  tokens.account_id = info.accountId;
  if (info.refreshToken) tokens.refresh_token = info.refreshToken;
  const normalized: Record<string, unknown> = {
    ...root,
    OPENAI_API_KEY: root.OPENAI_API_KEY ?? null,
    auth_mode: 'chatgpt',
    tokens,
  };
  const lastRefresh = normalizeLastRefresh(root.last_refresh);
  if (lastRefresh) normalized.last_refresh = lastRefresh;
  else delete normalized.last_refresh;
  return normalized;
}

function jwtExpiration(token: string): number | null {
  const payload = decodeJwtPayload(token);
  const exp = payload?.exp;
  return typeof exp === 'number' && Number.isFinite(exp) ? exp : null;
}

function accessTokenNeedsRefresh(auth: Record<string, unknown>, nowSec = Date.now() / 1000): boolean {
  const accessToken = string(object(auth.tokens).access_token);
  const exp = accessToken ? jwtExpiration(accessToken) : null;
  return exp != null && exp <= nowSec + ACCESS_TOKEN_REFRESH_LEAD_SECS;
}

function hasNewerAuthSnapshot(candidate: Record<string, unknown>, reference: Record<string, unknown>): boolean {
  const candTokens = object(candidate.tokens);
  const refTokens = object(reference.tokens);
  const candAccess = string(candTokens.access_token);
  const refAccess = string(refTokens.access_token);
  const candRefresh = string(candTokens.refresh_token);
  const refRefresh = string(refTokens.refresh_token);
  if (candAccess === refAccess && candRefresh === refRefresh) return false;
  const candSec = parseTimestampSeconds(candidate.last_refresh);
  const refSec = parseTimestampSeconds(reference.last_refresh);
  if (candSec != null && refSec != null) {
    if (candSec > refSec) return true;
    if (candSec === refSec && candRefresh && candRefresh !== refRefresh) return true;
    return false;
  }
  if (candSec != null && refSec == null) return true;
  const candExp = candAccess ? jwtExpiration(candAccess) : null;
  const refExp = refAccess ? jwtExpiration(refAccess) : null;
  return candExp != null && refExp != null && candExp > refExp;
}

function extractClientId(idToken: string): string {
  const claims = decodeJwtPayload(idToken);
  const aud = claims?.aud;
  if (typeof aud === 'string' && aud.trim()) return aud.trim();
  if (Array.isArray(aud)) {
    const first = aud.find(item => typeof item === 'string' && item.trim());
    if (typeof first === 'string') return first.trim();
  }
  return DEFAULT_OAUTH_CLIENT_ID;
}

async function writePrivateJsonAtomically(filePath: string, payload: unknown): Promise<void> {
  const dir = dirname(filePath);
  await mkdir(dir, { recursive: true, mode: 0o700 });
  const tempPath = join(dir, `.${basename(filePath)}.tmp-${randomUUID()}`);
  try {
    const handle = await open(tempPath, 'wx', 0o600);
    try {
      await handle.writeFile(JSON.stringify(payload, null, 2) + '\n', 'utf8');
      await handle.sync();
    } finally {
      await handle.close();
    }
    await chmod(tempPath, 0o600);
    await rename(tempPath, filePath);
    await chmod(filePath, 0o600);
  } catch (error) {
    await unlink(tempPath).catch(() => {});
    throw error;
  }
}

function parseQuotaWindow(value: unknown): QuotaWindow | null {
  if (value == null) return null;
  const { usedPercent, resetAt } = object(value);
  if (typeof usedPercent !== 'number' || !Number.isFinite(usedPercent) || usedPercent < 0 || usedPercent > 100 ||
      (resetAt != null && (typeof resetAt !== 'number' || !Number.isFinite(resetAt) || resetAt < 0))) {
    throw new Error('Codex 账号额度数据无效');
  }
  return { usedPercent, resetAt: typeof resetAt === 'number' ? resetAt : null };
}

function parseStoredUsage(value: unknown): CodexAccountUsage | null {
  if (value == null) return null;
  const usage = object(value);
  if (typeof usage.fetchedAt !== 'number' || !Number.isFinite(usage.fetchedAt) || usage.fetchedAt < 0) {
    throw new Error('Codex 账号额度时间戳无效');
  }
  return {
    fetchedAt: usage.fetchedAt,
    fiveHour: parseQuotaWindow(usage.fiveHour),
    oneWeek: parseQuotaWindow(usage.oneWeek),
  };
}

async function loadStore(dataDir: string): Promise<AccountsStoreFile> {
  let raw: string;
  try {
    raw = await readFile(storePath(dataDir), 'utf8');
  } catch (error) {
    if (object(error).code === 'ENOENT') return { version: 1, accounts: [] };
    throw new Error('无法读取 Ragdoll 账号库，请检查目录权限');
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new Error('Ragdoll 账号库文件已损坏，请检查本地数据文件');
  }
  const root = object(parsed);
  if (root.version !== 1 || !Array.isArray(root.accounts)) {
    throw new Error('Ragdoll 账号库格式无效');
  }
  const ids = new Set<string>();
  const accounts: StoredCodexAccount[] = root.accounts.map(entry => {
    const record = object(entry);
    const id = string(record.id);
    if (!id || id.startsWith('-') || ids.has(id)) throw new Error('Ragdoll 账号库包含无效或重复的账号 ID');
    ids.add(id);
    const authJson = normalizeAuthJson(record.authJson);
    const extracted = extractChatGPTAuth(authJson);
    const email = string(record.email) || extracted.email;
    const label = string(record.label) || email || extracted.accountId;
    const planType = string(record.planType) || extracted.planType;
    const addedAt = typeof record.addedAt === 'number' && Number.isFinite(record.addedAt) ? record.addedAt : Math.floor(Date.now() / 1000);
    const updatedAt = typeof record.updatedAt === 'number' && Number.isFinite(record.updatedAt) ? record.updatedAt : addedAt;
    const usageError = typeof record.usageError === 'string' && record.usageError.trim() ? record.usageError : null;
    return {
      id,
      label,
      principalId: string(record.principalId) || extracted.principalId,
      email,
      accountId: string(record.accountId) || extracted.accountId,
      planType,
      authJson,
      usage: parseStoredUsage(record.usage),
      usageError,
      addedAt,
      updatedAt,
    };
  });
  return { version: 1, accounts };
}

async function saveStore(dataDir: string, store: AccountsStoreFile): Promise<void> {
  await writePrivateJsonAtomically(storePath(dataDir), store);
}

async function readCurrentCodexAuth(codexHome: string): Promise<{ raw: Record<string, unknown>; extracted: ExtractedAuth } | null> {
  let rawText: string;
  try {
    rawText = await readFile(codexAuthPath(codexHome), 'utf8');
  } catch {
    return null;
  }
  try {
    const parsed = JSON.parse(rawText);
    const extracted = extractChatGPTAuth(parsed);
    return { raw: normalizeAuthJson(parsed, extracted), extracted };
  } catch {
    return null;
  }
}

async function syncCurrentAuth(store: AccountsStoreFile, dataDir: string, codexHome: string): Promise<string | null> {
  const current = await readCurrentCodexAuth(codexHome);
  if (!current) return null;
  const now = Math.floor(Date.now() / 1000);
  const existing = store.accounts.find(account => account.id === current.extracted.id);
  let changed = false;
  if (!existing) {
    store.accounts.push({
      id: current.extracted.id,
      label: current.extracted.label,
      principalId: current.extracted.principalId,
      email: current.extracted.email,
      accountId: current.extracted.accountId,
      planType: current.extracted.planType,
      authJson: current.raw,
      usage: null,
      usageError: null,
      addedAt: now,
      updatedAt: now,
    });
    changed = true;
  } else if (hasNewerAuthSnapshot(current.raw, existing.authJson)) {
    existing.authJson = current.raw;
    existing.email = current.extracted.email || existing.email;
    existing.label = current.extracted.label || existing.label;
    existing.planType = current.extracted.planType || existing.planType;
    existing.usageError = null;
    existing.updatedAt = now;
    changed = true;
  }
  if (changed) await saveStore(dataDir, store);
  return current.extracted.id;
}

export function toAccountSummaries(accounts: StoredCodexAccount[], currentId: string | null): CodexAccountSummary[] {
  return accounts.map(account => ({
    id: account.id,
    label: account.label,
    email: account.email,
    planType: account.planType,
    isCurrent: currentId != null && account.id === currentId,
    fiveHour: account.usage?.fiveHour ?? null,
    oneWeek: account.usage?.oneWeek ?? null,
    fetchedAt: account.usage?.fetchedAt ?? null,
    usageError: account.usageError,
  }));
}

async function readBoundedText(response: Response): Promise<string> {
  if (!response.body) return '';
  const reader = response.body.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > RESPONSE_LIMIT) throw new UsageRequestError('响应体积超过 1 MiB 上限');
      chunks.push(value);
    }
    return Buffer.concat(chunks).toString('utf8');
  } finally {
    await reader.cancel().catch(() => {});
    reader.releaseLock();
  }
}

export function parseUsageApiResponse(value: unknown, fetchedAt = Math.floor(Date.now() / 1000)): { planType: string; usage: CodexAccountUsage } {
  const root = object(value);
  const primaryList: Array<{ used: number; seconds: number; reset: number }> = [];
  const extraList: Array<{ used: number; seconds: number; reset: number }> = [];

  const collect = (rateLimit: unknown, target: Array<{ used: number; seconds: number; reset: number }>) => {
    const rate = object(rateLimit);
    for (const candidate of [rate.primary_window, rate.secondary_window]) {
      if (candidate == null) continue;
      const win = object(candidate);
      const used = win.used_percent;
      const seconds = win.limit_window_seconds;
      const reset = win.reset_at;
      if (typeof used !== 'number' || !Number.isFinite(used) || used < 0 || used > 100 ||
          typeof seconds !== 'number' || !Number.isInteger(seconds) || seconds <= 0 ||
          typeof reset !== 'number' || !Number.isFinite(reset) || reset < 0) {
        throw new UsageRequestError('Codex 额度窗口数据无效');
      }
      target.push({ used, seconds, reset });
    }
  };

  collect(root.rate_limit, primaryList);
  if (Array.isArray(root.additional_rate_limits)) {
    for (const entry of root.additional_rate_limits) {
      collect(object(entry).rate_limit, extraList);
    }
  }

  const pickWindow = (seconds: number): QuotaWindow | null => {
    const found = primaryList.find(item => item.seconds === seconds) ?? extraList.find(item => item.seconds === seconds);
    return found ? { usedPercent: found.used, resetAt: found.reset } : null;
  };

  const fiveHour = pickWindow(18000);
  const oneWeek = pickWindow(604800);
  if (!fiveHour && !oneWeek) throw new UsageRequestError('Codex 额度响应缺少可用窗口');

  return {
    planType: string(root.plan_type).trim(),
    usage: { fetchedAt, fiveHour, oneWeek },
  };
}

async function refreshOAuthTokens(authJson: Record<string, unknown>, oauthOrigin: string): Promise<Record<string, unknown>> {
  const extracted = extractChatGPTAuth(authJson);
  if (!extracted.refreshToken) throw new AuthExpiredError();
  const body = new URLSearchParams({
    grant_type: 'refresh_token',
    refresh_token: extracted.refreshToken,
    client_id: extractClientId(extracted.idToken),
  });
  let response: Response;
  try {
    response = await fetch(`${oauthOrigin}/oauth/token`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        Accept: 'application/json',
        'User-Agent': 'codex_cli_rs/0.159.0',
      },
      body: body.toString(),
      redirect: 'error',
      signal: AbortSignal.timeout(20000),
    });
  } catch {
    throw new UsageRequestError();
  }
  if (!response.ok) {
    await response.body?.cancel().catch(() => {});
    if (response.status === 400 || response.status === 401 || response.status === 403) {
      throw new AuthExpiredError();
    }
    throw new UsageRequestError();
  }
  let payload: Record<string, unknown>;
  try {
    payload = object(JSON.parse(await readBoundedText(response)));
  } catch {
    throw new UsageRequestError();
  }
  const accessToken = string(payload.access_token).trim();
  const idToken = string(payload.id_token).trim();
  const rotatedRefresh = string(payload.refresh_token).trim();
  if (!accessToken || !idToken) throw new UsageRequestError();
  const nextTokens = {
    ...object(authJson.tokens),
    access_token: accessToken,
    id_token: idToken,
    refresh_token: rotatedRefresh || extracted.refreshToken,
    account_id: extracted.accountId,
  };
  return normalizeAuthJson({
    ...authJson,
    OPENAI_API_KEY: authJson.OPENAI_API_KEY ?? null,
    auth_mode: 'chatgpt',
    last_refresh: new Date().toISOString(),
    tokens: nextTokens,
  });
}

async function fetchUsageDirect(authJson: Record<string, unknown>, chatgptOrigin: string): Promise<{ planType: string; usage: CodexAccountUsage }> {
  const extracted = extractChatGPTAuth(authJson);
  let response: Response;
  try {
    response = await fetch(`${chatgptOrigin}/backend-api/wham/usage`, {
      method: 'GET',
      headers: {
        Authorization: `Bearer ${extracted.accessToken}`,
        'ChatGPT-Account-Id': extracted.accountId,
        Accept: 'application/json',
        'User-Agent': 'codex_cli_rs/0.159.0',
        Originator: 'codex_cli_rs',
        Version: '0.159.0',
      },
      redirect: 'error',
      signal: AbortSignal.timeout(15000),
    });
  } catch {
    throw new UsageRequestError();
  }
  if (response.status === 401 || response.status === 403) {
    await response.body?.cancel().catch(() => {});
    throw new AuthExpiredError();
  }
  if (!response.ok) {
    await response.body?.cancel().catch(() => {});
    throw new UsageRequestError();
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(await readBoundedText(response));
  } catch {
    throw new UsageRequestError();
  }
  return parseUsageApiResponse(parsed);
}

async function refreshSingleAccount(
  account: StoredCodexAccount,
  isCurrent: boolean,
  codexHome: string,
  oauthOrigin: string,
  chatgptOrigin: string,
): Promise<boolean> {
  let workingAuth = account.authJson;
  let refreshedAuth = false;
  const now = Math.floor(Date.now() / 1000);

  const persistRefreshedAuth = async () => {
    const info = extractChatGPTAuth(workingAuth);
    account.authJson = workingAuth;
    account.email = info.email || account.email;
    account.label = info.label || account.label;
    account.planType = info.planType || account.planType;
    account.updatedAt = now;
    if (isCurrent) {
      await writePrivateJsonAtomically(codexAuthPath(codexHome), workingAuth);
    }
  };

  try {
    if (accessTokenNeedsRefresh(workingAuth)) {
      workingAuth = await refreshOAuthTokens(workingAuth, oauthOrigin);
      refreshedAuth = true;
      await persistRefreshedAuth();
    }
    let result: { planType: string; usage: CodexAccountUsage };
    try {
      result = await fetchUsageDirect(workingAuth, chatgptOrigin);
    } catch (error) {
      if (error instanceof AuthExpiredError && !refreshedAuth) {
        workingAuth = await refreshOAuthTokens(workingAuth, oauthOrigin);
        refreshedAuth = true;
        await persistRefreshedAuth();
        result = await fetchUsageDirect(workingAuth, chatgptOrigin);
      } else {
        throw error;
      }
    }
    account.usage = result.usage;
    if (result.planType) account.planType = result.planType;
    account.usageError = null;
    account.updatedAt = now;
    return true;
  } catch (error) {
    account.usageError = error instanceof AuthExpiredError ? AUTH_EXPIRED_MESSAGE : USAGE_NETWORK_MESSAGE;
    account.updatedAt = now;
    return false;
  }
}

async function refreshAllAccounts(
  store: AccountsStoreFile,
  currentId: string | null,
  codexHome: string,
  oauthOrigin: string,
  chatgptOrigin: string,
): Promise<void> {
  let cursor = 0;
  const workers = Array.from({ length: Math.min(REFRESH_CONCURRENCY, store.accounts.length) }, async () => {
    while (cursor < store.accounts.length) {
      const account = store.accounts[cursor++];
      await refreshSingleAccount(account, currentId != null && account.id === currentId, codexHome, oauthOrigin, chatgptOrigin);
    }
  });
  await Promise.all(workers);
}

function htmlPage(title: string, detail: string): string {
  const escape = (text: string) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  return `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>${escape(title)}</title><style>body{font-family:-apple-system,BlinkMacSystemFont,sans-serif;max-width:440px;margin:80px auto;padding:0 24px;color:#1f2328;line-height:1.6}h1{font-size:20px;margin-bottom:8px}p{color:#59636e;font-size:14px}</style></head><body><h1>${escape(title)}</h1><p>${escape(detail)}</p></body></html>`;
}

function respondHtml(res: ServerResponse, statusCode: number, title: string, detail: string): void {
  const body = htmlPage(title, detail);
  res.writeHead(statusCode, {
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    Connection: 'close',
  });
  res.end(body);
}

function closeServers(servers: Server[]): void {
  for (const server of servers) {
    try { server.close(); } catch {}
    try { (server as Server & { closeAllConnections?: () => void }).closeAllConnections?.(); } catch {}
  }
}

export function cancelPendingCodexLogin(): void {
  const active = pendingLogin;
  if (!active) return;
  pendingLogin = null;
  clearTimeout(active.timer);
  closeServers(active.servers);
  if (!active.settled) {
    active.settled = true;
    active.resolve({ status: 'cancelled' });
  }
}

async function exchangeAuthorizationCode(code: string, pending: PendingLogin): Promise<Record<string, unknown>> {
  const form = new URLSearchParams({
    grant_type: 'authorization_code',
    code,
    redirect_uri: pending.redirectUri,
    client_id: DEFAULT_OAUTH_CLIENT_ID,
    code_verifier: pending.codeVerifier,
  });
  let response: Response;
  try {
    response = await fetch(`${pending.oauthOrigin}/oauth/token`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        Accept: 'application/json',
        'User-Agent': 'codex_cli_rs/0.159.0',
      },
      body: form.toString(),
      redirect: 'error',
      signal: AbortSignal.timeout(20000),
    });
  } catch {
    throw new Error('换取 OpenAI 登录令牌失败，请检查网络后重试。');
  }
  if (!response.ok) {
    await response.body?.cancel().catch(() => {});
    throw new Error(`换取 OpenAI 登录令牌失败（HTTP ${response.status}），请重试。`);
  }
  let payload: Record<string, unknown>;
  try {
    payload = object(JSON.parse(await readBoundedText(response)));
  } catch {
    throw new Error('OpenAI 登录响应无效，请重试。');
  }
  const accessToken = string(payload.access_token).trim();
  const refreshToken = string(payload.refresh_token).trim();
  const idToken = string(payload.id_token).trim();
  if (!accessToken || !idToken) throw new Error('OpenAI 登录响应缺少必要令牌，请重试。');
  const draft = {
    OPENAI_API_KEY: null,
    auth_mode: 'chatgpt',
    last_refresh: new Date().toISOString(),
    tokens: {
      access_token: accessToken,
      refresh_token: refreshToken,
      id_token: idToken,
    },
  };
  return normalizeAuthJson(draft);
}

async function listenLoopback(host: string, port: number, handler: (req: IncomingMessage, res: ServerResponse) => void): Promise<Server> {
  return new Promise((resolve, reject) => {
    const server = createServer(handler);
    server.once('error', reject);
    server.listen(port, host, () => {
      server.off('error', reject);
      resolve(server);
    });
  });
}

async function startOAuthLogin(reloginId: string, dataDir: string, codexHome: string, options?: CodexAccountsOptions) {
  const oauthOrigin = options?.oauthOrigin ?? DEFAULT_OAUTH_ORIGIN;
  const chatgptOrigin = options?.chatgptOrigin ?? DEFAULT_CHATGPT_ORIGIN;
  const requestedPort = options?.oauthPort ?? DEFAULT_OAUTH_PORT;
  const timeoutMs = options?.loginTimeoutMs ?? DEFAULT_LOGIN_TIMEOUT_MS;

  const store = await loadStore(dataDir);
  const currentId = await syncCurrentAuth(store, dataDir, codexHome);
  if (reloginId && !store.accounts.some(account => account.id === reloginId)) {
    throw new Error('找不到所选 Codex 账号，请刷新列表');
  }

  cancelPendingCodexLogin();

  const state = randomBytes(16).toString('hex');
  const codeVerifier = randomBytes(32).toString('hex');
  const codeChallenge = createHash('sha256').update(codeVerifier).digest('base64url');

  let resolvePromise!: (value: { status: 'loggedIn' | 'cancelled'; accountId?: string }) => void;
  let rejectPromise!: (error: Error) => void;
  const promise = new Promise<{ status: 'loggedIn' | 'cancelled'; accountId?: string }>((resolve, reject) => {
    resolvePromise = resolve;
    rejectPromise = reject;
  });
  promise.catch(() => {});

  let active!: PendingLogin;
  const finishWithError = (error: Error) => {
    clearTimeout(active.timer);
    closeServers(active.servers);
    if (!active.settled) {
      active.settled = true;
      active.reject(error);
    }
  };
  const finishWithSuccess = (accountId: string) => {
    clearTimeout(active.timer);
    closeServers(active.servers);
    if (!active.settled) {
      active.settled = true;
      active.resolve({ status: 'loggedIn', accountId });
    }
  };

  const handleRequest = (req: IncomingMessage, res: ServerResponse) => {
    if (req.method !== 'GET' || !req.url) {
      respondHtml(res, 404, '无效请求', '此页面仅用于接收 Ragdoll 的 OpenAI 授权回调。');
      return;
    }
    let parsed: URL;
    try {
      parsed = new URL(req.url, active.redirectUri);
    } catch {
      respondHtml(res, 400, '回调地址无效', '请返回 Ragdoll 重新发起登录。');
      return;
    }
    if (parsed.pathname !== '/auth/callback') {
      respondHtml(res, 404, '未识别的回调地址', '请关闭此页面并返回 Ragdoll。');
      return;
    }
    if (active.settled || active.processing) {
      respondHtml(res, 409, '授权已处理', '请关闭此页面并返回 Ragdoll。');
      return;
    }
    active.processing = true;

    void (async () => {
      try {
        const oauthError = parsed.searchParams.get('error');
        if (oauthError) {
          respondHtml(res, 400, '授权未完成', 'OpenAI 返回授权失败，请关闭此页面并在 Ragdoll 中重试。');
          finishWithError(new Error('OpenAI 授权未完成，请重试。'));
          return;
        }
        const callbackState = parsed.searchParams.get('state') ?? '';
        const code = parsed.searchParams.get('code') ?? '';
        if (!callbackState || callbackState !== active.state || !code) {
          respondHtml(res, 400, '授权校验失败', '回调参数无效或已过期，请返回 Ragdoll 重新发起登录。');
          finishWithError(new Error('授权回调校验失败，请重新发起登录。'));
          return;
        }

        const authJson = await exchangeAuthorizationCode(code, active);
        const extracted = extractChatGPTAuth(authJson);
        if (active.reloginId && extracted.id !== active.reloginId) {
          respondHtml(res, 400, '账号不一致', '登录的账号与所选账号不一致，请使用原账号重新登录。');
          finishWithError(new Error('登录的账号与所选账号不一致，请使用原账号重新登录。'));
          return;
        }

        const latestStore = await loadStore(active.dataDir);
        const latestCurrentId = await syncCurrentAuth(latestStore, active.dataDir, active.codexHome);
        const now = Math.floor(Date.now() / 1000);
        let stored = latestStore.accounts.find(account => account.id === extracted.id);
        if (stored) {
          stored.authJson = authJson;
          stored.email = extracted.email || stored.email;
          stored.label = extracted.label || stored.label;
          stored.planType = extracted.planType || stored.planType;
          stored.usageError = null;
          stored.updatedAt = now;
        } else {
          stored = {
            id: extracted.id,
            label: extracted.label,
            principalId: extracted.principalId,
            email: extracted.email,
            accountId: extracted.accountId,
            planType: extracted.planType,
            authJson,
            usage: null,
            usageError: null,
            addedAt: now,
            updatedAt: now,
          };
          latestStore.accounts.push(stored);
        }
        await saveStore(active.dataDir, latestStore);
        const isCurrent = latestCurrentId != null && latestCurrentId === stored.id;
        if (isCurrent) {
          await writePrivateJsonAtomically(codexAuthPath(active.codexHome), authJson);
        }
        await refreshSingleAccount(stored, isCurrent, active.codexHome, active.oauthOrigin, active.chatgptOrigin);
        await saveStore(active.dataDir, latestStore);

        respondHtml(res, 200, '授权完成', '账号已保存到 Ragdoll，可以关闭此页面并返回应用。');
        finishWithSuccess(stored.id);
      } catch (error) {
        const message = error instanceof Error ? error.message : '登录未能完成，请重试。';
        respondHtml(res, 400, '登录失败', message);
        finishWithError(error instanceof Error ? error : new Error(message));
      }
    })();
  };

  const servers: Server[] = [];
  let ipv4Server: Server;
  try {
    ipv4Server = await listenLoopback('127.0.0.1', requestedPort, handleRequest);
    servers.push(ipv4Server);
  } catch (error) {
    if (object(error).code === 'EADDRINUSE') {
      throw new Error(`本地授权回调端口 ${requestedPort} 已被占用，请关闭其他正在进行 Codex 登录的程序后重试。`);
    }
    throw new Error('无法启动本地 OAuth 授权回调服务，请重试。');
  }

  const actualPort = (ipv4Server.address() as AddressInfo).port;
  if (requestedPort !== 0) {
    try {
      const ipv6Server = await listenLoopback('::1', actualPort, handleRequest);
      servers.push(ipv6Server);
    } catch {
      // IPv6 loopback may be unavailable or already covered; IPv4 listener remains active.
    }
  }

  const redirectUri = `http://localhost:${actualPort}/auth/callback`;
  const timer = setTimeout(() => {
    finishWithError(new Error('浏览器登录已超时，请重新点击登录。'));
  }, timeoutMs);
  timer.unref?.();

  active = {
    state,
    codeVerifier,
    redirectUri,
    reloginId,
    dataDir,
    codexHome,
    oauthOrigin,
    chatgptOrigin,
    servers,
    timer,
    processing: false,
    settled: false,
    promise,
    resolve: resolvePromise,
    reject: rejectPromise,
  };
  pendingLogin = active;

  const authUrl = new URL('/oauth/authorize', oauthOrigin);
  authUrl.searchParams.set('response_type', 'code');
  authUrl.searchParams.set('client_id', DEFAULT_OAUTH_CLIENT_ID);
  authUrl.searchParams.set('redirect_uri', redirectUri);
  authUrl.searchParams.set('scope', DEFAULT_OAUTH_SCOPE);
  authUrl.searchParams.set('state', state);
  authUrl.searchParams.set('code_challenge', codeChallenge);
  authUrl.searchParams.set('code_challenge_method', 'S256');
  authUrl.searchParams.set('id_token_add_organizations', 'true');
  authUrl.searchParams.set('codex_cli_simplified_flow', 'true');
  authUrl.searchParams.set('originator', DEFAULT_OAUTH_ORIGINATOR);

  return { authUrl: authUrl.toString(), accounts: toAccountSummaries(store.accounts, currentId) };
}

export async function checkAutomaticAttempt(root: string, id: string, attemptID: string) {
  if (!isAbsolute(root) || !id || !attemptID) throw new Error('自动激活状态参数无效');
  let states: unknown;
  try { states = JSON.parse(await readFile(join(root, 'codex-auto-activation.json'), 'utf8')); }
  catch { throw new Error('无法读取自动激活状态，未发送请求'); }
  const state = object(object(states)[id]);
  if (state.enabled !== true || state.attemptID !== attemptID) throw new Error('自动激活已关闭或本次授权已失效，未发送请求');
}

export async function codexAccounts(
  action: string,
  id: string,
  automatic?: { root: string; attemptID: string },
  options?: CodexAccountsOptions,
) {
  if (!['list', 'refresh', 'switch', 'remove', 'warmup', 'send', 'startLogin', 'waitLogin', 'cancelLogin'].includes(action)) {
    throw new Error('不支持的 Codex 账号操作');
  }
  if (['switch', 'remove', 'warmup', 'send'].includes(action) && !id) throw new Error('请选择 Codex 账号');
  if (action === 'send' && !automatic) throw new Error('发送消息需要有效的定时消息计划');

  const dataDir = resolveDataDir(options);
  const codexHome = resolveCodexHome(options);
  const oauthOrigin = options?.oauthOrigin ?? DEFAULT_OAUTH_ORIGIN;
  const chatgptOrigin = options?.chatgptOrigin ?? DEFAULT_CHATGPT_ORIGIN;

  if (action === 'cancelLogin') {
    cancelPendingCodexLogin();
    const store = await loadStore(dataDir);
    const currentId = await syncCurrentAuth(store, dataDir, codexHome);
    return { status: 'cancelled', message: '已取消登录。', accounts: toAccountSummaries(store.accounts, currentId) };
  }

  if (action === 'waitLogin') {
    const active = pendingLogin;
    if (!active) throw new Error('当前没有进行中的登录流程');
    let outcome: { status: 'loggedIn' | 'cancelled'; accountId?: string };
    try {
      outcome = await active.promise;
    } finally {
      if (pendingLogin === active) pendingLogin = null;
    }
    const store = await loadStore(dataDir);
    const currentId = await syncCurrentAuth(store, dataDir, codexHome);
    if (outcome.status === 'cancelled') {
      return { status: 'cancelled', message: '已取消登录。', accounts: toAccountSummaries(store.accounts, currentId) };
    }
    return { status: 'loggedIn', message: '已完成账号登录。', accounts: toAccountSummaries(store.accounts, currentId) };
  }

  if (busy) throw new Error('正在处理 Codex 账号，请等待当前操作完成');
  if (pendingLogin && !pendingLogin.settled && action !== 'startLogin') throw new Error('正在等待浏览器登录，请先完成或取消登录');
  busy = true;
  try {
    if (automatic) {
      if (action === 'send') await readScheduledMessage(automatic.root, id, automatic.attemptID);
      else await checkAutomaticAttempt(automatic.root, id, automatic.attemptID);
    }

    if (action === 'startLogin') {
      return await startOAuthLogin(id, dataDir, codexHome, options);
    }

    const store = await loadStore(dataDir);
    const currentId = await syncCurrentAuth(store, dataDir, codexHome);

    if (action === 'list') {
      return { accounts: toAccountSummaries(store.accounts, currentId) };
    }

    if (action === 'refresh') {
      await refreshAllAccounts(store, currentId, codexHome, oauthOrigin, chatgptOrigin);
      await saveStore(dataDir, store);
      return { accounts: toAccountSummaries(store.accounts, currentId) };
    }

    const selected = store.accounts.find(account => account.id === id);
    if (!selected) throw new Error('找不到所选 Codex 账号，请刷新列表');

    if (action === 'remove') {
      if (currentId != null && selected.id === currentId) {
        throw new Error('无法移除当前本机正在登录的账号，请先切换到其他账号');
      }
      store.accounts = store.accounts.filter(account => account.id !== id);
      await saveStore(dataDir, store);
      return { status: 'removed', message: '已从 Ragdoll 移除该账号。', accounts: toAccountSummaries(store.accounts, currentId) };
    }

    if (action === 'switch') {
      if (accessTokenNeedsRefresh(selected.authJson)) {
        try {
          selected.authJson = await refreshOAuthTokens(selected.authJson, oauthOrigin);
          const info = extractChatGPTAuth(selected.authJson);
          selected.email = info.email || selected.email;
          selected.label = info.label || selected.label;
          selected.planType = info.planType || selected.planType;
          selected.usageError = null;
          selected.updatedAt = Math.floor(Date.now() / 1000);
          await saveStore(dataDir, store);
        } catch (error) {
          if (error instanceof AuthExpiredError) {
            selected.usageError = AUTH_EXPIRED_MESSAGE;
            await saveStore(dataDir, store);
            throw new Error('目标账号登录已失效，请先重新登录。');
          }
        }
      }
      await writePrivateJsonAtomically(codexAuthPath(codexHome), normalizeAuthJson(selected.authJson));
      const verified = await readCurrentCodexAuth(codexHome);
      if (!verified || verified.extracted.id !== selected.id) {
        throw new Error('未确认切换到指定 Codex 账号，请刷新列表检查');
      }
      return {
        status: 'switched',
        message: '已切换本机登录。',
        accounts: toAccountSummaries(store.accounts, verified.extracted.id),
      };
    }

    const isCurrent = currentId != null && selected.id === currentId;
    const ok = await refreshSingleAccount(selected, isCurrent, codexHome, oauthOrigin, chatgptOrigin);
    await saveStore(dataDir, store);
    const refreshedSummaries = toAccountSummaries(store.accounts, currentId);
    const refreshedAccount = refreshedSummaries.find(account => account.id === id);
    if (!ok || !refreshedAccount || refreshedAccount.usageError) {
      throw new Error('无法确认此账号的额度或登录，请重新登录或检查网络后重试');
    }

    if (action === 'send' && automatic) {
      if (!refreshedAccount.isCurrent) throw new Error('本机当前登录已改变，请切换到计划账号后重新设置');
      if (!refreshedAccount.fiveHour) throw new Error('无法确认此账号的 5h 额度，未发送消息');
      if (refreshedAccount.fiveHour.usedPercent >= 100 || (refreshedAccount.oneWeek?.usedPercent ?? 0) >= 100) {
        return { status: 'exhausted', message: '额度耗尽，等待服务端重置', accounts: refreshedSummaries };
      }
      const target = await readScheduledMessage(automatic.root, id, automatic.attemptID);
      if (await realpath(target.home) !== await realpath(codexHome)) {
        throw new Error('所选会话不在桌面端当前数据目录中，未发送消息');
      }
      const queuedSubmissionID = await queueDesktopMessage(target, automatic.attemptID, async () => {
        const liveCurrent = await readCurrentCodexAuth(codexHome);
        if (!liveCurrent || liveCurrent.extracted.id !== id) throw new Error('本机当前登录已改变，未发送消息');
        await readScheduledMessage(automatic.root, id, automatic.attemptID);
      });
      try {
        await execute('/usr/bin/open', ['-g', `codex://threads/wake/${target.nativeID}`], { timeout: 10000 });
        return { status: 'queued', queuedSubmissionID, message: '消息已交给桌面端原会话，计划已完成；可在原会话查看排队和执行结果。', accounts: refreshedSummaries };
      } catch {
        return { status: 'queued', queuedSubmissionID, message: '消息已进入原会话队列，但无法唤醒桌面端；请手动打开原会话。计划已关闭，不会重复发送。', accounts: refreshedSummaries };
      }
    }

    const result = await warmupCodexAuth(
      selected.authJson,
      automatic ? () => checkAutomaticAttempt(automatic.root, id, automatic.attemptID) : undefined,
      chatgptOrigin,
    );
    const postOk = await refreshSingleAccount(selected, isCurrent, codexHome, oauthOrigin, chatgptOrigin);
    if (!postOk) {
      selected.usageError = '激活后的额度尚未更新，请手动刷新。';
    }
    await saveStore(dataDir, store);
    return {
      ...result,
      message: postOk ? result.message : `${result.message} 账号列表刷新未完成，请手动刷新。`,
      accounts: toAccountSummaries(store.accounts, currentId),
    };
  } finally {
    busy = false;
  }
}
