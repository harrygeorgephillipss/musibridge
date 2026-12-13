import { describe, expect, it } from "vitest";
import { buildRequest, nextOffset, toUrl } from "../src/apple/operations.js";

const base = "https://api.music.apple.com";

describe("operation allow-list", () => {
  it("builds a catalogue search", () => {
    const spec = buildRequest("catalog.search", { storefront: "in", term: "A.R. Rahman", types: ["songs", "artists"], limit: 99, topResults: true });
    expect(spec.method).toBe("GET");
    expect(spec.userToken).toBe(false);
    expect(spec.cacheTtlMs).toBeGreaterThan(0);
    expect(toUrl(base, spec)).toBe(
      `${base}/v1/catalog/in/search?term=A.R.%20Rahman&types=songs%2Cartists&limit=25&offset=0&with=topResults`,
    );
  });

  it("rejects unknown operations and raw paths", () => {
    expect(() => buildRequest("GET /v1/me/library/songs", {})).toThrow(/Unknown operation/);
    expect(() => buildRequest("constructor", {})).toThrow(/Unknown operation/);
    expect(() => buildRequest(42, {})).toThrow(/Unknown operation/);
  });

  it("blocks path traversal through ids and storefronts", () => {
    expect(() => buildRequest("catalog.get", { storefront: "in", type: "albums", id: "../../me/library" })).toThrow(/invalid/);
    expect(() => buildRequest("catalog.get", { storefront: "in/../x", type: "albums", id: "1" })).toThrow(/invalid/);
    expect(() => buildRequest("catalog.get", { storefront: "in", type: "users", id: "1" })).toThrow(/must be one of/);
    expect(() => buildRequest("catalog.view", { storefront: "in", type: "artists", id: "1", view: "x/../../y" })).toThrow(/invalid/);
  });

  it("marks personal endpoints as needing the user token and never cacheable", () => {
    for (const op of ["me.storefront", "me.recommendations", "me.recentPlayed", "me.heavyRotation", "me.recentlyAdded"]) {
      const spec = buildRequest(op, {});
      expect(spec.userToken).toBe(true);
      expect(spec.cacheTtlMs).toBe(0);
    }
  });

  it("builds artist views", () => {
    const spec = buildRequest("catalog.get", {
      storefront: "in",
      type: "artists",
      id: "41443470",
      views: ["top-songs", "full-albums", "similar-artists"],
      extend: ["artistBio", "editorialArtwork"],
    });
    expect(toUrl(base, spec)).toBe(
      `${base}/v1/catalog/in/artists/41443470?views=top-songs%2Cfull-albums%2Csimilar-artists&extend=artistBio%2CeditorialArtwork`,
    );
  });

  it("builds charts with genre and regional extras", () => {
    const spec = buildRequest("catalog.charts", { storefront: "in", types: ["songs"], genre: "1263", with: ["cityCharts"] });
    expect(toUrl(base, spec)).toContain("genre=1263");
    expect(toUrl(base, spec)).toContain("with=cityCharts");
  });

  it("builds playlist creation with tracks", () => {
    const spec = buildRequest("me.playlists.create", {
      name: "Road trip",
      description: "Windows down",
      tracks: [{ id: "1440841766", type: "songs" }, { id: "i.abc123", type: "library-songs" }],
    });
    expect(spec.method).toBe("POST");
    expect(spec.path).toBe("/v1/me/library/playlists");
    expect(spec.body).toEqual({
      attributes: { name: "Road trip", description: "Windows down" },
      relationships: { tracks: { data: [{ id: "1440841766", type: "songs" }, { id: "i.abc123", type: "library-songs" }] } },
    });
    expect(() => buildRequest("me.playlists.create", { name: "" })).toThrow(/required/);
    expect(() => buildRequest("me.playlists.addTracks", { playlistId: "p.x", tracks: [] })).toThrow(/1–100/);
  });

  it("builds library add with typed id lists", () => {
    const spec = buildRequest("me.library.add", { songs: ["1", "2"], albums: ["3"] });
    expect(toUrl(base, spec)).toBe(`${base}/v1/me/library?ids%5Bsongs%5D=1%2C2&ids%5Balbums%5D=3`);
    expect(() => buildRequest("me.library.add", {})).toThrow(/at least one/);
  });

  it("only accepts love/dislike ratings", () => {
    const spec = buildRequest("me.ratings.set", { type: "songs", id: "123", value: 1 });
    expect(spec).toMatchObject({ method: "PUT", path: "/v1/me/ratings/songs/123", body: { type: "rating", attributes: { value: 1 } } });
    expect(() => buildRequest("me.ratings.set", { type: "songs", id: "123", value: 5 })).toThrow(/love/);
  });

  it("clamps paging to Apple's limits", () => {
    expect(buildRequest("me.recentPlayed", { limit: 500, offset: -4 }).query).toEqual([["limit", "10"], ["offset", "0"]]);
    expect(() => buildRequest("me.library.list", { type: "songs", limit: 1.5 })).toThrow(/integer/);
  });

  it("parses Apple's next links into offsets", () => {
    expect(nextOffset("/v1/me/library/songs?offset=100")).toBe(100);
    expect(nextOffset("/v1/catalog/in/search?term=x&offset=25&types=songs")).toBe(25);
    expect(nextOffset(undefined)).toBeNull();
  });
});
