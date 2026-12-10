import SwiftUI

struct DirectionCompassView: View {
    let orientation: CameraOrientationMetadata

    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            compassCanvas
            directionText
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var compassCanvas: some View {
        Canvas { context, size in
            drawCompass(context: &context, size: size)
        }
        .frame(width: 96, height: 96)
        .accessibilityHidden(true)
    }

    private func drawCompass(context: inout GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2 - 4

        let ring = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.stroke(ring, with: .color(LuminousTheme.divider), lineWidth: 1)

        for i in 0..<24 {
            let angle = Double(i) * (Double.pi * 2 / 24.0) - Double.pi / 2
            let isMajor = i % 6 == 0
            let innerR = radius - (isMajor ? 8 : 4)
            var tick = Path()
            tick.move(to: CGPoint(x: center.x + CGFloat(Foundation.cos(angle)) * innerR, y: center.y + CGFloat(Foundation.sin(angle)) * innerR))
            tick.addLine(to: CGPoint(x: center.x + CGFloat(Foundation.cos(angle)) * radius, y: center.y + CGFloat(Foundation.sin(angle)) * radius))
            let tickColor = LuminousTheme.forest.opacity(isMajor ? 0.85 : 0.4)
            context.stroke(tick, with: .color(tickColor), lineWidth: isMajor ? 1.2 : 0.8)
        }

        let cardinals: [(String, Double)] = [("N", -Double.pi / 2), ("E", 0.0), ("S", Double.pi / 2), ("W", Double.pi)]
        for (letter, ang) in cardinals {
            let r = radius - 16
            let pt = CGPoint(x: center.x + CGFloat(Foundation.cos(ang)) * r, y: center.y + CGFloat(Foundation.sin(ang)) * r)
            let letterColor = letter == "N" ? LuminousArchiveTheme.champagneGold : LuminousArchiveTheme.secondaryMuted
            context.draw(
                Text(letter)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(letterColor),
                at: pt
            )
        }

        if let az = orientation.normalizedAzimuth {
            let rad = (az - 90.0) * Double.pi / 180.0
            let tip = CGPoint(x: center.x + CGFloat(Foundation.cos(rad)) * (radius - 10), y: center.y + CGFloat(Foundation.sin(rad)) * (radius - 10))
            let tail = CGPoint(x: center.x - CGFloat(Foundation.cos(rad)) * 10, y: center.y - CGFloat(Foundation.sin(rad)) * 10)
            var needle = Path()
            needle.move(to: tail)
            needle.addLine(to: tip)
            context.stroke(needle, with: .color(LuminousArchiveTheme.champagneGold), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

            let dot = Path(ellipseIn: CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5))
            context.fill(dot, with: .color(LuminousArchiveTheme.champagneGold))
        }
    }

    private var directionText: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let az = orientation.normalizedAzimuth, let abbr = orientation.englishAbbreviation {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Int(az.rounded()))° \(abbr)")
                        .font(.system(size: 26, weight: .regular).monospacedDigit())
                        .foregroundStyle(LuminousTheme.ink)
                    if orientation.referenceFrame == .magneticNorth {
                        Text("磁北")
                            .font(.caption2)
                            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    }
                }
                if let cn = orientation.chineseDirection, let clock = orientation.clockLabel {
                    Text("\(cn) · \(clock)")
                        .font(.subheadline)
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
            } else {
                Text("垂直拍摄")
                    .font(.title3)
                    .foregroundStyle(LuminousTheme.ink)
                Text("镜头接近垂直，水平方位角已省略")
                    .font(.footnote)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }
        }
    }
}

struct CameraPerspectiveView: View {
    let elevationDegrees: Double

    var body: some View {
        let category = PerspectiveCategory.classify(elevationDegrees: elevationDegrees)
        HStack(alignment: .center, spacing: 24) {
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.32, y: size.height * 0.55)
                var horizon = Path()
                horizon.move(to: CGPoint(x: 8, y: center.y))
                horizon.addLine(to: CGPoint(x: size.width - 8, y: center.y))
                context.stroke(horizon, with: .color(LuminousTheme.divider), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

                // Note: positive elevation points upward (-y in Canvas)
                let rad = -elevationDegrees * Double.pi / 180.0
                let len = size.width * 0.52
                let end = CGPoint(x: center.x + cos(rad) * len, y: center.y + sin(rad) * len)

                // Low-opacity FOV wedge
                var sector = Path()
                sector.move(to: center)
                let spread = 14.0 * Double.pi / 180.0
                sector.addLine(to: CGPoint(x: center.x + cos(rad - spread) * len * 0.85, y: center.y + sin(rad - spread) * len * 0.85))
                sector.addLine(to: CGPoint(x: center.x + cos(rad + spread) * len * 0.85, y: center.y + sin(rad + spread) * len * 0.85))
                sector.closeSubpath()
                context.fill(sector, with: .color(LuminousArchiveTheme.champagneGold.opacity(0.14)))

                var axis = Path()
                axis.move(to: center)
                axis.addLine(to: end)
                context.stroke(axis, with: .color(LuminousArchiveTheme.champagneGold), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

                // Simplified camera body silhouette rotated along axis
                var bodyPath = Path(roundedRect: CGRect(x: -10, y: -7, width: 16, height: 14), cornerRadius: 2)
                bodyPath = bodyPath.applying(CGAffineTransform(rotationAngle: rad))
                bodyPath = bodyPath.applying(CGAffineTransform(translationX: center.x, y: center.y))
                context.stroke(bodyPath, with: .color(LuminousTheme.forest), lineWidth: 1.4)
            }
            .frame(width: 96, height: 72)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text("\(category.chineseTitle) \(Int(abs(elevationDegrees).rounded()))°")
                    .font(.system(size: 24, weight: .regular).monospacedDigit())
                    .foregroundStyle(LuminousTheme.ink)
                Text(category.descriptionText)
                    .font(.subheadline)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SolarTrajectoryView: View {
    let solar: SolarMetadata
    let capturedAt: Date
    let latitude: Double?
    let longitude: Double?
    let timeZone: TimeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(solar.lightPeriod.chineseName)
                    .font(.system(size: 22, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                Text(solar.lightPeriod.englishName)
                    .font(.caption2.weight(.medium))
                    .tracking(1.2)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }

            if let latitude, let longitude {
                let points = SolarPositionCalculator.dailyTrajectory(
                    date: capturedAt,
                    latitude: latitude,
                    longitude: longitude,
                    timeZone: timeZone
                )
                Canvas { context, size in
                    let horizonY = size.height * 0.62
                    var horizon = Path()
                    horizon.move(to: CGPoint(x: 0, y: horizonY))
                    horizon.addLine(to: CGPoint(x: size.width, y: horizonY))
                    context.stroke(horizon, with: .color(LuminousTheme.divider), lineWidth: 0.9)

                    var curve = Path()
                    for (idx, pt) in points.enumerated() {
                        let x = CGFloat(pt.hourFraction) * size.width
                        let y = horizonY - CGFloat(pt.elevationDegrees / 90.0) * (size.height * 0.52)
                        if idx == 0 { curve.move(to: CGPoint(x: x, y: y)) }
                        else { curve.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    context.stroke(curve, with: .color(LuminousArchiveTheme.secondaryMuted.opacity(0.65)), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))

                    var cal = Calendar(identifier: .gregorian)
                    cal.timeZone = timeZone
                    let start = cal.startOfDay(for: capturedAt)
                    let frac = min(max(capturedAt.timeIntervalSince(start) / 86400.0, 0), 1)
                    let dotX = CGFloat(frac) * size.width
                    let dotY = horizonY - CGFloat(solar.elevationDegrees / 90.0) * (size.height * 0.52)
                    let dot = Path(ellipseIn: CGRect(x: dotX - 4.5, y: dotY - 4.5, width: 9, height: 9))
                    context.fill(dot, with: .color(LuminousArchiveTheme.champagneGold))
                }
                .frame(height: 84)
                .accessibilityHidden(true)

                HStack {
                    Text(solar.sunrise.map { "日出 \(shortTime($0))" } ?? "极昼/极夜")
                    Spacer()
                    Text(solar.solarNoon.map { "正午 \(shortTime($0))" } ?? "")
                    Spacer()
                    Text(solar.sunset.map { "日落 \(shortTime($0))" } ?? "")
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }

            HStack(spacing: 24) {
                metricItem(label: "太阳高度", value: "\(Int(solar.elevationDegrees.rounded()))°")
                metricItem(label: "太阳方位", value: "\(Int(solar.azimuthDegrees.rounded()))°")
                if let mins = solar.minutesToSunriseOrSunset {
                    let prefix = (solar.sunrise != nil && capturedAt < solar.sunrise!) ? "距离日出" : "距离日落"
                    metricItem(label: prefix, value: "\(mins) min")
                }
            }
        }
    }

    private func metricItem(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            Text(value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(LuminousTheme.ink)
        }
    }

    private func shortTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

struct LunarPhaseView: View {
    let lunar: LunarMetadata

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
                let r = min(rect.width, rect.height) / 2
                let center = CGPoint(x: rect.midX, y: rect.midY)

                // Dark lunar base
                context.fill(Path(ellipseIn: rect), with: .color(LuminousArchiveTheme.lunarDark))

                // Lit portion using horizontal scanlines of true illumination phase
                let k = min(max(lunar.illuminationPercent / 100.0, 0), 1)
                let isWaxing = lunar.lunarAgeDays <= 14.765
                var litPath = Path()
                let steps = 40
                for step in 0...steps {
                    let yNorm = -1.0 + 2.0 * Double(step) / Double(steps)
                    let xCircle = sqrt(max(0, 1.0 - yNorm * yNorm))
                    let termX = xCircle * (1.0 - 2.0 * k)
                    let leftX = isWaxing ? -termX : -xCircle
                    let rightX = isWaxing ? xCircle : termX
                    let yPt = center.y + CGFloat(yNorm) * r
                    let x1 = center.x + CGFloat(min(leftX, rightX)) * r
                    let x2 = center.x + CGFloat(max(leftX, rightX)) * r
                    if x2 > x1 {
                        litPath.addRect(CGRect(x: x1, y: yPt - 0.8, width: x2 - x1, height: 1.6))
                    }
                }
                context.fill(litPath, with: .color(LuminousTheme.paper))
                context.stroke(Path(ellipseIn: rect), with: .color(LuminousTheme.divider), lineWidth: 0.8)
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(lunar.phase.chineseName)
                    .font(.body)
                    .foregroundStyle(LuminousTheme.ink)
                Text("照亮比例 \(Int(lunar.illuminationPercent.rounded()))% · 月龄 \(String(format: "%.1f", lunar.lunarAgeDays)) 天")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

enum MomentSummaryIconKind: Equatable {
    case compass(azimuthDegrees: Double)
    case perspective(elevationDegrees: Double)
    case lunar(illuminationPercent: Double, lunarAgeDays: Double)
    case symbol(name: String, isGoldAccent: Bool)
}

struct MomentSummaryIconView: View {
    let kind: MomentSummaryIconKind
    var size: CGFloat = 26

    var body: some View {
        Group {
            switch kind {
            case .compass(let azimuthDegrees):
                Canvas { context, canvasSize in
                    let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                    let radius = min(canvasSize.width, canvasSize.height) / 2 - 2
                    let ring = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                    context.stroke(ring, with: .color(LuminousTheme.forest.opacity(0.65)), lineWidth: 1.1)

                    var northTick = Path()
                    northTick.move(to: CGPoint(x: center.x, y: center.y - radius))
                    northTick.addLine(to: CGPoint(x: center.x, y: center.y - radius + 3))
                    context.stroke(northTick, with: .color(LuminousTheme.forest), lineWidth: 1.1)

                    let rad = (azimuthDegrees - 90.0) * Double.pi / 180.0
                    let tip = CGPoint(
                        x: center.x + CGFloat(Foundation.cos(rad)) * (radius - 3.5),
                        y: center.y + CGFloat(Foundation.sin(rad)) * (radius - 3.5)
                    )
                    let tail = CGPoint(
                        x: center.x - CGFloat(Foundation.cos(rad)) * 3.5,
                        y: center.y - CGFloat(Foundation.sin(rad)) * 3.5
                    )
                    var needle = Path()
                    needle.move(to: tail)
                    needle.addLine(to: tip)
                    context.stroke(needle, with: .color(LuminousArchiveTheme.champagneGold), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))

                    let dot = Path(ellipseIn: CGRect(x: center.x - 1.5, y: center.y - 1.5, width: 3, height: 3))
                    context.fill(dot, with: .color(LuminousArchiveTheme.champagneGold))
                }
            case .perspective(let elevationDegrees):
                Canvas { context, canvasSize in
                    let center = CGPoint(x: canvasSize.width * 0.34, y: canvasSize.height * 0.56)
                    var horizon = Path()
                    horizon.move(to: CGPoint(x: 2, y: center.y))
                    horizon.addLine(to: CGPoint(x: canvasSize.width - 2, y: center.y))
                    context.stroke(horizon, with: .color(LuminousTheme.divider), style: StrokeStyle(lineWidth: 0.9, dash: [2, 2]))

                    let rad = -elevationDegrees * Double.pi / 180.0
                    let len = canvasSize.width * 0.54
                    let end = CGPoint(
                        x: center.x + CGFloat(Foundation.cos(rad)) * len,
                        y: center.y + CGFloat(Foundation.sin(rad)) * len
                    )
                    var axis = Path()
                    axis.move(to: center)
                    axis.addLine(to: end)
                    context.stroke(axis, with: .color(LuminousArchiveTheme.champagneGold), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

                    let boxSide = max(5, canvasSize.width * 0.24)
                    var bodyPath = Path(roundedRect: CGRect(x: -boxSide * 0.6, y: -boxSide * 0.45, width: boxSide, height: boxSide * 0.9), cornerRadius: 1.5)
                    bodyPath = bodyPath.applying(CGAffineTransform(rotationAngle: rad))
                    bodyPath = bodyPath.applying(CGAffineTransform(translationX: center.x, y: center.y))
                    context.stroke(bodyPath, with: .color(LuminousTheme.forest), lineWidth: 1.1)
                }
            case .lunar(let illuminationPercent, let lunarAgeDays):
                Canvas { context, canvasSize in
                    let rect = CGRect(origin: .zero, size: canvasSize).insetBy(dx: 2, dy: 2)
                    let r = min(rect.width, rect.height) / 2
                    let center = CGPoint(x: rect.midX, y: rect.midY)
                    context.fill(Path(ellipseIn: rect), with: .color(LuminousArchiveTheme.lunarDark))

                    let k = min(max(illuminationPercent / 100.0, 0), 1)
                    let isWaxing = lunarAgeDays <= 14.765
                    var litPath = Path()
                    let steps = 24
                    for step in 0...steps {
                        let yNorm = -1.0 + 2.0 * Double(step) / Double(steps)
                        let xCircle = sqrt(max(0, 1.0 - yNorm * yNorm))
                        let termX = xCircle * (1.0 - 2.0 * k)
                        let leftX = isWaxing ? -termX : -xCircle
                        let rightX = isWaxing ? xCircle : termX
                        let yPt = center.y + CGFloat(yNorm) * r
                        let x1 = center.x + CGFloat(min(leftX, rightX)) * r
                        let x2 = center.x + CGFloat(max(leftX, rightX)) * r
                        if x2 > x1 {
                            litPath.addRect(CGRect(x: x1, y: yPt - 0.8, width: x2 - x1, height: 1.6))
                        }
                    }
                    context.fill(litPath, with: .color(LuminousTheme.paper))
                    context.stroke(Path(ellipseIn: rect), with: .color(LuminousTheme.forest.opacity(0.45)), lineWidth: 0.9)
                }
            case .symbol(let name, let isGoldAccent):
                Image(systemName: name)
                    .font(.system(size: size * 0.85, weight: .light))
                    .foregroundStyle(isGoldAccent ? LuminousArchiveTheme.champagneGold : LuminousTheme.forest)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
