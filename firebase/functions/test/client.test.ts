import { describe, expect, it, vi } from "vitest";
import { HttpsError } from "firebase-functions/https";
import { AppleClientDeps, executeAppleRequest, FetchLike } from "../src/apple/client.js";
import { buildRequest } from "../src/apple/operations.js";
import { handleApiCall, handleDeveloperToken } from "../src/apple/handlers.js";
import { TokenBucketLimiter } from "../src/lib/rateLimiter.js";
import { TtlLruCache } from "../src/lib/ttlCache.js";

function res(status: number, body?: unknown) {
  return { status, headers: { get: () => null }, text: async () => (body === undefined ? "" : JSON.stringify(body)) };
}

function deps(fetch: FetchLike, extra: Partial<AppleClientDeps> = {}): AppleClientDeps {
  return { fetch, developerToken: async () => "DEV", cache: new TtlLruCache(10), ...extra };
}

describe("Apple client", () => {
  it("sends the developer token, and the user token only for /v1/me", async () => {
    const fetch = vi.fn<FetchLike>(async () => res(200, { data: [] }));
    await executeAppleRequest(deps(fetch), buildRequest("catalog.genres", { storefront: "in" }), "USER");
    expect(fetch.mock.calls[0][1].headers).toEqual({ Authorization: "Bearer DEV", Accept: "application/json" });
    await executeAppleRequest(deps(fetch), buildRequest("me.storefront", {}), "USER");
    expect(fetch.mock.calls[1][1].headers["Music-User-Token"]).toBe("USER");
  });

  it("caches catalogue GETs but never personal responses", async () => {
    const fetch = vi.fn<FetchLike>(async () => res(200, { data: [1] }));
    const d = deps(fetch);
    const a = await executeAppleRequest(d, buildRequest("catalog.genres", { storefront: "in" }), undefined);
    const b = await executeAppleRequest(d, buildRequest("catalog.genres", { storefront: "in" }), undefined);
    expect(a.cached).toBe(false);
    expect(b.cached).toBe(true);
    expect(fetch).toHaveBeenCalledTimes(1);
    await executeAppleRequest(d, buildRequest("me.recommendations", {}), "U");
    await executeAppleRequest(d, buildRequest("me.recommendations", {}), "U");
    expect(fetch).toHaveBeenCalledTimes(3);
  });

  it("maps a personal 403 to music_user_token_invalid", async () => {
    const fetch = vi.fn<FetchLike>(async () => res(403, { errors: [{ status: "403", code: "40300", title: "Forbidden" }] }));
    await expect(executeAppleRequest(deps(fetch), buildRequest("me.storefront", {}), "U")).rejects.toMatchObject({
      reason: "music_user_token_invalid",
      httpStatus: 403,
    });
  });

  it("clears the developer token when Apple rejects it", async () => {
    const onRejected = vi.fn();
    const fetch = vi.fn<FetchLike>(async () => res(401));
    await expect(
      executeAppleRequest(deps(fetch, { onDeveloperTokenRejected: onRejected }), buildRequest("catalog.genres", { storefront: "in" }), undefined),
    ).rejects.toMatchObject({ reason: "developer_token_rejected" });
    expect(onRejected).toHaveBeenCalled();
  });

  it("retries GETs once on 5xx, never retries writes", async () => {
    const fetch = vi.fn<FetchLike>().mockResolvedValueOnce(res(503)).mockResolvedValueOnce(res(200, { data: [] }));
    await expect(executeAppleRequest(deps(fetch), buildRequest("catalog.genres", { storefront: "in" }), undefined)).resolves.toMatchObject({ status: 200 });
    const write = vi.fn<FetchLike>(async () => res(503));
    await expect(
      executeAppleRequest(deps(write), buildRequest("me.playlists.create", { name: "x" }), "U"),
    ).rejects.toMatchObject({ reason: "apple_unavailable" });
    expect(write).toHaveBeenCalledTimes(1);
  });

  it("returns empty bodies for 201/204 writes and the next page offset", async () => {
    const fetch = vi.fn<FetchLike>().mockResolvedValueOnce(res(204)).mockResolvedValueOnce(res(200, { data: [], next: "/v1/me/library/songs?offset=100" }));
    expect((await executeAppleRequest(deps(fetch), buildRequest("me.ratings.delete", { type: "songs", id: "1" }), "U")).body).toBeNull();
    expect((await executeAppleRequest(deps(fetch), buildRequest("me.library.list", { type: "songs" }), "U")).nextOffset).toBe(100);
  });

  it("refuses personal requests without a user token before calling Apple", async () => {
    const fetch = vi.fn<FetchLike>();
    await expect(executeAppleRequest(deps(fetch), buildRequest("me.storefront", {}), undefined)).rejects.toMatchObject({ reason: "music_user_token_invalid" });
    expect(fetch).not.toHaveBeenCalled();
  });
});

describe("callable handlers", () => {
  const limiter = () => new TokenBucketLimiter(2, 0);

  it("requires Firebase Auth", async () => {
    await expect(handleApiCall({ uid: undefined }, { op: "catalog.genres" }, deps(vi.fn()), limiter())).rejects.toMatchObject({ code: "unauthenticated" });
    await expect(handleDeveloperToken({ uid: undefined }, async () => ({ token: "t", issuedAt: 0, expiresAt: 1 }))).rejects.toBeInstanceOf(HttpsError);
  });

  it("throttles per user", async () => {
    const l = limiter();
    const d = deps(vi.fn<FetchLike>(async () => res(200, { data: [] })));
    const call = () => handleApiCall({ uid: "u1" }, { op: "catalog.genres", params: { storefront: "in" } }, d, l);
    await call();
    await call();
    await expect(call()).rejects.toMatchObject({ code: "resource-exhausted" });
  });

  it("maps validation and Apple errors to HttpsError codes", async () => {
    await expect(handleApiCall({ uid: "u" }, { op: "nope" }, deps(vi.fn()), limiter())).rejects.toMatchObject({ code: "invalid-argument" });
    const d = deps(vi.fn<FetchLike>(async () => res(404, { errors: [{ detail: "Resource Not Found" }] })));
    await expect(
      handleApiCall({ uid: "u" }, { op: "catalog.get", params: { storefront: "in", type: "albums", id: "1" } }, d, limiter()),
    ).rejects.toMatchObject({ code: "not-found", details: { reason: "not_found" } });
  });

  it("does not forward the user token to catalogue endpoints", async () => {
    const fetch = vi.fn<FetchLike>(async () => res(200, { data: [] }));
    await handleApiCall({ uid: "u" }, { op: "catalog.genres", params: { storefront: "in" }, musicUserToken: "SECRET" }, deps(fetch), limiter());
    expect(JSON.stringify(fetch.mock.calls[0])).not.toContain("SECRET");
  });

  it("hides credential errors behind a generic message", async () => {
    await expect(
      handleDeveloperToken({ uid: "u" }, async () => {
        throw new Error("APPLE_PRIVATE_KEY=-----BEGIN PRIVATE KEY----- leaked?");
      }),
    ).rejects.toMatchObject({ code: "failed-precondition", message: "Apple Music credentials are not configured on the server." });
  });
});

describe("limiter and cache", () => {
  it("refills tokens over time", () => {
    let now = 0;
    const l = new TokenBucketLimiter(1, 1, () => now);
    expect(l.tryRemove("a")).toBe(true);
    expect(l.tryRemove("a")).toBe(false);
    now = 1000;
    expect(l.tryRemove("a")).toBe(true);
  });

  it("expires and evicts cache entries", () => {
    let now = 0;
    const c = new TtlLruCache<number>(2, () => now);
    c.set("a", 1, 100);
    c.set("b", 2, 100);
    c.get("a");
    c.set("c", 3, 100); // evicts least-recently used "b"
    expect(c.get("b")).toBeUndefined();
    expect(c.get("a")).toBe(1);
    now = 200;
    expect(c.get("a")).toBeUndefined();
  });
});
