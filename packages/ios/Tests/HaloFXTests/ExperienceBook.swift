import Foundation
@testable import HaloDesignSystem

/// Eight representative multimodal experiences (Unified Experience Engine, Phase 8), test-only: schema 3 recipes that use
/// the cinematic engines, sound and touch on one timeline, interaction where it means something, and procedural variation.
/// Not every experience uses every modality: Fire & Smoke is picture and sound only; Ocean Wave has no impact at all.
enum ExperienceBook {
    struct Entry {
        let id: String
        let json: String
        let audio: Bool
        let haptics: Bool
        let interactive: Bool
    }

    static let entries: [Entry] = [
        Entry(id: "xp_black_hole", json: blackHole, audio: true, haptics: true, interactive: false),
        Entry(id: "xp_portal", json: portal, audio: true, haptics: true, interactive: true),
        Entry(id: "xp_explosion", json: explosion, audio: true, haptics: true, interactive: false),
        Entry(id: "xp_fire_smoke", json: fireSmoke, audio: true, haptics: false, interactive: false),
        Entry(id: "xp_energy_shield", json: energyShield, audio: true, haptics: true, interactive: true),
        Entry(id: "xp_disintegration", json: disintegration, audio: true, haptics: true, interactive: false),
        Entry(id: "xp_fireworks", json: fireworks, audio: true, haptics: true, interactive: true),
        Entry(id: "xp_ocean_wave", json: oceanWave, audio: true, haptics: true, interactive: false),
    ]

    static let spark = #"{"kind": "spark", "layer": "light", "count": 36, "colors": [[0.6, 0.5, 1]], "x": [0.3, 0.7], "y": [0.3, 0.6], "delay": [0.1, 0.9], "life": [1.2, 2], "size": [1.5, 3]}"#

    // The brief's timeline: 0 forming, 0.5 disk, 1.2 infall + impact, 2.0 stable, 3.5 dissolve.
    static let blackHole = #"""
    {"id": "xp_black_hole", "schema": 3, "name": "Black Hole", "version": 1, "category": "cosmic", "loop": "once",
     "summary": "Matter spirals into a lensing singularity", "space": "cathedral", "text": "fireworks",
     "layers": [], "cues": [], "haptics": [],
     "timeline": {"acts": [{"id": "form", "start": 0, "end": 0.5}, {"id": "disk", "start": 0.5, "end": 1.2},
                           {"id": "stable", "start": 2.0, "end": 3.5}, {"id": "dissolve", "start": 3.5, "end": 4.2}],
                  "beats": [{"id": "infall", "t": 1.2}]},
     "fields": [{"layer": \#(spark), "vortices": [{"at": [0.5, 0.45], "strength": 170, "radius": 200}],
                 "attractors": [{"at": [0.5, 0.45], "strength": 110, "radius": 140}]}],
     "passes": [{"pass": "lens", "at": [0.5, 0.45], "identity": true, "substitute": "rings", "end": 4.2,
                 "radius": {"curve": [[0, 8], [{"act": "disk"}, 60, "easeOut"], [{"at": "infall"}, 120, "easeIn"],
                                      [{"act": "dissolve"}, 120], [{"act": "dissolve", "u": 1}, 0, "easeIn"]]}}],
     "audio": {"gain": 0.9, "tracks": [
        {"id": "drone", "role": "ambient", "events": [{"t": 0, "sound": "vortex", "gain": 0.35, "pitch": [0.92, 1.0],
          "envelope": {"attack": 0.5, "release": 0.6}, "loop": {"until": {"act": "dissolve", "u": 1}, "crossfade": 0.05}}]},
        {"id": "impact", "role": "impact", "events": [{"t": {"at": "infall"}, "sound": "bassDrop", "gain": 0.9, "gainJitter": 0.1}]}]},
     "haptic": {"tracks": [{"events": [
        {"t": 0, "kind": "tap", "intensity": 0.2, "sharpness": 0.3},
        {"t": {"act": "disk"}, "kind": "ramp", "intensity": 0.45, "duration": 0.6},
        {"t": {"at": "infall"}, "kind": "impact", "style": "heavy"},
        {"t": {"act": "stable"}, "kind": "rumble", "intensity": 0.2, "duration": 0.5, "optional": true}]}]},
     "quality": {"poster": {"at": "infall"}}, "requires": {"audio": "optional", "haptics": "optional"},
     "variation": {"pitch": 0.05, "timing": 0.01, "gain": 0.1}}
    """#

    static let portal = #"""
    {"id": "xp_portal", "schema": 3, "name": "Portal", "version": 1, "category": "dimensional", "loop": "once",
     "space": "cathedral", "text": "fireworks", "layers": [], "cues": [], "haptics": [],
     "timeline": {"acts": [{"id": "open", "start": 0, "end": 0.8}, {"id": "hold", "start": 0.8, "end": 2.4},
                           {"id": "close", "start": 2.4, "end": 3.2}], "beats": [{"id": "flare", "t": 1.6}]},
     "shapes": [{"shape": "ring", "at": [0.5, 0.45], "width": 8, "colors": [[0.5, 0.3, 1], [0.2, 0.9, 1]], "name": "portal",
                 "identity": true,
                 "size": {"curve": [[{"act": "open"}, 0], [{"act": "open", "u": 1}, 120, "outBack"], [{"act": "close"}, 120],
                                    [{"act": "close", "u": 1}, 0, "easeIn"]]}}],
     "fields": [{"layer": \#(spark), "vortices": [{"at": [0.5, 0.45], "strength": 120, "radius": 160}]}],
     "passes": [{"pass": "swirl", "at": [0.5, 0.45], "radius": {"ref": "portal", "scale": 1.4},
                 "strength": {"curve": [[0, 0], [{"at": "flare"}, 2.5, "easeIn"], [{"act": "close", "u": 1}, 0]]},
                 "end": {"act": "close", "u": 1}}],
     "audio": {"tracks": [
        {"role": "buildup", "events": [{"t": {"act": "open"}, "sound": "padSwell", "gain": 0.6, "envelope": {"attack": 0.4}}]},
        {"role": "impact", "events": [{"t": {"at": "flare"}, "variants": [{"sound": "chime", "weight": 2}, {"sound": "crystalChoir"}],
                                       "gain": 0.8, "pitch": [0.95, 1.05]}]},
        {"role": "detail", "events": [{"t": {"act": "close"}, "sound": "swoosh", "gain": 0.5}]}]},
     "haptic": {"tracks": [{"events": [
        {"t": {"act": "open"}, "kind": "ramp", "intensity": 0.5, "duration": 0.7},
        {"t": {"at": "flare"}, "kind": "impact", "style": "medium"},
        {"t": {"act": "close"}, "kind": "ramp", "intensity": 0.3, "duration": 0.5, "optional": true}]}]},
     "interaction": [{"on": "tap", "layer": {"kind": "spark", "layer": "light", "count": 14, "colors": [[0.4, 0.9, 1]],
                                             "speed": [60, 160], "delay": 0, "life": [0.5, 0.9], "size": [1.5, 2.5]},
                      "sound": "sparklePing", "haptic": 0.4, "limit": 10}],
     "quality": {"poster": {"at": "flare"}}}
    """#

    static let explosion = #"""
    {"id": "xp_explosion", "schema": 3, "name": "Explosion", "version": 1, "category": "fire", "space": "outdoor", "text": "fireworks",
     "layers": [{"kind": "flash", "layer": "light", "count": 1, "fixed": true, "colors": [[1, 0.8, 0.5]], "spawn": "burst",
                 "at": [0.5, 0.5], "delay": 0.4, "life": 0.25, "size": 160}],
     "cues": [], "haptics": [],
     "timeline": {"acts": [{"id": "fuse", "start": 0, "end": 0.4}, {"id": "burn", "start": 0.4, "end": 1.8}],
                  "beats": [{"id": "blast", "t": 0.4}]},
     "shapes": [{"shape": "fragments", "at": [0.5, 0.5], "radius": 70, "cells": 60, "release": {"at": "blast"},
                 "releaseSpan": 0.1, "life": 1.6, "colors": [[1, 0.6, 0.2], [1, 0.9, 0.5]],
                 "then": {"wind": [0, 60], "curl": {"scale": 80, "strength": 40}}}],
     "passes": [{"pass": "shockwave", "start": {"at": "blast"}, "end": {"at": "blast", "offset": 0.7}, "identity": true,
                 "substitute": "rings",
                 "radius": {"curve": [[{"at": "blast"}, 0], [{"at": "blast", "offset": 0.7}, 320, "easeOut"]]},
                 "strength": {"curve": [[{"at": "blast"}, 1], [{"at": "blast", "offset": 0.7}, 0]]}}],
     "audio": {"tracks": [
        {"role": "detail", "events": [{"t": 0, "sound": "crackle", "gain": 0.3}]},
        {"role": "impact", "events": [{"t": {"at": "blast"}, "variants": [{"sound": "bang", "weight": 3}, {"sound": "boom", "weight": 2},
                                                                           {"sound": "cannon"}], "gain": 0.95, "gainJitter": 0.1}]},
        {"role": "ambient", "events": [{"t": {"at": "blast", "offset": 0.05}, "sound": "fire", "gain": 0.3,
                                        "envelope": {"release": 0.5}, "loop": {"until": {"act": "burn", "u": 1}}}]}]},
     "haptic": {"tracks": [{"events": [
        {"t": {"at": "blast"}, "kind": "impact", "style": "heavy"},
        {"t": {"at": "blast", "offset": 0.1}, "kind": "rumble", "intensity": [0.4, 0.5], "duration": 0.6}]}]}}
    """#

    static let fireSmoke = #"""
    {"id": "xp_fire_smoke", "schema": 3, "name": "Fire and Smoke", "version": 1, "category": "fire", "space": "outdoor",
     "text": "fireworks",
     "layers": [{"kind": "flame", "layer": "light", "count": 18, "colors": [[1, 0.5, 0.1], [1, 0.8, 0.3]], "x": [0.4, 0.6],
                 "y": [0.72, 0.78], "vy": [-60, -30], "delay": [0, 1.5], "life": [1.2, 2], "size": [18, 30], "material": "combustion"},
                {"kind": "smoke", "layer": "back", "count": 8, "colors": [[0.35, 0.33, 0.32]], "x": [0.42, 0.58], "y": [0.55, 0.65],
                 "vy": [-40, -20], "delay": [0.3, 1.8], "life": [2, 2.6], "size": [40, 70], "material": "billow"}],
     "cues": [], "haptics": [],
     "timeline": {"acts": [{"id": "burn", "start": 0, "end": 3.5}]},
     "passes": [{"pass": "shimmer", "at": [0.5, 0.6], "radius": 120, "strength": 0.6, "start": 0.2, "end": 3.5}],
     "audio": {"tracks": [{"role": "ambient", "events": [{"t": 0, "sound": "fire", "gain": 0.5, "envelope": {"attack": 0.4, "release": 0.8},
                                                         "loop": {"until": {"act": "burn", "u": 1}, "crossfade": 0.04}}]},
                          {"role": "detail", "events": [{"t": 1.1, "sound": "crackle", "gain": 0.35, "timingJitter": 0.03},
                                                        {"t": 2.3, "sound": "crackle", "gain": 0.3, "timingJitter": 0.03}]}]}}
    """#

    static let energyShield = #"""
    {"id": "xp_energy_shield", "schema": 3, "name": "Energy Shield", "version": 1, "category": "energy", "space": "studio",
     "text": "fireworks", "layers": [], "cues": [], "haptics": [],
     "timeline": {"acts": [{"id": "raise", "start": 0, "end": 0.6}, {"id": "hold", "start": 0.6, "end": 3.2},
                           {"id": "drop", "start": 3.2, "end": 3.8}]},
     "shapes": [{"shape": "ring", "at": [0.5, 0.5], "width": 5, "colors": [[0.3, 0.8, 1], [0.7, 0.95, 1]], "name": "shield",
                 "identity": true,
                 "size": {"curve": [[{"act": "raise"}, 0], [{"act": "raise", "u": 1}, 150, "outBack"], [{"act": "drop"}, 150],
                                    [{"act": "drop", "u": 1}, 0, "easeIn"]]}}],
     "passes": [{"pass": "ripple", "at": [0.5, 0.5], "radius": {"ref": "shield"}, "strength": 0.5, "end": {"act": "drop", "u": 1}}],
     "audio": {"tracks": [{"role": "buildup", "events": [{"t": 0, "sound": "zap", "gain": 0.5}]},
                          {"role": "ambient", "events": [{"t": {"act": "hold"}, "sound": "shimmer", "gain": 0.3,
                                                          "loop": {"until": {"act": "hold", "u": 1}}, "envelope": {"release": 0.3}}]}]},
     "haptic": {"tracks": [{"events": [{"t": 0, "kind": "impact", "style": "rigid"},
                                       {"t": {"act": "drop"}, "kind": "impact", "style": "soft", "intensity": 0.4}]}]},
     "interaction": [{"on": "tap", "layer": {"kind": "ring", "layer": "light", "count": 2, "colors": [[0.5, 0.9, 1]], "delay": 0,
                                             "life": 0.5, "size": [20, 40]},
                      "sound": "zap", "soundIntensity": 0.5, "haptic": 0.6, "sharpness": 0.9, "limit": 12},
                     {"on": "longPress", "layer": {"kind": "spark", "layer": "light", "count": 30, "colors": [[0.5, 0.9, 1]],
                                                   "speed": [40, 200], "delay": 0, "life": [0.6, 1.1], "size": [1.5, 3]},
                      "sound": "padSwell", "haptic": 0.7, "sharpness": 0.4, "limit": 3}]}
    """#

    static let disintegration = #"""
    {"id": "xp_disintegration", "schema": 3, "name": "Disintegration", "version": 1, "category": "transformation",
     "space": "studio", "text": "fireworks", "layers": [], "cues": [], "haptics": [],
     "timeline": {"acts": [{"id": "sweep", "start": 0.3, "end": 2.3}]},
     "shapes": [{"shape": "fragments", "at": [0.5, 0.5], "radius": 90, "cells": 120, "sweep": [1, 0], "release": {"act": "sweep"},
                 "releaseSpan": 2, "life": 1.2, "colors": [[0.9, 0.85, 0.8]],
                 "then": {"wind": [20, -50], "curl": {"scale": 60, "strength": 30}}}],
     "passes": [{"pass": "dissolve", "identity": true, "strength": {"curve": [[{"act": "sweep"}, 0], [{"act": "sweep", "u": 1}, 1]]},
                 "start": {"act": "sweep"}, "end": 3}],
     "audio": {"tracks": [{"role": "detail", "events": [{"t": {"act": "sweep"}, "sound": "glitch", "gain": 0.4},
                                                        {"t": {"act": "sweep", "u": 0.5}, "sound": "glitch", "gain": 0.35, "pitch": [1.0, 1.1]},
                                                        {"t": {"act": "sweep", "u": 0.95}, "sound": "fizz", "gain": 0.4}]}]},
     "haptic": {"tracks": [{"events": [{"t": {"act": "sweep"}, "kind": "pattern", "every": 0.25, "count": 7, "intensity": 0.45,
                                        "sharpness": 0.8}]}]}}
    """#

    static let fireworks = #"""
    {"id": "xp_fireworks", "schema": 3, "name": "Fireworks", "version": 1, "category": "celebration", "space": "outdoor",
     "text": "fireworks",
     "layers": [{"kind": "comet", "layer": "light", "count": 3, "fixed": true, "colors": [[1, 0.9, 0.7]], "x": [0.3, 0.7],
                 "y": [0.95, 0.95], "vy": [-520, -460], "delay": [0, 0.5], "life": 0.7, "size": 3, "gravity": 300},
                {"kind": "spark", "layer": "light", "count": 70, "colors": [[1, 0.4, 0.4], [1, 0.85, 0.3], [0.5, 0.8, 1]],
                 "spawn": "burst", "at": [0.5, 0.35], "speed": [80, 260], "delay": [0.9, 1.0], "life": [1.2, 1.8],
                 "size": [1.5, 3], "gravity": 60, "drag": 0.6}],
     "cues": [], "haptics": [],
     "timeline": {"acts": [{"id": "launch", "start": 0, "end": 0.9}], "beats": [{"id": "burst", "t": 0.95}]},
     "audio": {"tracks": [{"role": "buildup", "events": [{"t": 0, "sound": "launch", "gain": 0.5, "pitch": [0.95, 1.05]},
                                                         {"t": 0.3, "sound": "whistle", "gain": 0.4, "pitch": [0.95, 1.08]}]},
                          {"role": "impact", "events": [{"t": {"at": "burst"}, "variants": [{"sound": "boom", "weight": 2}, {"sound": "bang"}],
                                                         "gain": 0.9, "gainJitter": 0.1, "timingJitter": 0.01}]},
                          {"role": "detail", "events": [{"t": {"at": "burst", "offset": 0.4}, "sound": "crackle", "gain": 0.4}]}]},
     "haptic": {"tracks": [{"events": [{"t": 0, "kind": "impact", "style": "light", "intensity": 0.3},
                                       {"t": {"at": "burst"}, "kind": "impact", "style": "medium", "intensity": [0.7, 0.85]}]}]},
     "interaction": [{"on": "tap", "layer": {"kind": "spark", "layer": "light", "count": 30, "colors": [[1, 0.8, 0.4], [0.6, 0.9, 1]],
                                             "speed": [60, 220], "delay": 0, "life": [0.8, 1.3], "size": [1.5, 3], "gravity": 60},
                      "sound": "pop", "haptic": 0.5, "limit": 8},
                     {"on": "drag", "layer": {"kind": "spark", "layer": "light", "count": 4, "colors": [[1, 0.9, 0.6]],
                                              "speed": [10, 40], "delay": 0, "life": [0.4, 0.7], "size": [1, 2]}, "limit": 40}],
     "quality": {"poster": {"at": "burst", "offset": 0.3}}}
    """#

    static let oceanWave = #"""
    {"id": "xp_ocean_wave", "schema": 3, "name": "Ocean Wave", "version": 1, "category": "environment", "space": "outdoor",
     "text": "fireworks",
     "layers": [{"kind": "ribbon", "layer": "back", "count": 5, "fixed": true, "colors": [[0.1, 0.4, 0.7], [0.2, 0.6, 0.85]],
                 "x": [0, 0.1], "y": [0.6, 0.85], "vx": [60, 90], "delay": [0, 0.6], "life": [3, 3.6], "size": [8, 16],
                 "wave": [10, 26, 0.8, 1.4]},
                {"kind": "drop", "layer": "front", "count": 26, "colors": [[0.8, 0.92, 1]], "x": [0.2, 0.8], "y": [0.6, 0.7],
                 "vy": [-220, -120], "vx": [-40, 40], "delay": [1.3, 1.7], "life": [0.9, 1.3], "size": [2, 4], "gravity": 420}],
     "cues": [], "haptics": [],
     "timeline": {"acts": [{"id": "swell", "start": 0, "end": 1.4}, {"id": "break", "start": 1.4, "end": 2.2},
                           {"id": "recede", "start": 2.2, "end": 3.6}]},
     "passes": [{"pass": "ripple", "at": [0.5, 0.75], "radius": 220, "strength": 0.4, "start": {"act": "break"}, "end": 3.6}],
     "audio": {"tracks": [{"role": "ambient", "events": [{"t": 0, "sound": "breeze", "gain": 0.3, "envelope": {"attack": 0.6, "release": 0.8},
                                                          "loop": {"until": {"act": "recede", "u": 1}}}]},
                          {"role": "impact", "events": [{"t": {"act": "break"}, "sound": "splash", "gain": 0.7, "pitch": [0.9, 1.0]}]},
                          {"role": "detail", "events": [{"t": {"act": "recede", "u": 0.3}, "sound": "rain", "gain": 0.2}]}]},
     "haptic": {"tracks": [{"events": [{"t": {"act": "swell", "u": 0.4}, "kind": "ramp", "intensity": 0.35, "duration": 0.7},
                                       {"t": {"act": "break"}, "kind": "rumble", "intensity": 0.3, "duration": 0.5}]}]},
     "quality": {"poster": {"act": "break", "u": 0.2}}}
    """#
}
