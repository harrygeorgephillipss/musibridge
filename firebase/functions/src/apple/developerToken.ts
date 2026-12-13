import { importPKCS8, SignJWT } from "jose";

/**
 * Apple Music developer token (ES256 JWT) signing.
 *
 * Apple's rules (Apple Music API → "Generating Developer Tokens"):
 *  - header: alg ES256, kid = MusicKit key ID
 *  - claims: iss = Team ID, iat = issued-at (seconds), exp = expiry (seconds),
 *    and exp must not be more than 15777000 seconds (6 months) after iat.
 *
 * The private key never leaves the server; it is read from Secret Manager.
 */

export const APPLE_MAX_TOKEN_LIFETIME_SECONDS = 15_777_000;

export interface DeveloperTokenCredentials {
  teamId: string;
  keyId: string;
  /** PKCS#8 PEM (the contents of the AuthKey_XXXX.p8 file). */
  privateKeyPem: string;
}

export interface DeveloperToken {
  token: string;
  /** Unix seconds. */
  issuedAt: number;
  /** Unix seconds. */
  expiresAt: number;
}

/**
 * Secret Manager values pasted through the CLI sometimes arrive with literal
 * "\n" sequences or surrounding quotes. Normalise to a real PEM.
 */
export function normalizePem(raw: string): string {
  let pem = raw.trim();
  if ((pem.startsWith('"') && pem.endsWith('"')) || (pem.startsWith("'") && pem.endsWith("'"))) {
    pem = pem.slice(1, -1);
  }
  pem = pem.replace(/\\n/g, "\n").replace(/\r\n/g, "\n");
  if (!pem.includes("-----BEGIN PRIVATE KEY-----")) {
    throw new Error("Apple private key is not a PKCS#8 PEM (expected -----BEGIN PRIVATE KEY-----).");
  }
  return pem;
}

export function validateCredentials(c: DeveloperTokenCredentials): void {
  if (!/^[A-Z0-9]{10}$/.test(c.teamId.trim())) {
    throw new Error("APPLE_TEAM_ID must be the 10-character Apple Developer Team ID.");
  }
  if (!/^[A-Z0-9]{10}$/.test(c.keyId.trim())) {
    throw new Error("APPLE_KEY_ID must be the 10-character MusicKit key ID.");
  }
}

export async function signDeveloperToken(
  creds: DeveloperTokenCredentials,
  lifetimeSeconds: number,
  nowSeconds: number = Math.floor(Date.now() / 1000),
): Promise<DeveloperToken> {
  validateCredentials(creds);
  if (lifetimeSeconds <= 0 || lifetimeSeconds > APPLE_MAX_TOKEN_LIFETIME_SECONDS) {
    throw new Error(`Token lifetime must be between 1 and ${APPLE_MAX_TOKEN_LIFETIME_SECONDS} seconds.`);
  }
  const key = await importPKCS8(normalizePem(creds.privateKeyPem), "ES256");
  const expiresAt = nowSeconds + lifetimeSeconds;
  const token = await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: creds.keyId.trim() })
    .setIssuer(creds.teamId.trim())
    .setIssuedAt(nowSeconds)
    .setExpirationTime(expiresAt)
    .sign(key);
  return { token, issuedAt: nowSeconds, expiresAt };
}

/**
 * Per-instance cache so every request does not re-sign. A token is re-issued
 * once less than `refreshBeforeSeconds` of its life remains, so callers always
 * receive a token with a comfortable validity window.
 */
export class DeveloperTokenCache {
  private current: DeveloperToken | null = null;
  private inflight: Promise<DeveloperToken> | null = null;

  constructor(
    private readonly lifetimeSeconds: number,
    private readonly refreshBeforeSeconds: number,
    private readonly now: () => number = () => Math.floor(Date.now() / 1000),
  ) {
    if (refreshBeforeSeconds >= lifetimeSeconds) {
      throw new Error("refreshBeforeSeconds must be shorter than the token lifetime.");
    }
  }

  async get(creds: () => DeveloperTokenCredentials): Promise<DeveloperToken> {
    const t = this.current;
    if (t && t.expiresAt - this.now() > this.refreshBeforeSeconds) return t;
    if (!this.inflight) {
      this.inflight = signDeveloperToken(creds(), this.lifetimeSeconds, this.now())
        .then((fresh) => {
          this.current = fresh;
          return fresh;
        })
        .finally(() => {
          this.inflight = null;
        });
    }
    return this.inflight;
  }

  clear(): void {
    this.current = null;
  }
}
