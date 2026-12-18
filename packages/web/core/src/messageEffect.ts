/**
 * One send = one seed = one performance (ADR-0031): a Halo Emoji message's effect data — the `data` of Halo's
 * `express.effect` envelope (version 1) — matching iOS `EffectSeed.swift` (`EffectSeed`, `HaloEmojiMessageEffect`) byte
 * for byte, proven by spec/conformance/send_seed_v1.json.
 *
 *     { "effect": "heart_explosion", "seed": 2718281828, "variation": 2, "intensity": 3, "text": "…" }
 *
 * The core never draws entropy (ADR-0015, web-core guard): the app draws 4 random bytes when the user sends, with the Web
 * Crypto API, and passes them to `newSend`. Every client then derives the whole show from the seed and the variation
 * version in the message; no client draws its own randomness and no server is involved.
 */
import { VARIATION_VERSION } from './experienceCore.ts';

const MASK64 = 0xffff_ffff_ffff_ffffn;
const FNV_OFFSET = 0xcbf2_9ce4_8422_2325n;
const FNV_PRIME = 0x0000_0100_0000_01b3n;

/** The largest seed on the wire: Halo's `express.effect` v1 `seed` is a 32-bit unsigned JSON number; anything else is no seed. */
export const MAX_WIRE_SEED = 0xffff_ffff;

/** Halo's wire intensity: 1 subtle, 2 normal (left out of the data), 3 epic. */
export type WireIntensity = 1 | 2 | 3;

/** A Halo Emoji message's effect data. */
export interface MessageEffect {
  /** The effect's catalogue id (with a custom recipe, the id it plays as). */
  effect: string;
  /** The send's seed. A new send's is 32 bits; one derived from an event id is 64. */
  seed: bigint;
  /** The variation derivation the show is built with; a message replays with exactly this version (absent on the wire: 1). */
  variation: number;
  intensity: WireIntensity;
  text?: string;
}

/** A seed from 4 bytes of entropy, big-endian (the app supplies them: `crypto.getRandomValues(new Uint8Array(4))`). */
export function seedFromBytes(bytes: Uint8Array): bigint {
  if (bytes.length < 4) throw new RangeError('a seed needs 4 bytes of entropy');
  let seed = 0n;
  for (let i = 0; i < 4; i++) seed = (seed << 8n) | BigInt(bytes[i]!);
  return seed;
}

/**
 * The seed of a message whose effect data carries none (or an unreadable one): FNV-1a 64 of its Matrix event id's UTF-8
 * bytes, exactly Halo's `EffectModule.seed(of:eventID:)` and Web `fnv1a64`. Every device sees the same event id.
 */
export function seedFromEventId(eventId: string): bigint {
  let hash = FNV_OFFSET;
  for (const byte of new TextEncoder().encode(eventId)) {
    hash ^= BigInt(byte);
    hash = (hash * FNV_PRIME) & MASK64;
  }
  return hash;
}

/** A seed from a decoded JSON value: an integral number from 0 to 2^32 − 1, as every Halo client reads it; else null. */
function readSeed(value: unknown): bigint | null {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= MAX_WIRE_SEED ? BigInt(value) : null;
}

/** The intensity of a wire value, clamped to 1…3 like Halo's `EffectIntensity(wire:)`; anything else is normal. */
function readIntensity(value: unknown): WireIntensity {
  if (typeof value !== 'number' || !Number.isInteger(value)) return 2;
  return Math.min(Math.max(value, 1), 3) as WireIntensity;
}

/** A new send of `effect`: the seed from the app's 4 bytes of entropy, and this core's variation version. */
export function newSend(effect: string, entropy: Uint8Array, options: { intensity?: WireIntensity; text?: string } = {}): MessageEffect {
  const out: MessageEffect = { effect, seed: seedFromBytes(entropy), variation: VARIATION_VERSION, intensity: options.intensity ?? 2 };
  if (options.text !== undefined) out.text = options.text;
  return out;
}

/** The effect data as a JSON object, merged over `content` (other keys, such as ADR-0013's `recipe`, are kept). */
export function writeMessageEffect(message: MessageEffect, content: Record<string, unknown> = {}): Record<string, unknown> {
  if (message.seed < 0n || message.seed > BigInt(MAX_WIRE_SEED)) throw new RangeError('express.effect seeds are 32-bit');
  const out: Record<string, unknown> = { ...content, effect: message.effect, seed: Number(message.seed), variation: message.variation };
  if (message.intensity === 2) delete out.intensity;
  else out.intensity = message.intensity;
  if (message.text !== undefined) out.text = message.text;
  else delete out.text;
  return out;
}

/** Canonical JSON (sorted keys), byte-identical to iOS `HaloEmojiMessageEffect.jsonData()`. */
export function encodeMessageEffect(message: MessageEffect): string {
  const content = writeMessageEffect(message);
  return JSON.stringify(Object.fromEntries(Object.keys(content).sort().map((key) => [key, content[key]])));
}

/**
 * Reads effect data. `eventId` (the Matrix event id) supplies the seed when the data carries none or an unreadable one, so
 * every device still agrees. Null without an effect id, or without either a seed or an event id.
 */
export function readMessageEffect(content: Record<string, unknown>, eventId?: string): MessageEffect | null {
  const effect = content.effect;
  if (typeof effect !== 'string' || effect.length === 0) return null;
  const seed = readSeed(content.seed) ?? (eventId !== undefined ? seedFromEventId(eventId) : null);
  if (seed === null) return null;
  const v = content.variation;
  // No `variation`: the message predates version 2, so it plays as it always did.
  const variation = typeof v === 'number' && Number.isInteger(v) && v >= 1 && v <= 1_000_000 ? v : 1;
  const out: MessageEffect = { effect, seed, variation, intensity: readIntensity(content.intensity) };
  if (typeof content.text === 'string') out.text = content.text;
  return out;
}

export function decodeMessageEffect(json: string, eventId?: string): MessageEffect | null {
  let object: unknown;
  try {
    object = JSON.parse(json);
  } catch {
    return null;
  }
  return object !== null && typeof object === 'object' && !Array.isArray(object)
    ? readMessageEffect(object as Record<string, unknown>, eventId)
    : null;
}
