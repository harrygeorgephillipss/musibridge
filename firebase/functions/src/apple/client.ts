import { TtlLruCache } from "../lib/ttlCache.js";
import { nextOffset, RequestSpec, toUrl } from "./operations.js";

export const APPLE_MUSIC_API_BASE = "https://api.music.apple.com";

export type FetchLike = (url: string, init: { method: string; headers: Record<string, string>; body?: string; signal?: AbortSignal }) => Promise<{
  status: number;
  headers: { get(name: string): string | null };
  text(): Promise<string>;
}>;

export interface AppleResponse {
  status: number;
  /** Parsed JSON body as returned by Apple, or null for empty (201/202/204) responses. */
  body: unknown;
  /** Offset for the next page when Apple's top-level `next` link is present. */
  nextOffset: number | null;
  cached: boolean;
}

/** Normalised error categories the app understands. */
export type AppleErrorReason =
  | "developer_token_rejected"
  | "music_user_token_invalid"
  | "not_found"
  | "bad_request"
  | "rate_limited"
  | "apple_unavailable"
  | "network";

export class AppleApiError extends Error {
  constructor(
    readonly reason: AppleErrorReason,
    readonly httpStatus: number,
    message: string,
    readonly appleCode?: string,
  ) {
    super(message);
    this.name = "AppleApiError";
  }
}

interface AppleErrorBody {
  errors?: { status?: string; code?: string; title?: string; detail?: string }[];
}

export function classifyAppleError(status: number, userTokenSent: boolean, body: unknown): AppleApiError {
  const first = (body as AppleErrorBody | null)?.errors?.[0];
  const code = first?.code;
  // Apple's titles/details are safe to surface; they never echo tokens.
  const detail = first?.detail ?? first?.title ?? `Apple Music API returned HTTP ${status}.`;
  if (status === 401) {
    return new AppleApiError("developer_token_rejected", status, "Apple rejected the developer token.", code);
  }
  if (status === 403) {
    // On personal endpoints a 403 means the Music User Token is invalid, expired,
    // revoked, or the account cannot access the resource (e.g. no subscription).
    if (userTokenSent) return new AppleApiError("music_user_token_invalid", status, detail, code);
    return new AppleApiError("developer_token_rejected", status, detail, code);
  }
  if (status === 404) return new AppleApiError("not_found", status, detail, code);
  if (status === 429) return new AppleApiError("rate_limited", status, "Apple Music is rate limiting requests. Try again shortly.", code);
  if (status >= 500) return new AppleApiError("apple_unavailable", status, "Apple Music is temporarily unavailable.", code);
  return new AppleApiError("bad_request", status, detail, code);
}

export interface AppleClientDeps {
  fetch: FetchLike;
  developerToken: () => Promise<string>;
  onDeveloperTokenRejected?: () => void;
  cache: TtlLruCache<{ status: number; body: unknown; nextOffset: number | null }>;
  timeoutMs?: number;
}

export async function executeAppleRequest(
  deps: AppleClientDeps,
  spec: RequestSpec,
  musicUserToken: string | undefined,
  storefrontLocaleKey = "",
): Promise<AppleResponse> {
  if (spec.userToken && !musicUserToken) {
    throw new AppleApiError("music_user_token_invalid", 0, "This request needs Apple Music authorization.");
  }
  const url = toUrl(APPLE_MUSIC_API_BASE, spec);
  const cacheable = spec.method === "GET" && !spec.userToken && spec.cacheTtlMs > 0;
  const cacheKey = `${url}|${storefrontLocaleKey}`;
  if (cacheable) {
    const hit = deps.cache.get(cacheKey);
    if (hit) return { ...hit, cached: true };
  }

  const headers: Record<string, string> = {
    Authorization: `Bearer ${await deps.developerToken()}`,
    Accept: "application/json",
  };
  if (spec.userToken && musicUserToken) headers["Music-User-Token"] = musicUserToken;
  const body = spec.body === undefined ? undefined : JSON.stringify(spec.body);
  if (body !== undefined) headers["Content-Type"] = "application/json";

  // Idempotent GETs get one retry on network failure / 5xx. Writes are never retried,
  // so a playlist is never created twice.
  const attempts = spec.method === "GET" ? 2 : 1;
  let lastError: AppleApiError | null = null;
  for (let attempt = 0; attempt < attempts; attempt++) {
    let res;
    try {
      res = await deps.fetch(url, {
        method: spec.method,
        headers,
        body,
        signal: AbortSignal.timeout(deps.timeoutMs ?? 10_000),
      });
    } catch {
      lastError = new AppleApiError("network", 0, "Could not reach Apple Music.");
      continue;
    }
    const text = await res.text();
    let parsed: unknown = null;
    if (text.length > 0) {
      try {
        parsed = JSON.parse(text);
      } catch {
        parsed = null;
      }
    }
    if (res.status >= 200 && res.status < 300) {
      const out = { status: res.status, body: parsed, nextOffset: nextOffset((parsed as { next?: unknown } | null)?.next) };
      if (cacheable) deps.cache.set(cacheKey, out, spec.cacheTtlMs);
      return { ...out, cached: false };
    }
    const err = classifyAppleError(res.status, spec.userToken, parsed);
    if (err.reason === "developer_token_rejected") deps.onDeveloperTokenRejected?.();
    if (err.reason === "apple_unavailable") {
      lastError = err;
      continue;
    }
    throw err;
  }
  throw lastError ?? new AppleApiError("network", 0, "Could not reach Apple Music.");
}
