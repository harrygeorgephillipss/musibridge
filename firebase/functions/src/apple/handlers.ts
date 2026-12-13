import { HttpsError, type FunctionsErrorCode } from "firebase-functions/https";
import { TokenBucketLimiter } from "../lib/rateLimiter.js";
import { ValidationError } from "../lib/validation.js";
import { AppleApiError, AppleClientDeps, AppleResponse, executeAppleRequest } from "./client.js";
import { DeveloperToken } from "./developerToken.js";
import { buildRequest } from "./operations.js";

/**
 * Transport-independent handlers. index.ts wraps them in onCall; tests call them directly.
 * Neither handler logs request data: the Music User Token travels in `data` and must never be logged.
 */

export interface CallerContext {
  /** Firebase Auth UID; undefined when the caller is not signed in. */
  uid: string | undefined;
}

const REASON_TO_CODE: Record<AppleApiError["reason"], FunctionsErrorCode> = {
  developer_token_rejected: "failed-precondition",
  music_user_token_invalid: "permission-denied",
  not_found: "not-found",
  bad_request: "invalid-argument",
  rate_limited: "resource-exhausted",
  apple_unavailable: "unavailable",
  network: "unavailable",
};

export function toHttpsError(e: unknown): HttpsError {
  if (e instanceof HttpsError) return e;
  if (e instanceof ValidationError) return new HttpsError("invalid-argument", e.message, { reason: "validation" });
  if (e instanceof AppleApiError) {
    return new HttpsError(REASON_TO_CODE[e.reason], e.message, {
      reason: e.reason,
      appleStatus: e.httpStatus,
      appleCode: e.appleCode ?? null,
    });
  }
  return new HttpsError("internal", "Unexpected server error.", { reason: "internal" });
}

function requireUser(ctx: CallerContext): string {
  if (!ctx.uid) throw new HttpsError("unauthenticated", "Sign in to Mochy first.", { reason: "firebase_auth_required" });
  return ctx.uid;
}

export async function handleDeveloperToken(
  ctx: CallerContext,
  getToken: () => Promise<DeveloperToken>,
): Promise<{ token: string; expiresAt: number }> {
  requireUser(ctx);
  try {
    const t = await getToken();
    return { token: t.token, expiresAt: t.expiresAt };
  } catch (e) {
    if (e instanceof HttpsError) throw e;
    // Misconfigured secrets: say so without echoing any secret material.
    throw new HttpsError("failed-precondition", "Apple Music credentials are not configured on the server.", {
      reason: "server_credentials_missing",
    });
  }
}

export interface ApiCallData {
  op?: unknown;
  params?: unknown;
  musicUserToken?: unknown;
}

export async function handleApiCall(
  ctx: CallerContext,
  data: ApiCallData,
  deps: AppleClientDeps,
  limiter: TokenBucketLimiter,
): Promise<AppleResponse> {
  const uid = requireUser(ctx);
  if (!limiter.tryRemove(uid)) {
    throw new HttpsError("resource-exhausted", "Too many requests. Slow down a little.", { reason: "mochy_rate_limited" });
  }
  try {
    const spec = buildRequest(data?.op, data?.params);
    const mut = typeof data?.musicUserToken === "string" && data.musicUserToken.length > 0 ? data.musicUserToken : undefined;
    if (mut !== undefined && mut.length > 4096) throw new ValidationError("Music User Token is malformed.");
    return await executeAppleRequest(deps, spec, spec.userToken ? mut : undefined);
  } catch (e) {
    throw toHttpsError(e);
  }
}
