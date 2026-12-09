"""Bootstrap generator for spec/capabilities/registry.json (registry revision 1).

The lists below were transcribed from evan1ee/halo@feat/effect-modules (commit 7404580): EffectRecipe.swift (kinds,
layers, materials, haptic kinds, spaces), EffectScript.swift (cue kinds, motions), the capability modules, EffectBudget,
EffectQuality and EffectVariation (limits), and web/src/features/effects/effectScript.ts (Web parity).
This script is temporary: at Milestone 1 the registry is generated from the runtimes themselves (ADR-0005), and this file
is deleted. Run from anywhere: python3 tools/spec-check/registry-bootstrap.py
"""
import json, os
E="ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/"
caps=[]
def add(id,kind,summary,ios,web,evidence,**extra):
    c={"id":id,"kind":kind,"summary":summary,"platforms":{"ios":ios,"web":web},"evidence":evidence}
    c.update(extra); caps.append(c)
drawable={
 "back":["ray","ribbon","beam","arc","bokeh","orb","stroke","glow","smoke"],
 "light":["stroke","ray","beam","arc","ribbon","bokeh","flame","shard","note","star","heart","ring","orb","pixel","hex","bolt","flash","spark","comet"],
 "front":["stroke","bokeh","smoke","glow","glyph","balloon","flake","star","heart","bubble","butterfly","shard","flame","note","orb","pixel","hex","ring","drop","burst","confetti"]}
shapes={"spark":"Point of added light with an optional trail (seconds of path).","comet":"Bright head with a long trail (rocket, meteor).","flash":"Short burst of added light.",
"confetti":"Tumbling paper; `trail` selects a sub-shape (see variants).","glyph":"An emoji/glyph from `visual.glyphs`.","balloon":"Rising balloon on a string.",
"flake":"Snowflake.","star":"Four-point twinkle star.","smoke":"Soft drifting smoke puff (soft fill).","glow":"Soft coloured glow (soft fill).","heart":"Drawn heart with glow.",
"bubble":"Soap bubble that pops.","butterfly":"Flapping wings; `trail` selects butterfly/bat/plume/seed.","drop":"Rain streak.","ring":"Expanding shock ring.","burst":"Comic burst.",
"shard":"Crystalline shard.","flame":"Organic flame.","note":"Musical note.","stroke":"Glowing calligraphic trim-path along `stroke.points`.","orb":"Volumetric sphere; `trail` selects a sub-shape.",
"bokeh":"Lens bokeh disc (soft fill).","pixel":"Retro pixel; `trail` selects cube/chevron.","hex":"Hexagonal force-field tile.","bolt":"Lightning bolt.","ray":"Sun rays (soft fill).",
"ribbon":"Aurora curtain (soft fill).","beam":"Directional light beam from a point emitter; `beam.reach`, `beam.lit`.","arc":"Luminous arc."}
soft={"smoke","glow","beam","ribbon","bokeh","ray"}
thin={"spark","confetti","smoke","flake","star","drop","bubble","bokeh","pixel"}
for k,s in shapes.items():
    add(f"shape.{k}","shape",s,"recipe","engine",[E+"Engine/EffectScript.swift","web/src/features/effects/effectScript.ts"],
        layers=[l for l in ("back","light","front") if k in drawable[l]],softFill=k in soft,thinnedInLowPower=k in thin)
# verified confetti trail sub-shapes 0..4 only
for i,v in enumerate(["rectangle","circle","streamer","petal","leaf"]):
    add(f"shape.confetti.{v}","shape-variant",f"Confetti sub-shape {v} (legacy `trail: {i}`).","recipe","engine",[E+"Engine/EffectScript.swift"],legacyTrail=i,
        notes="Variant ids map to the legacy numeric `trail` selector; the remaining confetti/orb/butterfly/pixel variants are enumerated from EffectRenderer during Milestone 1.")
for m,s in {"combustion":"Layered flame.","ember":"Black-body cooling spark.","billow":"Rolling smoke.","paper":"Flip-angle shading.","foil":"Flip shading with specular glint.","dust":"Lit only inside the recipe's light cones (`beam.lit`).","defocus":"Near-lens blurred snowflake."}.items():
    add(f"material.{m}","material",s,"recipe","engine",[E+"Engine/EffectAdvanced.swift","web/src/features/effects/effectAdvanced.ts"])
for m,s,st in [("ballistic","Gravity plus exponential air drag, closed form.","recipe"),("wave","Sideways sine along the path; optional `glide` falling plate.","recipe"),
               ("orbit","Orbit a point with radial drift; inward spirals tighten analytically.","recipe"),("spring","Damped spring toward a target.","recipe"),
               ("homing","Eased arc to a target.","engine"),("bounce","Bounces on a floor with restitution.","engine"),("figureEight","Figure-eight loop.","engine"),
               ("bezier","Cubic Bezier path.","engine"),("gust","Shared one-sided wind gust front.","engine")]:
    add(f"motion.{m}","motion",s,st,"engine",[E+"Engine/EffectScript.swift"])
for mod in ["trail","spin","flip","sway","swayRate","phase","bob","twinkle","beats","orient","facing"]:
    add(f"modifier.{mod}","modifier",f"Per-particle `{mod}` modifier.","recipe","engine",[E+"Engine/EffectRecipe.swift"])
for w,s in {"backdrop":"Dark veil behind the show.","vignette":"Screen-edge glow.","flash":"Full-screen wash of light.","shake":"Damped screen shake."}.items():
    add(f"wash.{w}","wash",s,"recipe","engine",[E+"Engine/EffectRecipe.swift"])
add("module.field","module","Field & Flow: curl noise, vortices, attractors and wind, baked at compile time into particle tracks.","recipe","planned",[E+"Modules/FlowFieldModule.swift"],schemaVersion=1)
for s,d in {"branch":"Forking kinked paths (lightning, cracks, vines).","fragments":"Disc broken into cells, released along a sweep.","morph":"Stroke easing between two point lists.","helix":"Two twisting strands with rungs.","ring":"SDF ring with plasma edge; radius as a curve."}.items():
    add(f"module.shapes.{s}","module",d,"recipe","planned",[E+"Modules/ShapeGrowthModule.swift"],schemaVersion=1)
for s,d in {"accumulate":"Particles settle and pile on a ground line.","frost":"Frost creeping in from screen edges.","sky":"Time-of-day gradient with a strength curve."}.items():
    add(f"module.environment.{s}","module",d,"recipe","planned",[E+"Modules/EnvironmentModule.swift"],schemaVersion=1)
passes={"swirl":"distort","lens":"distort","shockwave":"distort","ripple":"distort","shimmer":"distort","fog":"generateBehind","sky":"generateBehind","ring":"generateFront","tint":"color","dissolve":"color"}
for p,st in passes.items():
    add(f"pass.{p}","pass",f"Light & Surface pass ({st} stage), Metal stitchable shader.","recipe","planned",[E+"Modules/LightSurfaceModule.swift",E+"Shaders/EffectPasses.metal"],stage=st)
add("timeline.acts","timeline","Named acts; time references `{act, u}`.","recipe","planned",[E+"Modules/EffectChoreography.swift"])
add("timeline.beats","timeline","Named beats; time references `{at, offset}`.","recipe","planned",[E+"Modules/EffectChoreography.swift"])
add("timeline.remap","timeline","Piecewise-linear time remap (slow motion, freeze, reverse). Excludes audio/haptic tracks.","recipe","planned",[E+"Modules/EffectChoreography.swift"])
add("timeline.curves","timeline","Keyframed parameter curves with eases; named refs.","recipe","planned",[E+"Modules/EffectChoreography.swift"])
sounds="launch whistle boom crackle pop bang cannon chime heartbeat shimmer swoosh breeze squeeze thunder zap fizz clap boing fanfare rain lullaby clink siren drumroll arcade bell harp splash fire ice vortex applause bubblePop sparklePing honk glitch gong bassDrop windChime notePluck padSwell kissPop snip lockClick steamHiss corkPop laughChime roar flutter discoBeat cameraSnap crystalChoir".split()
assert len(sounds)==52
for s in sounds:
    add(f"audio.sound.{s}","sound",f"Synthesised voice `{s}` (no bundled audio).","recipe","engine",[E+"Engine/EffectAudioEngine.swift","web/src/features/effects/effectAudio.ts"])
for s in ["intimate","studio","outdoor","cathedral"]:
    add(f"audio.space.{s}","acoustic-space",f"Room reverb `{s}`.","recipe","engine",[E+"Engine/EffectAudioEngine.swift","web/src/features/effects/effectAudio.ts"])
add("audio.tracks","audio","Schema 3 audio tracks: variants, pitch/gain/timing jitter, envelopes, loops on the timeline.","recipe","planned",[E+"Engine/EffectRecipe+Experience.swift"])
for h,d in {"tap":"Crisp transient.","thud":"Weighty low transient.","swell":"Rising continuous crescendo.","flutter":"Delicate burst of taps.","pulse":"Continuous pulse."}.items():
    add(f"haptic.{h}","haptic",d,"recipe","engine",[E+"Engine/EffectHapticsEngine.swift","web/src/features/effects/effectHaptics.ts"],
        notes="Web engine maps these to navigator.vibrate on/off pulses: no intensity or sharpness control, and no vibration at all on iOS Safari. Expect status `degraded` once the Web recipe interpreter ships.")
for h,d in {"impact":"Preset impact (`style`).","rumble":"Low continuous rumble.","ramp":"Rising ramp.","pattern":"Tapering tap rhythm (`every`, `count`)."}.items():
    add(f"haptic.{h}","haptic",d,"recipe","planned",[E+"Engine/EffectRecipe+Experience.swift"])
for s in ["light","medium","heavy","rigid","soft"]:
    add(f"haptic.style.{s}","haptic-style",f"Impact preset `{s}`.","recipe","planned",[E+"Engine/EffectRecipe+Experience.swift"])
for g in ["tap","longPress","drag"]:
    add(f"interaction.{g}","interaction",f"Gesture `{g}` spawns a seeded response (particles, sound, tap) at the touch.","recipe","planned",[E+"Experience/EffectInteraction.swift"])
for p in ["standard","fire","smoke","cosmic","weather","celebration","symbolic","neutral"]:
    add(f"variation.profile.{p}","variation-profile",f"Variation family `{p}`.","recipe","engine",[E+"Experience/EffectVariation.swift","web/src/features/effects/experienceCore.ts"])
add("text.formation","text","Optional message formed from the effect's own particles (CoreText/Canvas rasterised).","recipe","engine",[E+"Engine/EffectTextFormation.swift","web/src/features/effects/effectTextFormation.ts"])
for t,d in [("mobile","Tier 1: one pass, budget x0.6."),("high","Tier 2: two passes, host hook, budget x1.0."),("experimental","Tier 3: three passes, budget x1.4.")]:
    add(f"tier.{t}","quality-tier",d,"recipe","planned",[E+"Modules/EffectQuality.swift"])
add("render.metal.softfill","renderer","Instanced SDF Metal rasteriser for soft fills; off by default until device timing passes (`-HaloEffectsMetal`).","engine","unsupported",[E+"GPU/EffectMetalRenderer.swift"])
add("render.webgpu","renderer","WebGPU backend.","unsupported","planned",[])
add("simulation.gpu-live","simulation","Live GPU simulation (fluids, physics) - not in any runtime.","planned","planned",[])
add("render.3d","renderer","3D scenes - not in any runtime.","planned","planned",[])
reg={
 "$schema":"./capabilities.schema.json",
 "format":"halo-fx.capabilities","registry":1,"recipeSchema":4,
 "status":"Curated from source of evan1ee/halo@feat/effect-modules (commit 7404580). Becomes generated from the runtimes at Milestone 1 (ADR-0005).",
 "platformStatus":{"recipe":"playable from a schema 4 recipe","engine":"implemented in the engine; not yet addressable from a recipe on this platform","degraded":"plays with reduced fidelity","planned":"designed, not implemented","unsupported":"not available and not planned"},
 "limits":{
   "maxDurationSeconds":5.0,"designWidthPoints":390,"drawsPerParticle":20,
   "budget":{"peakParticles":500,"peakSoftFillScreens":12,"trackSamples":60000,
     "tierScale":{"mobile":{"particles":0.6,"softFill":0.6},"high":{"particles":1.0,"softFill":1.0},"experimental":{"particles":1.4,"softFill":1.2}}},
   "intensity":{"subtle":{"particles":0.55,"loudness":0.7},"normal":{"particles":1.0,"loudness":1.0},"epic":{"particles":1.3,"loudness":1.0}},
   "audio":{"maxPitchJitter":0.12,"maxTimingJitter":0.03,"maxGainJitter":0.25,"pitchRange":[0.25,4.0]},
   "haptics":{"comfortBudget":1.2,"minSpacingSeconds":0.045,"maxEvents":28},
   "variationCeilings":{"energy":[0.75,1.25],"eventJitter":0.2,"hue":15.0,"warmth":0.15,"wind":60.0,"flicker":0.3,"flickerRate":4.0},
   "interaction":{"maxResponsesPerGesture":48,"defaultResponses":12},
   "messageMaxLength":200},
 "capabilities":caps}
json.dump(reg,open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..","spec","capabilities","registry.json"),"w"),indent=1)
print(len(caps))
