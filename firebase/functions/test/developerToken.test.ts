import { describe, expect, it } from "vitest";
import { exportPKCS8, exportSPKI, generateKeyPair, importSPKI, jwtVerify, decodeProtectedHeader } from "jose";
import { APPLE_MAX_TOKEN_LIFETIME_SECONDS, DeveloperTokenCache, normalizePem, signDeveloperToken } from "../src/apple/developerToken.js";

async function keys() {
  const { privateKey, publicKey } = await generateKeyPair("ES256", { extractable: true });
  return { pem: await exportPKCS8(privateKey), spki: await exportSPKI(publicKey) };
}

describe("developer token", () => {
  it("signs an ES256 JWT with Apple's required header and claims", async () => {
    const k = await keys();
    const now = 1_800_000_000;
    const t = await signDeveloperToken({ teamId: "ABCDE12345", keyId: "KEY1234567", privateKeyPem: k.pem }, 3600, now);
    expect(decodeProtectedHeader(t.token)).toEqual({ alg: "ES256", kid: "KEY1234567" });
    const { payload } = await jwtVerify(t.token, await importSPKI(k.spki, "ES256"), { currentDate: new Date(now * 1000) });
    expect(payload).toEqual({ iss: "ABCDE12345", iat: now, exp: now + 3600 });
    expect(t.expiresAt).toBe(now + 3600);
  });

  it("rejects lifetimes beyond Apple's six-month maximum", async () => {
    const k = await keys();
    await expect(
      signDeveloperToken({ teamId: "ABCDE12345", keyId: "KEY1234567", privateKeyPem: k.pem }, APPLE_MAX_TOKEN_LIFETIME_SECONDS + 1),
    ).rejects.toThrow(/lifetime/);
  });

  it("rejects malformed team / key ids", async () => {
    const k = await keys();
    await expect(signDeveloperToken({ teamId: "nope", keyId: "KEY1234567", privateKeyPem: k.pem }, 60)).rejects.toThrow(/TEAM_ID/);
    await expect(signDeveloperToken({ teamId: "ABCDE12345", keyId: "x", privateKeyPem: k.pem }, 60)).rejects.toThrow(/KEY_ID/);
  });

  it("normalises PEMs stored with escaped newlines and quotes", async () => {
    const k = await keys();
    const escaped = `"${k.pem.trim().replace(/\n/g, "\\n")}"`;
    expect(normalizePem(escaped)).toBe(k.pem.trim());
    expect(() => normalizePem("not a key")).toThrow(/PKCS#8/);
  });

  it("caches tokens and re-signs only near expiry", async () => {
    const k = await keys();
    let now = 1_800_000_000;
    const cache = new DeveloperTokenCache(10 * 86400, 86400, () => now);
    const creds = () => ({ teamId: "ABCDE12345", keyId: "KEY1234567", privateKeyPem: k.pem });
    const a = await cache.get(creds);
    now += 5 * 86400;
    expect((await cache.get(creds)).token).toBe(a.token);
    now += 4.5 * 86400; // < 1 day remaining
    const b = await cache.get(creds);
    expect(b.token).not.toBe(a.token);
    expect(b.expiresAt).toBe(now + 10 * 86400);
  });

  it("deduplicates concurrent signing", async () => {
    const k = await keys();
    const cache = new DeveloperTokenCache(3600, 60);
    let calls = 0;
    const creds = () => {
      calls++;
      return { teamId: "ABCDE12345", keyId: "KEY1234567", privateKeyPem: k.pem };
    };
    const [a, b] = await Promise.all([cache.get(creds), cache.get(creds)]);
    expect(a.token).toBe(b.token);
    expect(calls).toBe(1);
  });
});
