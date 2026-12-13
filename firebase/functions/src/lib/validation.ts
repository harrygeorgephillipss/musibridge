/** Input validation for proxy operations. Everything that reaches a URL path is checked here. */

export class ValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "ValidationError";
  }
}

export type Params = Record<string, unknown>;

export function str(p: Params, key: string, opts: { required?: boolean; max?: number; pattern?: RegExp } = {}): string | undefined {
  const v = p[key];
  if (v === undefined || v === null || v === "") {
    if (opts.required) throw new ValidationError(`'${key}' is required.`);
    return undefined;
  }
  if (typeof v !== "string") throw new ValidationError(`'${key}' must be a string.`);
  const s = v.trim();
  if (opts.required && s.length === 0) throw new ValidationError(`'${key}' is required.`);
  if (opts.max !== undefined && s.length > opts.max) throw new ValidationError(`'${key}' is too long.`);
  if (opts.pattern && !opts.pattern.test(s)) throw new ValidationError(`'${key}' is invalid.`);
  return s;
}

export function reqStr(p: Params, key: string, opts: { max?: number; pattern?: RegExp } = {}): string {
  return str(p, key, { ...opts, required: true }) as string;
}

export function int(p: Params, key: string, def: number, min: number, max: number): number {
  const v = p[key];
  if (v === undefined || v === null) return def;
  if (typeof v !== "number" || !Number.isInteger(v)) throw new ValidationError(`'${key}' must be an integer.`);
  return Math.min(max, Math.max(min, v));
}

export function oneOf<T extends string>(p: Params, key: string, allowed: readonly T[], def?: T): T {
  const v = p[key];
  if (v === undefined || v === null) {
    if (def !== undefined) return def;
    throw new ValidationError(`'${key}' is required.`);
  }
  if (typeof v !== "string" || !(allowed as readonly string[]).includes(v)) {
    throw new ValidationError(`'${key}' must be one of: ${allowed.join(", ")}.`);
  }
  return v as T;
}

export function subsetOf<T extends string>(p: Params, key: string, allowed: readonly T[], def: readonly T[]): T[] {
  const v = p[key];
  if (v === undefined || v === null) return [...def];
  if (!Array.isArray(v) || v.length === 0) throw new ValidationError(`'${key}' must be a non-empty list.`);
  const out: T[] = [];
  for (const item of v) {
    if (typeof item !== "string" || !(allowed as readonly string[]).includes(item)) {
      throw new ValidationError(`'${key}' contains an unsupported value.`);
    }
    if (!out.includes(item as T)) out.push(item as T);
  }
  return out;
}

/** Free-form list of API keywords (views, include, extend). Lower risk: they are only ever query values. */
export function keywordList(p: Params, key: string, maxItems = 12): string[] {
  const v = p[key];
  if (v === undefined || v === null) return [];
  if (!Array.isArray(v) || v.length > maxItems) throw new ValidationError(`'${key}' must be a list of at most ${maxItems} items.`);
  return v.map((item) => {
    if (typeof item !== "string" || !KEYWORD.test(item)) throw new ValidationError(`'${key}' contains an invalid value.`);
    return item;
  });
}

export function idList(p: Params, key: string, maxItems: number): string[] {
  const v = p[key];
  if (!Array.isArray(v) || v.length === 0) throw new ValidationError(`'${key}' must be a non-empty list.`);
  if (v.length > maxItems) throw new ValidationError(`'${key}' may contain at most ${maxItems} ids.`);
  return v.map((item) => {
    if (typeof item !== "string" || !RESOURCE_ID.test(item)) throw new ValidationError(`'${key}' contains an invalid id.`);
    return item;
  });
}

/** Two-letter ISO storefront code, e.g. "in", "us". */
export const STOREFRONT = /^[a-z]{2}$/;
/** Catalogue ids are numeric; playlists "pl.…", stations "ra.…", library "i.…", "l.…", "p.…", "r.…". */
export const RESOURCE_ID = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/;
export const KEYWORD = /^[a-zA-Z][a-zA-Z0-9-]{0,47}$/;
export const LOCALE = /^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$/;
