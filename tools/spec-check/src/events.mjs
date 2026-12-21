// Which event waits for what (S20). Mirrors `EventGraph` in packages/ios/Sources/HaloFXCore/EffectRecipeV5+Events.swift:
// both read the expanded recipe, so both refuse the same loops. An event's time and its place are separate questions: an
// action's time never depends on where its characters are, so a character may be keyed by the event of its own action. And an
// action that starts when something happens changes nothing before it happens, so a character may react to a wave reaching it.

const isObject = (v) => !!v && typeof v === 'object' && !Array.isArray(v);
const list = (v) => (Array.isArray(v) ? v : []);

/** Actions that also move their target. Mirrors `InteractionActionKind.movesTarget`. */
const MOVES_TARGET = new Set(['absorb', 'merge', 'carry', 'throw'].map((k) => `interaction.action.${k}`));

/** The attractors that announce a capture, with the block that holds them. */
const announced = (forces) => list(forces?.attractors).filter((a) => a.emits).map((a) => a.emits);

export function eventGraph(recipe) {
  const visual = recipe.visual ?? {};
  const edges = new Map(); // node -> Set(node)
  const producers = new Map(); // event -> path
  const duplicates = [];
  const world = new Set();
  const later = new Set(); // Edges that only matter after the event they wait for: `pose:a>time:b`.
  const link = (node, to) => { if (!edges.has(node)) edges.set(node, new Set()); for (const n of to) edges.get(node).add(n); };
  const refs = (value, out = []) => {
    if (Array.isArray(value)) value.forEach((v) => refs(v, out));
    else if (isObject(value)) for (const [key, v] of Object.entries(value)) {
      if (key === 'params') continue;
      if (key === 'on' && typeof v === 'string') out.push(`time:${v}`);
      else if (key === 'event' && typeof v === 'string') out.push(`place:${v}`, `time:${v}`);
      else if (key === 'character' && typeof v === 'string') out.push(`pose:${v}`);
      else if (key === 'collides' && Array.isArray(v)) out.push(...v.filter((id) => typeof id === 'string').map((id) => `collider:${id}`));
      else if (key === 'forceField' && typeof v === 'string') out.push(`field:${v}`);
      else if (key === 'ref' && typeof v === 'string') out.push(`curve:${v}`);
      else refs(v, out);
    }
    return out;
  };
  const produce = (event, path, { time = [], place = [], action = false }) => {
    if (producers.has(event) && !(action && producers.get(event).action)) duplicates.push({ event, path });
    producers.set(event, { path, action });
    link(`time:${event}`, time);
    link(`place:${event}`, [`time:${event}`, ...place]);
  };
  /** An event only running the show can time: its time and place both hang on everything its block reads. */
  const observe = (event, path, deps) => { produce(event, path, { time: deps, place: deps }); world.add(event); };

  /** A key that waits for an event also bends the way there, before it; so does an action that starts ahead of it. */
  const keyed = new Set(list(recipe.characters).flatMap((ch) => refs({ start: ch.start, keyframes: ch.keyframes }).map((t) => `pose:${ch.id}>${t}`)));
  const cast = (act) => [act.actor, act.target, ...list(act.actors)].filter(Boolean);
  const moves = (act) => [act.actor, ...list(act.actors), ...(MOVES_TARGET.has(act.kind) ? [act.target] : [])].filter(Boolean);
  for (const act of list(recipe.actions)) if (act.start?.offset < 0) for (const c of moves(act)) for (const t of refs(act.start)) keyed.add(`pose:${c}>${t}`);
  list(recipe.actions).forEach((act, i) => {
    const time = refs(act.start), place = cast(act).map((c) => `pose:${c}`), path = `/actions/${i}`;
    const names = new Set([...(act.id ? ['start', 'peak', 'end'].map((e) => `${act.id}.${e}`) : []), ...(act.emits ? [act.emits] : [])]);
    for (const event of names) produce(event, path, { time, place, action: true });
    for (const c of moves(act)) {
      for (const t of time) if (!keyed.has(`pose:${c}>${t}`)) later.add(`pose:${c}>${t}`);
      link(`pose:${c}`, [...time, ...[...cast(act), act.from].filter((o) => o && o !== c).map((o) => `pose:${o}`)]);
    }
  });
  list(recipe.characters).forEach((ch, i) => {
    link(`pose:${ch.id}`, refs({ start: ch.start, keyframes: ch.keyframes }));
    list(ch.keyframes).forEach((key, k) => { if (key.emits) produce(key.emits, `/characters/${i}/keyframes/${k}`, { time: refs(key.t), place: [`pose:${ch.id}`] }); });
  });
  list(recipe.fx).forEach((fx, i) => { if (fx.emits) produce(fx.emits, `/fx/${i}`, { time: refs(fx.start), place: refs(fx.at) }); });

  list(visual.forceFields).forEach((field) => link(`field:${field.id}`, refs({ anchor: field.anchor, strength: field.strength })));
  list(visual.colliders).forEach((solid) => link(`collider:${solid.id}`, refs(solid)));
  for (const chain of list(visual.chains)) {
    // Who hangs on a chain is wherever the chain is. Being let go or pushed changes nothing before it happens.
    if (!chain.carries) continue;
    const pose = `pose:${chain.carries.character}`;
    for (const t of [...refs({ release: chain.release }), ...list(chain.pushes).flatMap((push) => refs({ t: push.t }))]) if (!keyed.has(`${pose}>${t}`)) later.add(`${pose}>${t}`);
    link(pose, refs(chain).filter((n) => n !== pose));
  }
  for (const block of [...list(visual.passes), ...list(visual.shapes)]) if (block.name) link(`curve:${block.name}`, refs(block.shape ? block.size : block.radius));
  list(visual.layers).forEach((layer, i) => { if (layer.motion?.emits) observe(layer.motion.emits, `/visual/layers/${i}`, refs(layer)); });
  list(visual.forceFields).forEach((field, i) => {
    const users = list(visual.layers).map((l) => refs(l)).filter((r) => r.includes(`field:${field.id}`)).flat();
    for (const event of announced(field)) observe(event, `/visual/forceFields/${i}`, [`field:${field.id}`, ...users]);
  });
  list(visual.colliders).forEach((solid, i) => {
    if (!solid.emits) return;
    const node = `collider:${solid.id}`;
    const users = [...list(visual.layers), ...list(visual.liquids)].map((l) => refs(l)).filter((r) => r.includes(node)).flat();
    observe(solid.emits, `/visual/colliders/${i}`, [node, ...users]);
  });
  for (const [key, forces] of [['fields', (b) => b], ['shapes', (b) => b.then], ['environment', (b) => b.then]]) {
    list(visual[key]).forEach((block, i) => { for (const event of announced(forces(block))) observe(event, `/visual/${key}/${i}`, refs(block)); });
  }
  list(visual.passes).forEach((pass, i) => {
    if (!pass.emits) return;
    for (const ch of list(recipe.characters)) observe(`${pass.emits}.${ch.id}`, `/visual/passes/${i}`, [...refs(pass), `pose:${ch.id}`]);
  });

  /** Everything that has to be known before `node`, directly or through others (itself only when it is in a loop). */
  const reach = (node) => {
    const before = (n) => [...(edges.get(n) ?? [])].filter((to) => !later.has(`${n}>${to}`));
    const seen = new Set(), stack = before(node);
    while (stack.length) { const next = stack.pop(); if (!seen.has(next)) { seen.add(next); stack.push(...before(next)); } }
    return seen;
  };
  const loops = [...producers].filter(([event]) => [`time:${event}`, `place:${event}`].some((n) => reach(n).has(n))).map(([event, { path }]) => ({ event, path }));
  return { events: new Set(producers.keys()), world, duplicates, loops };
}
