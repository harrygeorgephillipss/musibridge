/**
 * Token-bucket throttle keyed by Firebase UID. Per function instance, so it
 * bounds bursts from a single client rather than providing a global quota;
 * pair it with the function's maxInstances setting.
 */
export class TokenBucketLimiter {
  private readonly buckets = new Map<string, { tokens: number; updatedAt: number }>();

  constructor(
    private readonly capacity: number,
    private readonly refillPerSecond: number,
    private readonly now: () => number = () => Date.now(),
    private readonly maxKeys = 10_000,
  ) {}

  /** Returns true when the call may proceed. */
  tryRemove(key: string, cost = 1): boolean {
    const t = this.now();
    let b = this.buckets.get(key);
    if (!b) {
      b = { tokens: this.capacity, updatedAt: t };
      if (this.buckets.size >= this.maxKeys) {
        const oldest = this.buckets.keys().next().value;
        if (oldest !== undefined) this.buckets.delete(oldest);
      }
    } else {
      const elapsed = (t - b.updatedAt) / 1000;
      b.tokens = Math.min(this.capacity, b.tokens + elapsed * this.refillPerSecond);
      b.updatedAt = t;
      this.buckets.delete(key);
    }
    this.buckets.set(key, b);
    if (b.tokens < cost) return false;
    b.tokens -= cost;
    return true;
  }
}
