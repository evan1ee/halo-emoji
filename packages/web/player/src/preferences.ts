// The reader's choices, kept on this device. What they mean for a show is decided by the engine
// (ExperiencePreferenceResolver), not here. Sound is deliberately not kept: it is off on every visit (sound.ts).

/** In the order of the engine's `VisualLevel`. */
export const VISUAL_LEVELS = ["subtle", "balanced", "full"] as const;
export type Preferences = { reduceMotion: boolean; visual: (typeof VISUAL_LEVELS)[number] };

const KEY = "halo.preferences";
type Store = Pick<Storage, "getItem" | "setItem">;

export function loadPreferences(store: Store): Preferences {
  let saved: Partial<Preferences> = {};
  try {
    saved = JSON.parse(store.getItem(KEY) ?? "{}") ?? {};
  } catch {
    // Unreadable or blocked storage: the defaults.
  }
  return {
    reduceMotion: saved.reduceMotion === true,
    visual: VISUAL_LEVELS.find((level) => level === saved.visual) ?? "full",
  };
}

export function savePreferences(store: Store, preferences: Preferences) {
  try {
    store.setItem(KEY, JSON.stringify(preferences));
  } catch {
    // Blocked or full storage: the choice lasts for this visit.
  }
}

/** The system's setting or the reader's own: either one is enough. */
export const wantsStill = (preferences: Preferences, systemReducesMotion: boolean) =>
  systemReducesMotion || preferences.reduceMotion;

export const visualIndex = (level: Preferences["visual"]) => VISUAL_LEVELS.indexOf(level);
