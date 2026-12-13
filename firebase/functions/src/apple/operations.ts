import {
  idList,
  int,
  keywordList,
  LOCALE,
  oneOf,
  Params,
  reqStr,
  RESOURCE_ID,
  str,
  STOREFRONT,
  subsetOf,
  ValidationError,
} from "../lib/validation.js";

/**
 * Allow-list of Apple Music API operations the app may perform through the proxy.
 *
 * The client never sends a raw URL. It names an operation and its parameters;
 * this module turns that into exactly one Apple Music API request. Anything not
 * listed here cannot be reached through Mochy's backend.
 *
 * Endpoints follow the public Apple Music API reference:
 * https://developer.apple.com/documentation/applemusicapi
 */

export type HttpMethod = "GET" | "POST" | "PUT" | "DELETE";

export interface RequestSpec {
  method: HttpMethod;
  /** Path under https://api.music.apple.com, already percent-encoded. */
  path: string;
  query: [string, string][];
  body?: unknown;
  /** Whether the Music User Token must accompany the request. */
  userToken: boolean;
  /** Cache lifetime for public catalogue GETs. 0 = never cache. */
  cacheTtlMs: number;
}

const MIN = 60_000;

const CATALOG_TYPES = ["songs", "albums", "artists", "playlists", "stations", "activities", "curators", "apple-curators", "genres"] as const;
const SEARCH_TYPES = ["songs", "albums", "artists", "playlists", "stations"] as const;
const CHART_TYPES = ["songs", "albums", "playlists"] as const;
const CHART_WITH = ["cityCharts", "dailyGlobalTopCharts"] as const;
const CATALOG_RELATIONSHIPS = ["tracks", "albums", "artists", "playlists", "genres", "station", "curator"] as const;
const LIBRARY_TYPES = ["songs", "albums", "artists", "playlists"] as const;
const LIBRARY_RELATIONSHIPS = ["tracks", "albums", "artists", "catalog"] as const;
const LIBRARY_SEARCH_TYPES = ["library-songs", "library-albums", "library-artists", "library-playlists"] as const;
const RATING_TYPES = ["songs", "albums", "playlists", "library-songs", "library-albums", "library-playlists"] as const;
const ADDABLE_TYPES = ["songs", "albums", "playlists"] as const;
const PLAYLIST_TRACK_TYPES = ["songs", "library-songs"] as const;

const enc = encodeURIComponent;

function storefront(p: Params): string {
  return reqStr(p, "storefront", { pattern: STOREFRONT });
}

function id(p: Params, key = "id"): string {
  return reqStr(p, key, { pattern: RESOURCE_ID });
}

function common(p: Params, q: [string, string][]): [string, string][] {
  const l = str(p, "l", { pattern: LOCALE, max: 20 });
  if (l) q.push(["l", l]);
  const include = keywordList(p, "include");
  if (include.length) q.push(["include", include.join(",")]);
  const extend = keywordList(p, "extend");
  if (extend.length) q.push(["extend", extend.join(",")]);
  return q;
}

function page(p: Params, def: number, max: number): [string, string][] {
  return [
    ["limit", String(int(p, "limit", def, 1, max))],
    ["offset", String(int(p, "offset", 0, 0, 10_000))],
  ];
}

type Builder = (p: Params) => RequestSpec;

const get = (path: string, query: [string, string][], userToken: boolean, cacheTtlMs: number): RequestSpec => ({
  method: "GET",
  path,
  query,
  userToken,
  cacheTtlMs: userToken ? 0 : cacheTtlMs,
});

export const OPERATIONS: Record<string, Builder> = {
  // ───────────── Catalogue (developer token only; cacheable) ─────────────

  "catalog.search": (p) => {
    const term = reqStr(p, "term", { max: 200 });
    const types = subsetOf(p, "types", SEARCH_TYPES, ["songs", "albums", "artists", "playlists"]);
    const q: [string, string][] = [["term", term], ["types", types.join(",")], ...page(p, 25, 25)];
    if (p["topResults"] === true) q.push(["with", "topResults"]);
    return get(`/v1/catalog/${storefront(p)}/search`, common(p, q), false, 5 * MIN);
  },

  "catalog.searchSuggestions": (p) => {
    const term = reqStr(p, "term", { max: 200 });
    const kinds = subsetOf(p, "kinds", ["terms", "topResults"] as const, ["terms"]);
    const q: [string, string][] = [["term", term], ["kinds", kinds.join(",")], ["limit", String(int(p, "limit", 10, 1, 10))]];
    if (kinds.includes("topResults")) {
      q.push(["types", subsetOf(p, "types", SEARCH_TYPES, ["songs", "albums", "artists", "playlists"]).join(",")]);
    }
    return get(`/v1/catalog/${storefront(p)}/search/suggestions`, common(p, q), false, 10 * MIN);
  },

  "catalog.charts": (p) => {
    const types = subsetOf(p, "types", CHART_TYPES, ["songs", "albums", "playlists"]);
    const q: [string, string][] = [["types", types.join(",")], ...page(p, 25, 50)];
    const genre = str(p, "genre", { pattern: /^[0-9]{1,10}$/ });
    if (genre) q.push(["genre", genre]);
    const chart = str(p, "chart", { pattern: /^[a-z-]{1,40}$/ });
    if (chart) q.push(["chart", chart]);
    if (p["with"] !== undefined) q.push(["with", subsetOf(p, "with", CHART_WITH, []).join(",")]);
    return get(`/v1/catalog/${storefront(p)}/charts`, common(p, q), false, 30 * MIN);
  },

  "catalog.genres": (p) => get(`/v1/catalog/${storefront(p)}/genres`, common(p, page(p, 100, 200)), false, 6 * 60 * MIN),

  "catalog.activities": (p) =>
    get(`/v1/catalog/${storefront(p)}/activities`, common(p, page(p, 25, 25)), false, 6 * 60 * MIN),

  "catalog.liveRadio": (p) =>
    get(
      `/v1/catalog/${storefront(p)}/stations`,
      common(p, [["filter[featured]", "apple-music-live-radio"]]),
      false,
      30 * MIN,
    ),

  "catalog.get": (p) => {
    const type = oneOf(p, "type", CATALOG_TYPES);
    const q: [string, string][] = [];
    const views = keywordList(p, "views");
    if (views.length) q.push(["views", views.join(",")]);
    return get(`/v1/catalog/${storefront(p)}/${type}/${enc(id(p))}`, common(p, q), false, 30 * MIN);
  },

  "catalog.getMany": (p) => {
    const type = oneOf(p, "type", CATALOG_TYPES);
    const ids = idList(p, "ids", 100);
    return get(`/v1/catalog/${storefront(p)}/${type}`, common(p, [["ids", ids.join(",")]]), false, 30 * MIN);
  },

  "catalog.view": (p) => {
    const type = oneOf(p, "type", ["artists", "albums", "playlists"] as const);
    const view = reqStr(p, "view", { pattern: /^[a-z][a-z-]{0,47}$/ });
    return get(`/v1/catalog/${storefront(p)}/${type}/${enc(id(p))}/view/${view}`, common(p, page(p, 25, 100)), false, 30 * MIN);
  },

  "catalog.relationship": (p) => {
    const type = oneOf(p, "type", CATALOG_TYPES);
    const rel = oneOf(p, "relationship", CATALOG_RELATIONSHIPS);
    return get(`/v1/catalog/${storefront(p)}/${type}/${enc(id(p))}/${rel}`, common(p, page(p, 100, 300)), false, 30 * MIN);
  },

  // ───────────── Personal (Music User Token required; never cached) ─────────────

  "me.storefront": (p) => get(`/v1/me/storefront`, common(p, []), true, 0),

  "me.recommendations": (p) => get(`/v1/me/recommendations`, common(p, page(p, 10, 30)), true, 0),

  "me.recentPlayed": (p) => get(`/v1/me/recent/played`, common(p, page(p, 10, 10)), true, 0),

  "me.recentTracks": (p) =>
    get(`/v1/me/recent/played/tracks`, common(p, [["types", "songs,library-songs"], ...page(p, 30, 30)]), true, 0),

  "me.recentStations": (p) => get(`/v1/me/recent/radio-stations`, common(p, page(p, 10, 10)), true, 0),

  "me.heavyRotation": (p) => get(`/v1/me/history/heavy-rotation`, common(p, page(p, 10, 10)), true, 0),

  "me.recentlyAdded": (p) => get(`/v1/me/library/recently-added`, common(p, page(p, 25, 25)), true, 0),

  "me.library.list": (p) => {
    const type = oneOf(p, "type", LIBRARY_TYPES);
    return get(`/v1/me/library/${type}`, common(p, page(p, 100, 100)), true, 0);
  },

  "me.library.get": (p) => {
    const type = oneOf(p, "type", LIBRARY_TYPES);
    return get(`/v1/me/library/${type}/${enc(id(p))}`, common(p, []), true, 0);
  },

  "me.library.relationship": (p) => {
    const type = oneOf(p, "type", LIBRARY_TYPES);
    const rel = oneOf(p, "relationship", LIBRARY_RELATIONSHIPS);
    return get(`/v1/me/library/${type}/${enc(id(p))}/${rel}`, common(p, page(p, 100, 100)), true, 0);
  },

  "me.library.search": (p) => {
    const term = reqStr(p, "term", { max: 200 });
    const types = subsetOf(p, "types", LIBRARY_SEARCH_TYPES, [...LIBRARY_SEARCH_TYPES]);
    return get(`/v1/me/library/search`, common(p, [["term", term], ["types", types.join(",")], ...page(p, 25, 25)]), true, 0);
  },

  "me.library.add": (p) => {
    const q: [string, string][] = [];
    for (const t of ADDABLE_TYPES) {
      if (p[t] !== undefined) q.push([`ids[${t}]`, idList(p, t, 100).join(",")]);
    }
    if (q.length === 0) throw new ValidationError("Provide at least one of: songs, albums, playlists.");
    return { method: "POST", path: `/v1/me/library`, query: q, userToken: true, cacheTtlMs: 0 };
  },

  "me.playlists.create": (p) => {
    const name = reqStr(p, "name", { max: 100 });
    const description = str(p, "description", { max: 300 });
    const tracks = playlistTracks(p, false);
    const body: Record<string, unknown> = {
      attributes: description ? { name, description } : { name },
    };
    if (tracks.length) body["relationships"] = { tracks: { data: tracks } };
    return { method: "POST", path: `/v1/me/library/playlists`, query: [], body, userToken: true, cacheTtlMs: 0 };
  },

  "me.playlists.addTracks": (p) => ({
    method: "POST",
    path: `/v1/me/library/playlists/${enc(id(p, "playlistId"))}/tracks`,
    query: [],
    body: { data: playlistTracks(p, true) },
    userToken: true,
    cacheTtlMs: 0,
  }),

  "me.ratings.get": (p) => {
    const type = oneOf(p, "type", RATING_TYPES);
    return get(`/v1/me/ratings/${type}`, [["ids", idList(p, "ids", 100).join(",")]], true, 0);
  },

  "me.ratings.set": (p) => {
    const type = oneOf(p, "type", RATING_TYPES);
    const value = p["value"];
    if (value !== 1 && value !== -1) throw new ValidationError("'value' must be 1 (love) or -1 (dislike).");
    return {
      method: "PUT",
      path: `/v1/me/ratings/${type}/${enc(id(p))}`,
      query: [],
      body: { type: "rating", attributes: { value } },
      userToken: true,
      cacheTtlMs: 0,
    };
  },

  "me.ratings.delete": (p) => {
    const type = oneOf(p, "type", RATING_TYPES);
    return { method: "DELETE", path: `/v1/me/ratings/${type}/${enc(id(p))}`, query: [], userToken: true, cacheTtlMs: 0 };
  },
};

function playlistTracks(p: Params, required: boolean): { id: string; type: string }[] {
  const v = p["tracks"];
  if (v === undefined || v === null) {
    if (required) throw new ValidationError("'tracks' is required.");
    return [];
  }
  if (!Array.isArray(v) || (required && v.length === 0) || v.length > 100) {
    throw new ValidationError("'tracks' must be a list of 1–100 items.");
  }
  return v.map((t) => {
    if (typeof t !== "object" || t === null) throw new ValidationError("'tracks' contains an invalid item.");
    const item = t as Params;
    return { id: id(item), type: oneOf(item, "type", PLAYLIST_TRACK_TYPES) };
  });
}

export function buildRequest(op: unknown, params: unknown): RequestSpec {
  if (typeof op !== "string" || !Object.prototype.hasOwnProperty.call(OPERATIONS, op)) {
    throw new ValidationError("Unknown operation.");
  }
  const p: Params = params && typeof params === "object" && !Array.isArray(params) ? (params as Params) : {};
  return OPERATIONS[op](p);
}

export function toUrl(base: string, spec: RequestSpec): string {
  const qs = spec.query.map(([k, v]) => `${enc(k)}=${enc(v)}`).join("&");
  return `${base}${spec.path}${qs ? `?${qs}` : ""}`;
}

/** Apple returns `next` as a relative URL; expose the offset so clients can page. */
export function nextOffset(next: unknown): number | null {
  if (typeof next !== "string") return null;
  const m = /[?&]offset=([0-9]+)/.exec(next);
  return m ? Number(m[1]) : null;
}
