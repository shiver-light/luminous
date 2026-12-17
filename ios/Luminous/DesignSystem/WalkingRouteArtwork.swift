import SwiftUI
import UIKit

/// 统一「偶然的散步」矢量路线图形组件（归一化 ViewBox: 120 x 90, 4:3）
struct WalkingRouteArtwork: View {
    let visual: ThemeVisual?
    let size: ThemeDisplaySize
    var animated: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startOpacity: Double = 1.0
    @State private var pathProgress: CGFloat = 1.0
    @State private var endOpacity: Double = 1.0
    @State private var hasAnimatedForID: String?

    private var palette: WalkingRoutePalette {
        WalkingRoutePalette.current
    }

    private var spec: WalkingRouteSpec {
        WalkingRouteSpec.build(from: visual)
    }

    private var strokeScale: CGFloat {
        switch size {
        case .full: return 1.0
        case .compact: return 1.15
        case .detail: return 1.2
        }
    }

    var body: some View {
        let currentSpec = spec
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let sx = w / 120.0
            let sy = h / 90.0
            let scale = min(sx, sy)
            let ox = (w - 120.0 * scale) * 0.5
            let oy = (h - 90.0 * scale) * 0.5
            let mapPt: (CGPoint) -> CGPoint = { pt in
                CGPoint(x: ox + pt.x * scale, y: oy + pt.y * scale)
            }

            ZStack {
                // 1. Secondary / auxiliary dashed or low-opacity paths
                ForEach(Array(currentSpec.auxiliaryPaths.enumerated()), id: \.offset) { _, aux in
                    let cgPath = aux.cgPath(mapping: mapPt)
                    Path(cgPath)
                        .stroke(
                            palette.secondaryPath.opacity(aux.opacity),
                            style: StrokeStyle(
                                lineWidth: aux.lineWidth * scale * strokeScale,
                                lineCap: .round,
                                lineJoin: .round,
                                dash: aux.dashed ? [3.6 * scale * strokeScale, 3.2 * scale * strokeScale] : []
                            )
                        )
                        .opacity(pathProgress > 0.05 ? 1.0 : 0.0)
                }

                // 2. Primary route path (supports trim animation when full & animated)
                let mainPath = Path(currentSpec.primaryPath.cgPath(mapping: mapPt))
                mainPath
                    .trimmedPath(from: 0, to: pathProgress)
                    .stroke(
                        palette.primaryPath,
                        style: StrokeStyle(
                            lineWidth: currentSpec.primaryLineWidth * scale * strokeScale,
                            lineCap: .round,
                            lineJoin: .round,
                            dash: currentSpec.primaryDashed ? [4.0 * scale * strokeScale, 3.4 * scale * strokeScale] : []
                        )
                    )

                // 3. Intermediate dots & target symbols / arrows
                ForEach(Array(currentSpec.dots.enumerated()), id: \.offset) { _, dot in
                    let p = mapPt(dot.center)
                    let r = dot.radius * scale * strokeScale
                    Circle()
                        .fill(dot.useEndAccent ? palette.endPoint : palette.primaryPath.opacity(dot.opacity))
                        .frame(width: r * 2, height: r * 2)
                        .position(p)
                        .opacity(pathProgress > 0.55 ? 1.0 : 0.0)
                }

                // 4. Start point (solid circle)
                if let start = currentSpec.startPoint {
                    let p = mapPt(start)
                    let r: CGFloat = 2.8 * scale * strokeScale
                    Circle()
                        .fill(palette.startPoint)
                        .frame(width: r * 2, height: r * 2)
                        .position(p)
                        .opacity(startOpacity)
                }

                // 5. End point (hollow circle or pause double-ring)
                if let end = currentSpec.endPoint {
                    let p = mapPt(end)
                    let r: CGFloat = currentSpec.endRadius * scale * strokeScale
                    ZStack {
                        if currentSpec.isPauseEnd {
                            Circle()
                                .fill(palette.endPoint)
                                .frame(width: r * 1.3, height: r * 1.3)
                            Circle()
                                .stroke(palette.primaryPath.opacity(0.45), lineWidth: 0.9 * scale * strokeScale)
                                .frame(width: r * 2.5, height: r * 2.5)
                        } else {
                            Circle()
                                .fill(LuminousTheme.paper)
                                .frame(width: r * 2, height: r * 2)
                            Circle()
                                .stroke(palette.endPoint, lineWidth: 1.45 * scale * strokeScale)
                                .frame(width: r * 2, height: r * 2)
                        }
                    }
                    .position(p)
                    .opacity(endOpacity)
                }
            }
        }
        .aspectRatio(4.0 / 3.0, contentMode: .fit)
        .onAppear {
            triggerAnimationIfNeeded()
        }
        .onChange(of: visual?.variant) { _, _ in
            triggerAnimationIfNeeded()
        }
    }

    private func triggerAnimationIfNeeded() {
        let key = "\(visual?.subtype ?? "")_\(visual?.variant ?? "")_\(visual?.visualSeed ?? 0)"
        guard animated, size == .full, !reduceMotion, hasAnimatedForID != key else {
            startOpacity = 1.0
            pathProgress = 1.0
            endOpacity = 1.0
            return
        }
        hasAnimatedForID = key
        startOpacity = 0.0
        pathProgress = 0.0
        endOpacity = 0.0

        withAnimation(.easeInOut(duration: 0.12)) {
            startOpacity = 1.0
        }
        withAnimation(.easeInOut(duration: 0.56).delay(0.10)) {
            pathProgress = 1.0
        }
        withAnimation(.easeInOut(duration: 0.15).delay(0.66)) {
            endOpacity = 1.0
        }
    }
}

private struct WalkingRoutePalette {
    let primaryPath: Color
    let secondaryPath: Color
    let startPoint: Color
    let endPoint: Color

    static var current: WalkingRoutePalette {
        WalkingRoutePalette(
            primaryPath: themedColor(editorialLight: 0x34423A, editorialDark: 0xDED9CD, botanical: 0x40533C, darkroom: 0xDED9CD),
            secondaryPath: themedColor(editorialLight: 0xA4ACA4, editorialDark: 0x787971, botanical: 0x98A58A, darkroom: 0x787971),
            startPoint: themedColor(editorialLight: 0x34423A, editorialDark: 0xDED9CD, botanical: 0x40533C, darkroom: 0xDED9CD),
            endPoint: themedColor(editorialLight: 0xA16E48, editorialDark: 0xC58669, botanical: 0x99734D, darkroom: 0xC58669)
        )
    }

    private static func themedColor(editorialLight: UInt32, editorialDark: UInt32, botanical: UInt32, darkroom: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let app = LuminousAppearance.from(rawValue: UserDefaults.standard.string(forKey: "appAppearance"))
            switch app {
            case .editorial:
                return traits.userInterfaceStyle == .dark ? UIColor(hex: editorialDark) : UIColor(hex: editorialLight)
            case .botanical:
                return UIColor(hex: botanical)
            case .darkroom:
                return UIColor(hex: darkroom)
            }
        })
    }
}

// MARK: - Normalized Path Specification (ViewBox 120 x 90)

private enum RouteCommand {
    case move(CGPoint)
    case line(CGPoint)
    case quad(to: CGPoint, control: CGPoint)
    case cubic(to: CGPoint, c1: CGPoint, c2: CGPoint)
}

private struct RouteSegment {
    var commands: [RouteCommand]
    var dashed: Bool = false
    var lineWidth: CGFloat = 1.0
    var opacity: Double = 0.85

    func cgPath(mapping map: (CGPoint) -> CGPoint) -> CGPath {
        let p = CGMutablePath()
        for cmd in commands {
            switch cmd {
            case .move(let pt): p.move(to: map(pt))
            case .line(let pt): p.addLine(to: map(pt))
            case .quad(let to, let ctrl): p.addQuadCurve(to: map(to), control: map(ctrl))
            case .cubic(let to, let c1, let c2): p.addCurve(to: map(to), control1: map(c1), control2: map(c2))
            }
        }
        return p
    }
}

private struct RouteDot {
    var center: CGPoint
    var radius: CGFloat = 1.6
    var opacity: Double = 0.85
    var useEndAccent: Bool = false
}

private struct WalkingRouteSpec {
    var primaryPath: RouteSegment
    var primaryLineWidth: CGFloat = 1.55
    var primaryDashed: Bool = false
    var auxiliaryPaths: [RouteSegment] = []
    var dots: [RouteDot] = []
    var startPoint: CGPoint?
    var endPoint: CGPoint?
    var endRadius: CGFloat = 4.2
    var isPauseEnd: Bool = false

    static func build(from visual: ThemeVisual?) -> WalkingRouteSpec {
        let subtype = visual?.subtype ?? "chance"
        let variant = visual?.variant ?? "organicDrift"
        let minutes = visual?.durationMinutes ?? 5
        let targetSymbol = visual?.targetSymbol
        let seed = visual?.visualSeed ?? 1

        switch subtype {
        case "turn":
            return buildTurn(variant: variant)
        case "distance":
            return buildDistance(variant: variant, distanceLevel: visual?.distanceLevel ?? 2, targetSymbol: targetSymbol)
        case "duration":
            return buildDuration(variant: variant, minutes: minutes)
        case "reverse":
            return buildReverse(variant: variant, targetSymbol: targetSymbol)
        case "explore":
            return buildExplore(variant: variant)
        case "seek":
            return buildSeek(targetSymbol: targetSymbol ?? "light", seed: seed)
        case "follow":
            return buildFollow(variant: variant)
        case "pause":
            return buildPause(variant: variant)
        case "detour":
            return buildDetour(variant: variant)
        default:
            return buildChance(variant: variant, seed: seed)
        }
    }

    private static func roundedPolyline(_ pts: [CGPoint], radius: CGFloat = 5.0) -> [RouteCommand] {
        guard pts.count >= 2 else { return [] }
        if pts.count == 2 { return [.move(pts[0]), .line(pts[1])] }
        var cmds: [RouteCommand] = [.move(pts[0])]
        for i in 1..<(pts.count - 1) {
            let prev = pts[i - 1]
            let curr = pts[i]
            let next = pts[i + 1]
            let v1 = CGVector(dx: prev.x - curr.x, dy: prev.y - curr.y)
            let v2 = CGVector(dx: next.x - curr.x, dy: next.y - curr.y)
            let len1 = hypot(v1.dx, v1.dy)
            let len2 = hypot(v2.dx, v2.dy)
            let r = min(radius, len1 * 0.4, len2 * 0.4)
            let pIn = CGPoint(x: curr.x + v1.dx / max(len1, 0.01) * r, y: curr.y + v1.dy / max(len1, 0.01) * r)
            let pOut = CGPoint(x: curr.x + v2.dx / max(len2, 0.01) * r, y: curr.y + v2.dy / max(len2, 0.01) * r)
            cmds.append(.line(pIn))
            cmds.append(.quad(to: pOut, control: curr))
        }
        cmds.append(.line(pts.last!))
        return cmds
    }

    private static func arrowHead(at tip: CGPoint, angle: CGFloat, length: CGFloat = 5.2) -> RouteSegment {
        let spread: CGFloat = .pi * 0.78
        let p1 = CGPoint(x: tip.x + cos(angle + spread) * length, y: tip.y + sin(angle + spread) * length)
        let p2 = CGPoint(x: tip.x + cos(angle - spread) * length, y: tip.y + sin(angle - spread) * length)
        return RouteSegment(commands: [.move(p1), .line(tip), .line(p2)], dashed: false, lineWidth: 1.3, opacity: 0.95)
    }

    private static func arcCommands(center: CGPoint, radius: CGFloat, startDeg: CGFloat, endDeg: CGFloat, steps: Int = 28) -> [RouteCommand] {
        var cmds: [RouteCommand] = []
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let rad = (startDeg + (endDeg - startDeg) * t) * .pi / 180.0
            let pt = CGPoint(x: center.x + cos(rad) * radius, y: center.y + sin(rad) * radius)
            cmds.append(i == 0 ? .move(pt) : .line(pt))
        }
        return cmds
    }

    private static func targetSymbolSegment(_ symbol: String?, near center: CGPoint) -> [RouteSegment] {
        guard let symbol else { return [] }
        switch symbol {
        case "water":
            return [
                RouteSegment(commands: [.move(CGPoint(x: center.x - 10, y: center.y + 8)), .quad(to: CGPoint(x: center.x + 10, y: center.y + 8), control: CGPoint(x: center.x, y: center.y + 5))], lineWidth: 0.95, opacity: 0.75),
                RouteSegment(commands: [.move(CGPoint(x: center.x - 7, y: center.y + 12)), .quad(to: CGPoint(x: center.x + 7, y: center.y + 12), control: CGPoint(x: center.x, y: center.y + 10))], lineWidth: 0.95, opacity: 0.60),
            ]
        case "tree":
            return [
                RouteSegment(commands: [.move(CGPoint(x: center.x, y: center.y + 6)), .line(CGPoint(x: center.x, y: center.y - 8)), .move(CGPoint(x: center.x, y: center.y - 2)), .line(CGPoint(x: center.x - 5, y: center.y - 6)), .move(CGPoint(x: center.x, y: center.y - 4)), .line(CGPoint(x: center.x + 5, y: center.y - 7))], lineWidth: 1.0, opacity: 0.75),
            ]
        case "door":
            return [
                RouteSegment(commands: [.move(CGPoint(x: center.x - 5, y: center.y + 7)), .line(CGPoint(x: center.x - 5, y: center.y - 6)), .line(CGPoint(x: center.x + 5, y: center.y - 6)), .line(CGPoint(x: center.x + 5, y: center.y + 7))], lineWidth: 1.0, opacity: 0.75),
            ]
        case "light":
            return [
                RouteSegment(commands: [
                    .move(CGPoint(x: center.x, y: center.y - 8)), .line(CGPoint(x: center.x, y: center.y - 12)),
                    .move(CGPoint(x: center.x + 6, y: center.y - 6)), .line(CGPoint(x: center.x + 9, y: center.y - 9)),
                    .move(CGPoint(x: center.x - 6, y: center.y - 6)), .line(CGPoint(x: center.x - 9, y: center.y - 9)),
                ], lineWidth: 0.95, opacity: 0.75),
            ]
        case "bench":
            return [
                RouteSegment(commands: [.move(CGPoint(x: center.x - 7, y: center.y + 7)), .line(CGPoint(x: center.x + 7, y: center.y + 7)), .move(CGPoint(x: center.x - 7, y: center.y + 10)), .line(CGPoint(x: center.x + 7, y: center.y + 10))], lineWidth: 1.0, opacity: 0.75),
            ]
        case "flower":
            var cmds: [RouteCommand] = []
            for k in 0..<5 {
                let a = CGFloat(k) * (2.0 * .pi / 5.0) - .pi / 2.0
                cmds.append(.move(CGPoint(x: center.x + cos(a) * 5.5, y: center.y + sin(a) * 5.5)))
                cmds.append(.line(CGPoint(x: center.x + cos(a) * 9.0, y: center.y + sin(a) * 9.0)))
            }
            return [RouteSegment(commands: cmds, lineWidth: 1.0, opacity: 0.75)]
        case "window":
            return [
                RouteSegment(commands: [
                    .move(CGPoint(x: center.x - 6, y: center.y - 6)), .line(CGPoint(x: center.x + 6, y: center.y - 6)),
                    .line(CGPoint(x: center.x + 6, y: center.y + 6)), .line(CGPoint(x: center.x - 6, y: center.y + 6)), .line(CGPoint(x: center.x - 6, y: center.y - 6)),
                    .move(CGPoint(x: center.x, y: center.y - 6)), .line(CGPoint(x: center.x, y: center.y + 6)),
                    .move(CGPoint(x: center.x - 6, y: center.y)), .line(CGPoint(x: center.x + 6, y: center.y)),
                ], lineWidth: 0.9, opacity: 0.70),
            ]
        case "reflection":
            return [
                RouteSegment(commands: [
                    .move(CGPoint(x: center.x - 8, y: center.y + 7)), .line(CGPoint(x: center.x + 8, y: center.y + 7)),
                    .move(CGPoint(x: center.x - 5, y: center.y + 11)), .line(CGPoint(x: center.x + 5, y: center.y + 11)),
                ], dashed: true, lineWidth: 0.95, opacity: 0.70),
            ]
        default:
            return [
                RouteSegment(commands: [.move(CGPoint(x: center.x - 6, y: center.y + 8)), .line(CGPoint(x: center.x + 6, y: center.y + 8))], lineWidth: 0.95, opacity: 0.65),
            ]
        }
    }

    // 7.1 turn
    private static func buildTurn(variant: String) -> WalkingRouteSpec {
        let pts: [CGPoint]
        var aux: [RouteSegment] = []
        switch variant {
        case "doubleLeft":
            pts = [CGPoint(x: 78, y: 74), CGPoint(x: 78, y: 24), CGPoint(x: 34, y: 24), CGPoint(x: 34, y: 60)]
        case "singleRight", "forkRight", "forwardUntilTurn":
            pts = [CGPoint(x: 42, y: 74), CGPoint(x: 42, y: 32), CGPoint(x: 90, y: 32)]
            if variant == "forkRight" {
                aux.append(RouteSegment(commands: [.move(CGPoint(x: 42, y: 32)), .line(CGPoint(x: 42, y: 18))], dashed: true, lineWidth: 1.0, opacity: 0.65))
            }
        case "leftRight":
            pts = [CGPoint(x: 76, y: 74), CGPoint(x: 76, y: 48), CGPoint(x: 44, y: 48), CGPoint(x: 44, y: 20)]
        case "rightLeft":
            pts = [CGPoint(x: 44, y: 74), CGPoint(x: 44, y: 48), CGPoint(x: 76, y: 48), CGPoint(x: 76, y: 20)]
        case "secondTurn":
            pts = [CGPoint(x: 44, y: 74), CGPoint(x: 44, y: 28), CGPoint(x: 86, y: 28)]
            aux.append(RouteSegment(commands: [.move(CGPoint(x: 44, y: 52)), .line(CGPoint(x: 70, y: 52))], dashed: true, lineWidth: 1.0, opacity: 0.6))
        case "zigzag":
            pts = [CGPoint(x: 32, y: 72), CGPoint(x: 32, y: 48), CGPoint(x: 64, y: 48), CGPoint(x: 64, y: 24), CGPoint(x: 92, y: 24)]
        default: // singleLeft / cornerLeft
            pts = [CGPoint(x: 76, y: 74), CGPoint(x: 76, y: 32), CGPoint(x: 30, y: 32)]
        }
        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: roundedPolyline(pts, radius: 6.0)),
            auxiliaryPaths: aux,
            startPoint: pts.first,
            endPoint: pts.last
        )
    }

    // 7.2 distance
    private static func buildDistance(variant: String, distanceLevel: Int, targetSymbol: String?) -> WalkingRouteSpec {
        let start: CGPoint
        let end: CGPoint
        switch distanceLevel {
        case 1: start = CGPoint(x: 34, y: 48); end = CGPoint(x: 86, y: 44)
        case 3: start = CGPoint(x: 18, y: 52); end = CGPoint(x: 102, y: 38)
        default: start = CGPoint(x: 24, y: 50); end = CGPoint(x: 96, y: 42)
        }

        var aux: [RouteSegment] = []
        let ticks = variant == "segmentedDistance" ? 4 : (variant == "threeMarkers" ? 3 : 2)
        for i in 1...ticks {
            let t = CGFloat(i) / CGFloat(ticks + 1)
            let px = start.x + (end.x - start.x) * t
            let py = start.y + (end.y - start.y) * t
            aux.append(RouteSegment(commands: [.move(CGPoint(x: px, y: py - 3.5)), .line(CGPoint(x: px, y: py + 3.5))], lineWidth: 0.9, opacity: 0.65))
        }
        if variant == "streetEnd" {
            aux.append(RouteSegment(commands: [.move(CGPoint(x: end.x, y: end.y - 12)), .line(CGPoint(x: end.x, y: end.y + 12))], lineWidth: 1.0, opacity: 0.7))
        }
        aux.append(contentsOf: targetSymbolSegment(targetSymbol, near: CGPoint(x: end.x - 4, y: end.y - 12)))

        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: [.move(start), .line(end)]),
            primaryDashed: true,
            auxiliaryPaths: aux,
            startPoint: start,
            endPoint: end
        )
    }

    // 7.3 duration
    private static func buildDuration(variant: String, minutes: Int) -> WalkingRouteSpec {
        let center = CGPoint(x: 48, y: 45)
        let r: CGFloat = 20
        let sweep = min(300.0, max(32.0, CGFloat(minutes) / 15.0 * 270.0))
        let startDeg: CGFloat = -90.0
        let endDeg = startDeg + sweep
        let endRad = endDeg * .pi / 180.0
        let arcEnd = CGPoint(x: center.x + cos(endRad) * r, y: center.y + sin(endRad) * r)
        let routeTail = CGPoint(x: 96, y: variant == "arcShort" ? 28 : 48)

        var cmds = arcCommands(center: center, radius: r, startDeg: startDeg, endDeg: endDeg)
        cmds.append(.quad(to: routeTail, control: CGPoint(x: (arcEnd.x + routeTail.x) * 0.5, y: arcEnd.y - 6)))

        let dialBg = RouteSegment(commands: arcCommands(center: center, radius: r, startDeg: 0, endDeg: 355), dashed: true, lineWidth: 0.9, opacity: 0.45)
        let hand = RouteSegment(commands: [.move(center), .line(CGPoint(x: center.x + cos(endRad) * (r * 0.65), y: center.y + sin(endRad) * (r * 0.65)))], lineWidth: 1.0, opacity: 0.7)

        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: cmds),
            auxiliaryPaths: [dialBg, hand],
            startPoint: CGPoint(x: center.x, y: center.y - r),
            endPoint: routeTail
        )
    }

    // 7.4 reverse
    private static func buildReverse(variant: String, targetSymbol: String?) -> WalkingRouteSpec {
        let start = CGPoint(x: 28, y: 62)
        let end: CGPoint
        let cmds: [RouteCommand]
        var aux: [RouteSegment] = []

        switch variant {
        case "halfCircle", "curvedReturn":
            end = CGPoint(x: 34, y: 30)
            cmds = [.move(start), .cubic(to: end, c1: CGPoint(x: 98, y: 74), c2: CGPoint(x: 98, y: 18))]
            aux.append(arrowHead(at: end, angle: .pi))
        case "reverseArrow", "retracePath":
            let apex = CGPoint(x: 86, y: 32)
            end = CGPoint(x: 42, y: 48)
            cmds = [.move(start), .line(apex), .quad(to: end, control: CGPoint(x: 78, y: 48))]
            aux.append(arrowHead(at: end, angle: .pi - 0.1))
        default: // uTurn
            end = CGPoint(x: 44, y: 26)
            cmds = roundedPolyline([start, CGPoint(x: 86, y: 62), CGPoint(x: 86, y: 26), end], radius: 10.0)
            aux.append(arrowHead(at: end, angle: .pi))
        }
        aux.append(contentsOf: targetSymbolSegment(targetSymbol, near: CGPoint(x: 94, y: 38)))

        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: cmds),
            auxiliaryPaths: aux,
            startPoint: start,
            endPoint: end
        )
    }

    // 7.5 explore
    private static func buildExplore(variant: String) -> WalkingRouteSpec {
        let start = CGPoint(x: 24, y: 68)
        let split = CGPoint(x: 54, y: 46)
        let mainEnd = variant == "unknownPath" ? CGPoint(x: 92, y: 22) : CGPoint(x: 96, y: 32)
        let branch1 = RouteSegment(commands: [.move(split), .quad(to: CGPoint(x: 86, y: 64), control: CGPoint(x: 74, y: 58))], dashed: true, lineWidth: 1.0, opacity: 0.7)
        var aux = [branch1]
        if variant == "threeWays" || variant == "wandering" {
            aux.append(RouteSegment(commands: [.move(split), .quad(to: CGPoint(x: 56, y: 18), control: CGPoint(x: 48, y: 28))], dashed: true, lineWidth: 1.0, opacity: 0.55))
        }

        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: [.move(start), .line(split), .quad(to: mainEnd, control: CGPoint(x: 74, y: 30))]),
            auxiliaryPaths: aux,
            startPoint: start,
            endPoint: mainEnd
        )
    }

    // 7.6 seek
    private static func buildSeek(targetSymbol: String, seed: Int) -> WalkingRouteSpec {
        let start = CGPoint(x: 22, y: 64)
        let end = CGPoint(x: 86, y: 34)
        let c1 = CGPoint(x: 42 + CGFloat(seed % 10), y: 24)
        let c2 = CGPoint(x: 64, y: 68 - CGFloat(seed % 12))
        let aux = targetSymbolSegment(targetSymbol, near: CGPoint(x: end.x + 2, y: end.y))
        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: [.move(start), .cubic(to: end, c1: c1, c2: c2)]),
            auxiliaryPaths: aux,
            startPoint: start,
            endPoint: end
        )
    }

    // 7.7 follow
    private static func buildFollow(variant: String) -> WalkingRouteSpec {
        let start = CGPoint(x: 22, y: 60)
        let end = variant == "openSky" ? CGPoint(x: 92, y: 22) : CGPoint(x: 98, y: 34)
        let ctrl = CGPoint(x: 58, y: variant == "wind" ? 26 : 52)
        var aux: [RouteSegment] = [
            arrowHead(at: CGPoint(x: 52, y: 47), angle: -0.25, length: 4.5),
            arrowHead(at: CGPoint(x: 76, y: 40), angle: -0.32, length: 4.5),
        ]
        if variant == "wind" {
            aux.append(RouteSegment(commands: [.move(CGPoint(x: 28, y: 44)), .quad(to: CGPoint(x: 88, y: 22), control: CGPoint(x: 58, y: 18))], dashed: true, lineWidth: 0.9, opacity: 0.55))
        } else if variant == "trees" || variant == "shadow" {
            for x in [44, 62, 80] {
                aux.append(RouteSegment(commands: [.move(CGPoint(x: CGFloat(x), y: 24)), .line(CGPoint(x: CGFloat(x), y: 32))], lineWidth: 0.95, opacity: 0.6))
            }
        }
        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: [.move(start), .quad(to: end, control: ctrl)]),
            auxiliaryPaths: aux,
            startPoint: start,
            endPoint: end
        )
    }

    // 7.8 pause
    private static func buildPause(variant: String) -> WalkingRouteSpec {
        let start = CGPoint(x: 26, y: 54)
        let end = variant == "skyPause" ? CGPoint(x: 78, y: 34) : CGPoint(x: 84, y: 48)
        let pauseBar = RouteSegment(commands: [.move(CGPoint(x: end.x - 10, y: end.y + 12)), .line(CGPoint(x: end.x + 10, y: end.y + 12))], lineWidth: 0.9, opacity: 0.55)
        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: [.move(start), .quad(to: end, control: CGPoint(x: 54, y: 52))]),
            primaryDashed: true,
            auxiliaryPaths: [pauseBar],
            startPoint: start,
            endPoint: end,
            endRadius: 4.6,
            isPauseEnd: true
        )
    }

    // 7.9 detour
    private static func buildDetour(variant: String) -> WalkingRouteSpec {
        if variant == "blockLoop" {
            let pts = [CGPoint(x: 34, y: 66), CGPoint(x: 34, y: 24), CGPoint(x: 88, y: 24), CGPoint(x: 88, y: 66), CGPoint(x: 48, y: 66)]
            return WalkingRouteSpec(
                primaryPath: RouteSegment(commands: roundedPolyline(pts, radius: 7.0)),
                startPoint: pts.first,
                endPoint: pts.last
            )
        }
        let center = CGPoint(x: 60, y: 45)
        let cmds = arcCommands(center: center, radius: 24, startDeg: 145, endDeg: 470)
        let start = CGPoint(x: center.x + cos(145 * .pi / 180) * 24, y: center.y + sin(145 * .pi / 180) * 24)
        let end = CGPoint(x: center.x + cos(470 * .pi / 180) * 24, y: center.y + sin(470 * .pi / 180) * 24)
        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: cmds),
            startPoint: start,
            endPoint: end
        )
    }

    // 7.10 chance
    private static func buildChance(variant: String, seed: Int) -> WalkingRouteSpec {
        let jitter = CGFloat((seed % 11) - 5)
        let start = CGPoint(x: 22, y: 62 + jitter * 0.5)
        let end = CGPoint(x: 96, y: 30 - jitter * 0.5)
        let c1 = CGPoint(x: 44, y: 24 + jitter)
        let c2 = CGPoint(x: 72, y: 68 - jitter)
        var aux: [RouteSegment] = []
        if variant == "branchedDrift" {
            aux.append(RouteSegment(commands: [.move(CGPoint(x: 58, y: 46)), .quad(to: CGPoint(x: 82, y: 66), control: CGPoint(x: 74, y: 50))], dashed: true, lineWidth: 1.0, opacity: 0.65))
        }
        let dots = [
            RouteDot(center: CGPoint(x: 44, y: 42 + jitter * 0.3), radius: 1.6, opacity: 0.75),
            RouteDot(center: CGPoint(x: 68, y: 48 - jitter * 0.3), radius: 1.6, opacity: 0.75),
        ]
        return WalkingRouteSpec(
            primaryPath: RouteSegment(commands: [.move(start), .cubic(to: end, c1: c1, c2: c2)]),
            primaryDashed: variant == "dottedDrift",
            auxiliaryPaths: aux,
            dots: dots,
            startPoint: start,
            endPoint: end
        )
    }
}
