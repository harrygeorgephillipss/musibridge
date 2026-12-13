import { onCall } from "firebase-functions/https";
import { defineInt, defineSecret, defineString } from "firebase-functions/params";
import * as logger from "firebase-functions/logger";
import { TokenBucketLimiter } from "./lib/rateLimiter.js";
import { TtlLruCache } from "./lib/ttlCache.js";
import { AppleClientDeps } from "./apple/client.js";
import { DeveloperTokenCache } from "./apple/developerToken.js";
import { handleApiCall, handleDeveloperToken } from "./apple/handlers.js";

/**
 * Mochy · Apple Music backend (Cloud Functions for Firebase, 2nd gen).
 *
 * Secrets (Secret Manager):   APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY
 * Params (.env / prompt):     APPLE_MUSIC_REGION, APPLE_MUSIC_TOKEN_TTL_DAYS
 *
 * Both functions require Firebase Authentication and App Check.
 */

const APPLE_TEAM_ID = defineSecret("APPLE_TEAM_ID");
const APPLE_KEY_ID = defineSecret("APPLE_KEY_ID");
const APPLE_PRIVATE_KEY = defineSecret("APPLE_PRIVATE_KEY");
const REGION = defineString("APPLE_MUSIC_REGION", { default: "asia-south1" });
const TOKEN_TTL_DAYS = defineInt("APPLE_MUSIC_TOKEN_TTL_DAYS", { default: 30 });

const DAY = 86_400;

let tokenCache: DeveloperTokenCache | null = null;
function developerTokens(): DeveloperTokenCache {
  if (!tokenCache) {
    const lifetime = Math.min(Math.max(TOKEN_TTL_DAYS.value(), 2), 180) * DAY;
    // Re-sign when less than a day remains so clients (and the native player,
    // which keeps the token it was created with) always get at least 24h.
    tokenCache = new DeveloperTokenCache(lifetime, DAY);
  }
  return tokenCache;
}

const credentials = () => ({
  teamId: APPLE_TEAM_ID.value(),
  keyId: APPLE_KEY_ID.value(),
  privateKeyPem: APPLE_PRIVATE_KEY.value(),
});

const catalogCache = new TtlLruCache<{ status: number; body: unknown; nextOffset: number | null }>(800);
// 60-request burst, refilling at 2 requests/second per signed-in user, per instance.
const limiter = new TokenBucketLimiter(60, 2);

const clientDeps: AppleClientDeps = {
  fetch: (url, init) => fetch(url, init),
  developerToken: async () => (await developerTokens().get(credentials)).token,
  onDeveloperTokenRejected: () => {
    logger.error("Apple rejected the developer token; clearing the cached token. Check APPLE_TEAM_ID / APPLE_KEY_ID / APPLE_PRIVATE_KEY.");
    developerTokens().clear();
    catalogCache.clear();
  },
  cache: catalogCache,
};

const callableOptions = {
  region: REGION,
  secrets: [APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY],
  enforceAppCheck: true,
  maxInstances: 20,
  memory: "256MiB" as const,
  timeoutSeconds: 30,
};

/** Returns a signed Apple Music developer token for MusicKit (auth + native playback). */
export const appleMusicDeveloperToken = onCall(callableOptions, (request) =>
  handleDeveloperToken({ uid: request.auth?.uid }, () => developerTokens().get(credentials)),
);

/**
 * Allow-listed Apple Music API proxy. The client sends { op, params, musicUserToken? }.
 * The Music User Token is forwarded to Apple for /v1/me requests only, never stored or logged.
 */
export const appleMusicApi = onCall(callableOptions, async (request) => {
  const started = Date.now();
  try {
    return await handleApiCall({ uid: request.auth?.uid }, request.data ?? {}, clientDeps, limiter);
  } finally {
    // Log only the operation name and timing: never params (search terms are personal) or tokens.
    const op = typeof request.data?.op === "string" ? request.data.op.slice(0, 40) : "invalid";
    logger.debug("appleMusicApi", { op, ms: Date.now() - started });
  }
});
