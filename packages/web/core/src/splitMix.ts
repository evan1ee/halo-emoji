/**
 * Exact 64-bit SplitMix PRNG matching iOS `EffectScript.swift` (`SplitMix`).
 * Uses BigInt masked to 64-bit unsigned arithmetic so a given `seed` produces
 * the identical random stream on iOS and Web.
 */
const MASK64 = 0xffff_ffff_ffff_ffffn;
const GAMMA = 0x9e37_79b9_7f4a_7c15n;
const MUL1 = 0xbf58_476d_1ce4_e5b9n;
const MUL2 = 0x94d0_49bb_1331_11ebn;
const INV_2_53 = 1 / 9007199254740992; // 1 / (2^53)

export class SplitMix {
  private state: bigint;

  constructor(seed: bigint) {
    this.state = seed & MASK64;
  }

  next(): bigint {
    this.state = (this.state + GAMMA) & MASK64;
    let value = this.state;
    value = ((value ^ (value >> 30n)) * MUL1) & MASK64;
    value = ((value ^ (value >> 27n)) * MUL2) & MASK64;
    return (value ^ (value >> 31n)) & MASK64;
  }

  /** Double in [0, 1) matching Swift `Double(random.next() >> 11) / Double(UInt64(1) << 53)`. */
  unit(): number {
    return Number(this.next() >> 11n) * INV_2_53;
  }

  range(low: number, high: number): number {
    return low + (high - low) * this.unit();
  }

  chance(probability: number): boolean {
    return this.unit() < probability;
  }

  pick<T>(values: readonly T[]): T {
    const idx = Number(this.next() % BigInt(values.length));
    return values[idx]!;
  }

  nextMod(mod: number): number {
    return Number(this.next() % BigInt(mod));
  }
}
