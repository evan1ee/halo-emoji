import SwiftUI
import HaloFXCore

/// The front layer's paper and weather: tumbling confetti and its variants, balloons and snowflakes.
extension EffectRenderer {
    /// A plump balloon on a curling string.
    static func drawBalloon(_ particle: EffectScript.Particle, age: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.rotate(by: .radians(0.12 * sin(particle.swayRate * age + particle.phase)))
        local.opacity = min(1, age / 0.15)
        let height = side * 1.2
        var string = Path()
        string.move(to: CGPoint(x: 0, y: height / 2))
        string.addCurve(to: CGPoint(x: 0, y: height / 2 + side * 1.1), control1: CGPoint(x: side * 0.18, y: height / 2 + side * 0.35),
                        control2: CGPoint(x: -side * 0.18, y: height / 2 + side * 0.75))
        local.stroke(string, with: .color(Color(white: 0.55).opacity(0.65)), lineWidth: 1)
        var knot = Path()
        knot.move(to: CGPoint(x: 0, y: height / 2 - 1))
        knot.addLine(to: CGPoint(x: -side * 0.07, y: height / 2 + side * 0.08))
        knot.addLine(to: CGPoint(x: side * 0.07, y: height / 2 + side * 0.08))
        knot.closeSubpath()
        local.fill(knot, with: .color(particle.color.swiftUI))
        let body = Path(ellipseIn: CGRect(x: -side / 2, y: -height / 2, width: side, height: height))
        local.fill(body, with: .color(particle.color.swiftUI))
        // Soft 3D radial shading and gentle lower bounce light so balloons feel plump, not flat cutouts.
        local.fill(body, with: .radialGradient(
            Gradient(stops: [
                .init(color: .white.opacity(0.42), location: 0.0),
                .init(color: .white.opacity(0.10), location: 0.35),
                .init(color: .clear, location: 0.65),
                .init(color: .black.opacity(0.24), location: 1.0),
            ]),
            center: CGPoint(x: -side * 0.18, y: -height * 0.22),
            startRadius: 0,
            endRadius: height * 0.68
        ))
        local.fill(Path(ellipseIn: CGRect(x: -side * 0.31, y: -height * 0.36, width: side * 0.20, height: height * 0.28)),
                   with: .color(.white.opacity(0.48)))
        local.fill(Path(ellipseIn: CGRect(x: side * 0.12, y: height * 0.18, width: side * 0.18, height: height * 0.12)),
                   with: .color(.white.opacity(0.16)))
    }

    /// A snowflake: a defocused flake (`material: defocus`), a tumbling crystal (`twinkle`, `EffectShapeVariants.Flake`),
    /// or a soft feathered tuft.
    static func drawFlake(_ particle: EffectScript.Particle, age: Double, progress: Double, lightMode: Bool,
                          in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.opacity = min(1, age / 0.4) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
        if particle.material == .defocus {
            EffectAdvanced.drawDefocusFlake(particle, lightMode: lightMode, in: local)
        } else if particle.twinkle {
            // Crystalline snowflakes with 3 distinct natural silhouettes and soft contrast halo for light backgrounds.
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            if particle.flip != 0 {
                // 3D tumble: the plate turns about an in-plane axis, so it foreshortens instead of only spinning flat.
                local.scaleBy(x: 1, y: max(0.28, abs(cos(particle.flip * age * 2 * .pi + particle.phase))))
            }
            let haloR = side * 1.25
            local.fill(circle(.zero, haloR), with: .radialGradient(
                Gradient(colors: [Color(red: 0.36, green: 0.52, blue: 0.74).opacity(0.38), Color(red: 0.36, green: 0.52, blue: 0.74).opacity(0)]),
                center: .zero, startRadius: 0, endRadius: haloR
            ))
            let crystal = crystalPath(EffectShapeVariants.Flake(rawValue: Int(particle.trail) % 3) ?? .dendrite, side: side)
            local.stroke(crystal, with: .color(particle.color.swiftUI.opacity(0.96)),
                         style: StrokeStyle(lineWidth: max(0.85, side * 0.12), lineCap: .round))
            local.fill(circle(.zero, side * 0.16), with: .color(.white.opacity(0.92)))
        } else {
            // Soft feathered atmospheric snow tuft — zero crisp rim so snow never reads as soap bubbles.
            let shadowR = side * 1.45
            local.fill(circle(.zero, shadowR), with: .radialGradient(
                Gradient(colors: [Color(red: 0.38, green: 0.54, blue: 0.76).opacity(0.34), Color(red: 0.38, green: 0.54, blue: 0.76).opacity(0)]),
                center: .zero, startRadius: 0, endRadius: shadowR
            ))
            let puffR = side * 1.12
            local.fill(circle(.zero, puffR), with: .radialGradient(
                Gradient(stops: [
                    .init(color: particle.color.swiftUI.opacity(0.95), location: 0.0),
                    .init(color: particle.color.swiftUI.opacity(0.58), location: 0.55),
                    .init(color: particle.color.swiftUI.opacity(0), location: 1.0),
                ]),
                center: .zero, startRadius: 0, endRadius: puffR
            ))
            if side > 3.5 {
                let a = particle.phase
                for sign in [-1.0, 1.0] {
                    let lobeCenter = CGPoint(x: cos(a) * side * 0.26 * sign, y: sin(a) * side * 0.22 * sign)
                    let lobeR = side * 0.74
                    local.fill(circle(lobeCenter, lobeR), with: .radialGradient(
                        Gradient(colors: [particle.color.swiftUI.opacity(0.55), particle.color.swiftUI.opacity(0)]),
                        center: lobeCenter, startRadius: 0, endRadius: lobeR
                    ))
                }
            }
        }
    }

    /// Tumbling paper (`confetti`, `EffectShapeVariants.Confetti`): it banks and foreshortens as it turns, and paper or foil
    /// shades its far side.
    static func drawPaper(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        // A gliding leaf banks into its swing and foreshortens at each end, where it pitches up and stalls.
        let glideRate: Double? = if case let .glide(_, rate, _) = particle.motion { rate } else { nil }
        let turn = glideRate.map { sin($0 * age + particle.phase) } ?? cos(particle.flip * age * 2 * .pi + particle.phase)
        local.rotate(by: .radians(particle.spin * age + particle.phase + particle.glideTilt(at: age)))
        local.scaleBy(x: 1, y: max(abs(turn), glideRate == nil ? 0.12 : 0.3))
        // Petals and the shapes after them fade in where they appear; paper bursts out of a cannon or popper at full strength.
        let fadeIn = Int(particle.trail) >= EffectShapeVariants.Confetti.petal.rawValue ? min(1, age / 0.4) : 1
        local.opacity = fadeIn * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * (turn < 0 ? 0.7 : 1)
        let sheet = particle.material == .paper || particle.material == .foil
        let sheetColor = sheet ? EffectAdvanced.flipShade(particle.color.swiftUI, turn: turn, material: particle.material ?? .paper) : particle.color.swiftUI
        let shape: Path
        switch EffectShapeVariants.variant(particle.trail, fallback: EffectShapeVariants.Confetti.rectangle) {
        case .circle: shape = Path(ellipseIn: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
        case .streamer: shape = Path(roundedRect: CGRect(x: -side * 0.2, y: -side * 1.6, width: side * 0.4, height: side * 3.2), cornerRadius: side * 0.2)
        case .petal:
            var petal = Path()
            petal.move(to: CGPoint(x: 0, y: -side * 0.7))
            petal.addQuadCurve(to: CGPoint(x: 0, y: side * 0.7), control: CGPoint(x: side * 0.75, y: -side * 0.1))
            petal.addQuadCurve(to: CGPoint(x: 0, y: -side * 0.7), control: CGPoint(x: -side * 0.75, y: -side * 0.1))
            shape = petal
        case .leaf:
            drawPaperLeaf(particle, side: side, in: local)
            return
        case .clover:
            // Four-leaf clover: four rounded heart-like leaflets around a tiny stem.
            for lobe in 0..<4 {
                let angle = Double(lobe) * .pi / 2 + .pi / 4
                let cx = cos(angle) * side * 0.42, cy = sin(angle) * side * 0.42
                local.fill(circle(CGPoint(x: cx, y: cy), side * 0.44), with: .color(particle.color.swiftUI))
            }
            var stem = Path()
            stem.move(to: .zero)
            stem.addQuadCurve(to: CGPoint(x: side * 0.2, y: side * 1.15), control: CGPoint(x: -side * 0.15, y: side * 0.7))
            local.stroke(stem, with: .color(particle.color.swiftUI.opacity(0.85)), style: StrokeStyle(lineWidth: max(1, side * 0.14), lineCap: .round))
            return
        case .coin:
            // Metallic coin disc with specular rim and inner glint.
            let disc = circle(.zero, side * 0.78)
            local.fill(disc, with: .color(sheetColor))
            local.stroke(disc, with: .color(.white.opacity(0.65)), lineWidth: max(0.8, side * 0.12))
            local.fill(circle(CGPoint(x: -side * 0.2, y: -side * 0.2), side * 0.22), with: .color(.white.opacity(0.55)))
            return
        case .banknote:
            // Fluttering banknote / envelope rectangle with crisp inner border.
            let rect = CGRect(x: -side * 1.1, y: -side * 0.62, width: side * 2.2, height: side * 1.24)
            local.fill(Path(roundedRect: rect, cornerRadius: side * 0.14), with: .color(sheetColor))
            local.stroke(Path(roundedRect: rect.insetBy(dx: side * 0.18, dy: side * 0.16), cornerRadius: side * 0.06),
                         with: .color(.white.opacity(0.55)), lineWidth: max(0.7, side * 0.08))
            return
        case .candy:
            // Glossy wrapped candy with twisted side tails.
            var leftTail = Path()
            leftTail.move(to: CGPoint(x: -side * 0.65, y: 0))
            leftTail.addLine(to: CGPoint(x: -side * 1.25, y: -side * 0.48))
            leftTail.addLine(to: CGPoint(x: -side * 1.25, y: side * 0.48))
            leftTail.closeSubpath()
            var rightTail = Path()
            rightTail.move(to: CGPoint(x: side * 0.65, y: 0))
            rightTail.addLine(to: CGPoint(x: side * 1.25, y: -side * 0.48))
            rightTail.addLine(to: CGPoint(x: side * 1.25, y: side * 0.48))
            rightTail.closeSubpath()
            local.fill(leftTail, with: .color(particle.color.swiftUI.opacity(0.82)))
            local.fill(rightTail, with: .color(particle.color.swiftUI.opacity(0.82)))
            let body = Path(ellipseIn: CGRect(x: -side * 0.72, y: -side * 0.52, width: side * 1.44, height: side * 1.04))
            local.fill(body, with: .color(particle.color.swiftUI))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.4, y: -side * 0.34, width: side * 0.52, height: side * 0.22)),
                       with: .color(.white.opacity(0.55)))
            return
        case .miniHeart:
            // Mini heart confetti.
            local.fill(heartPath(side * 1.4), with: .color(particle.color.swiftUI))
            return
        case .diamond:
            // Faceted diamond confetti glint.
            var gem = Path()
            gem.move(to: CGPoint(x: 0, y: -side))
            gem.addLine(to: CGPoint(x: side * 0.7, y: 0))
            gem.addLine(to: CGPoint(x: 0, y: side))
            gem.addLine(to: CGPoint(x: -side * 0.7, y: 0))
            gem.closeSubpath()
            local.fill(gem, with: .color(particle.color.swiftUI))
            local.stroke(gem, with: .color(.white.opacity(0.65)), lineWidth: 0.7)
            return
        case .sakura:
            // Notched cherry-blossom (sakura) petal with delicate top cleft and soft blush gradient.
            var sakura = Path()
            sakura.move(to: CGPoint(x: 0, y: side * 0.78))
            sakura.addCurve(to: CGPoint(x: side * 0.24, y: -side * 0.72),
                            control1: CGPoint(x: side * 0.78, y: side * 0.35),
                            control2: CGPoint(x: side * 0.76, y: -side * 0.52))
            sakura.addLine(to: CGPoint(x: 0, y: -side * 0.44))
            sakura.addLine(to: CGPoint(x: -side * 0.24, y: -side * 0.72))
            sakura.addCurve(to: CGPoint(x: 0, y: side * 0.78),
                            control1: CGPoint(x: -side * 0.76, y: -side * 0.52),
                            control2: CGPoint(x: -side * 0.78, y: side * 0.35))
            sakura.closeSubpath()
            local.fill(sakura, with: .linearGradient(
                Gradient(colors: [particle.color.swiftUI.opacity(0.95), .white.opacity(0.92)]),
                startPoint: CGPoint(x: 0, y: side * 0.75), endPoint: CGPoint(x: 0, y: -side * 0.7)
            ))
            return
        case .popcorn:
            // Puffy buttered popcorn kernel (multi-lobe organic cloud + warm butter crevice + hull).
            local.fill(circle(CGPoint(x: 0, y: side * 0.24), side * 0.36), with: .color(Color(red: 0.78, green: 0.52, blue: 0.16)))
            let lobes: [(Double, Double, Double)] = [
                (-0.42, -0.18, 0.46), (0.42, -0.14, 0.44), (0.0, -0.44, 0.48), (-0.18, 0.26, 0.38), (0.26, 0.22, 0.36),
            ]
            for (lx, ly, lr) in lobes {
                let lobe = circle(CGPoint(x: lx * side, y: ly * side), lr * side)
                local.fill(lobe, with: .color(particle.color.swiftUI))
                local.stroke(lobe, with: .color(Color(red: 0.74, green: 0.48, blue: 0.12).opacity(0.48)), lineWidth: max(0.85, side * 0.065))
            }
            local.fill(circle(CGPoint(x: 0, y: -side * 0.05), side * 0.28), with: .color(Color(red: 0.98, green: 0.80, blue: 0.26).opacity(0.75)))
            local.fill(circle(CGPoint(x: -side * 0.2, y: -side * 0.36), side * 0.18), with: .color(.white.opacity(0.55)))
            return
        case .goldStar:
            // Beveled 5-point heraldic gold star (distinct from 4-point sparkle glints).
            var star5 = Path()
            for corner in 0..<10 {
                let angle = Double(corner) * .pi / 5 - .pi / 2
                let reach = corner.isMultiple(of: 2) ? side : side * 0.44
                let vertex = CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
                if corner == 0 { star5.move(to: vertex) } else { star5.addLine(to: vertex) }
            }
            star5.closeSubpath()
            local.fill(star5, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.95), particle.color.swiftUI, Color(red: 0.82, green: 0.52, blue: 0.08)]),
                startPoint: CGPoint(x: -side * 0.5, y: -side), endPoint: CGPoint(x: side * 0.5, y: side)
            ))
            local.stroke(star5, with: .color(.white.opacity(0.55)), lineWidth: max(0.8, side * 0.06))
            return
        case .hibiscus:
            // Broad tropical hibiscus/floral petal with warm central vein.
            var bloom = Path()
            bloom.move(to: CGPoint(x: 0, y: side * 0.85))
            bloom.addCurve(to: CGPoint(x: 0, y: -side * 0.85),
                           control1: CGPoint(x: side * 0.95, y: side * 0.25),
                           control2: CGPoint(x: side * 0.82, y: -side * 0.72))
            bloom.addCurve(to: CGPoint(x: 0, y: side * 0.85),
                           control1: CGPoint(x: -side * 0.82, y: -side * 0.72),
                           control2: CGPoint(x: -side * 0.95, y: side * 0.25))
            bloom.closeSubpath()
            local.fill(bloom, with: .linearGradient(
                Gradient(colors: [particle.color.swiftUI, particle.color.swiftUI.opacity(0.75)]),
                startPoint: CGPoint(x: 0, y: -side * 0.8), endPoint: CGPoint(x: 0, y: side * 0.8)
            ))
            var vein = Path()
            vein.move(to: CGPoint(x: 0, y: side * 0.7))
            vein.addLine(to: CGPoint(x: 0, y: -side * 0.35))
            local.stroke(vein, with: .color(Color(red: 1, green: 0.92, blue: 0.55).opacity(0.55)), lineWidth: max(0.7, side * 0.08))
            return
        case .rectangle: shape = Path(CGRect(x: -side / 2, y: -side * 0.75, width: side, height: side * 1.5))
        }
        local.fill(shape, with: .color(sheetColor))
    }

    /// The six-armed outline of a crystalline snowflake `side` in radius.
    static func crystalPath(_ variant: EffectShapeVariants.Flake, side: Double) -> Path {
        var crystal = Path()
        switch variant {
        case .stellarPlate:
            // Hexagonal stellar plate: delicate inner hexagon + 6 slender tipped rays.
            for arm in 0..<6 {
                let a0 = Double(arm) * .pi / 3
                let a1 = Double(arm + 1) * .pi / 3
                let hexR = side * 0.42
                crystal.move(to: CGPoint(x: cos(a0) * hexR, y: sin(a0) * hexR))
                crystal.addLine(to: CGPoint(x: cos(a1) * hexR, y: sin(a1) * hexR))
                crystal.move(to: .zero)
                crystal.addLine(to: CGPoint(x: cos(a0) * side, y: sin(a0) * side))
                let tipBase = CGPoint(x: cos(a0) * side * 0.74, y: sin(a0) * side * 0.74)
                let tipLen = side * 0.22
                for branchSide in [-1.0, 1.0] {
                    let bAngle = a0 + branchSide * 0.58
                    crystal.move(to: tipBase)
                    crystal.addLine(to: CGPoint(x: tipBase.x + cos(bAngle) * tipLen, y: tipBase.y + sin(bAngle) * tipLen))
                }
            }
        case .fern:
            // Fern-like 6-arm crystal with dual branch tiers.
            for arm in 0..<6 {
                let angle = Double(arm) * .pi / 3
                crystal.move(to: .zero)
                crystal.addLine(to: CGPoint(x: cos(angle) * side, y: sin(angle) * side))
                for (frac, bScale) in [(0.44, 0.28), (0.74, 0.21)] {
                    let base = CGPoint(x: cos(angle) * side * frac, y: sin(angle) * side * frac)
                    let bLen = side * bScale
                    for branchSide in [-1.0, 1.0] {
                        let bAngle = angle + branchSide * 0.62
                        crystal.move(to: base)
                        crystal.addLine(to: CGPoint(x: base.x + cos(bAngle) * bLen, y: base.y + sin(bAngle) * bLen))
                    }
                }
            }
        case .dendrite:
            // Classic 6-arm dendrite with angled chevron branches.
            for arm in 0..<6 {
                let angle = Double(arm) * .pi / 3
                let tip = CGPoint(x: cos(angle) * side, y: sin(angle) * side)
                crystal.move(to: .zero)
                crystal.addLine(to: tip)
                let mid = CGPoint(x: cos(angle) * side * 0.58, y: sin(angle) * side * 0.58)
                let branchLen = side * 0.34
                for branchSide in [-1.0, 1.0] {
                    let bAngle = angle + branchSide * 0.62
                    crystal.move(to: mid)
                    crystal.addLine(to: CGPoint(x: mid.x + cos(bAngle) * branchLen, y: mid.y + sin(bAngle) * branchLen))
                }
            }
        }
        return crystal
    }

    /// One of three botanical leaf species (maple, veined broadleaf, pointed birch), chosen by the particle's phase.
    static func drawPaperLeaf(_ particle: EffectScript.Particle, side: Double, in local: GraphicsContext) {
        let species = Int(abs(particle.phase * 100)) % 3
        if species == 0 {
            var maple = Path()
            maple.move(to: CGPoint(x: 0, y: -side * 1.12))
            maple.addLine(to: CGPoint(x: side * 0.24, y: -side * 0.52))
            maple.addLine(to: CGPoint(x: side * 0.88, y: -side * 0.56))
            maple.addLine(to: CGPoint(x: side * 0.54, y: -side * 0.06))
            maple.addLine(to: CGPoint(x: side * 0.96, y: side * 0.22))
            maple.addLine(to: CGPoint(x: side * 0.46, y: side * 0.44))
            maple.addLine(to: CGPoint(x: side * 0.52, y: side * 0.72))
            maple.addLine(to: CGPoint(x: 0, y: side * 0.56))
            maple.addLine(to: CGPoint(x: -side * 0.52, y: side * 0.72))
            maple.addLine(to: CGPoint(x: -side * 0.46, y: side * 0.44))
            maple.addLine(to: CGPoint(x: -side * 0.96, y: side * 0.22))
            maple.addLine(to: CGPoint(x: -side * 0.54, y: -side * 0.06))
            maple.addLine(to: CGPoint(x: -side * 0.88, y: -side * 0.56))
            maple.addLine(to: CGPoint(x: -side * 0.24, y: -side * 0.52))
            maple.closeSubpath()
            local.fill(maple, with: .color(particle.color.swiftUI))
            var veins = Path()
            veins.move(to: CGPoint(x: 0, y: side * 1.18))
            veins.addLine(to: CGPoint(x: 0, y: -side * 0.82))
            veins.move(to: CGPoint(x: 0, y: side * 0.22))
            veins.addLine(to: CGPoint(x: side * 0.62, y: -side * 0.34))
            veins.move(to: CGPoint(x: 0, y: side * 0.22))
            veins.addLine(to: CGPoint(x: -side * 0.62, y: -side * 0.34))
            veins.move(to: CGPoint(x: 0, y: side * 0.42))
            veins.addLine(to: CGPoint(x: side * 0.66, y: side * 0.18))
            veins.move(to: CGPoint(x: 0, y: side * 0.42))
            veins.addLine(to: CGPoint(x: -side * 0.66, y: side * 0.18))
            local.stroke(veins, with: .color(.black.opacity(0.22)), lineWidth: max(0.55, side * 0.065))
        } else if species == 1 {
            var oval = Path()
            oval.move(to: CGPoint(x: 0, y: -side))
            oval.addCurve(to: CGPoint(x: 0, y: side),
                          control1: CGPoint(x: side * 0.85, y: -side * 0.45),
                          control2: CGPoint(x: side * 0.75, y: side * 0.5))
            oval.addCurve(to: CGPoint(x: 0, y: -side),
                          control1: CGPoint(x: -side * 0.75, y: side * 0.5),
                          control2: CGPoint(x: -side * 0.85, y: -side * 0.45))
            local.fill(oval, with: .color(particle.color.swiftUI))
            var veins = Path()
            veins.move(to: CGPoint(x: 0, y: -side * 0.8))
            veins.addLine(to: CGPoint(x: 0, y: side * 1.2))
            for off in [-0.32, 0.02, 0.34] {
                let py = side * off
                veins.move(to: CGPoint(x: 0, y: py))
                veins.addQuadCurve(to: CGPoint(x: side * 0.48, y: py - side * 0.22),
                                   control: CGPoint(x: side * 0.32, y: py - side * 0.12))
                veins.move(to: CGPoint(x: 0, y: py))
                veins.addQuadCurve(to: CGPoint(x: -side * 0.48, y: py - side * 0.22),
                                   control: CGPoint(x: -side * 0.32, y: py - side * 0.12))
            }
            local.stroke(veins, with: .color(.black.opacity(0.20)), lineWidth: max(0.55, side * 0.065))
        } else {
            var birch = Path()
            birch.move(to: CGPoint(x: 0, y: -side * 1.08))
            birch.addQuadCurve(to: CGPoint(x: 0, y: side * 1.02), control: CGPoint(x: side * 0.72, y: -side * 0.12))
            birch.addQuadCurve(to: CGPoint(x: 0, y: -side * 1.08), control: CGPoint(x: -side * 0.72, y: -side * 0.12))
            local.fill(birch, with: .color(particle.color.swiftUI))
            var rib = Path()
            rib.move(to: CGPoint(x: 0, y: -side * 0.82))
            rib.addLine(to: CGPoint(x: 0, y: side * 1.22))
            local.stroke(rib, with: .color(.black.opacity(0.20)), lineWidth: max(0.55, side * 0.065))
        }
    }
}
