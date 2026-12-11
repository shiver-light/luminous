import SwiftUI
import UIKit

enum ArchiveSectionKind: String, Hashable {
    case direction
    case atmosphere
    case lightAndSky
    case perspective
    case camera
    case location
}

enum MomentSummaryFieldType: String, Hashable, CaseIterable {
    case direction
    case weather
    case lightPeriod
    case perspective
    case lunarPhase
    case focalLength
    case shutterSpeed
    case iso
}

struct MomentSummaryItem: Identifiable, Equatable {
    let id: MomentSummaryFieldType
    let priority: Int
    let icon: MomentSummaryIconKind
    let valueText: String
    let labelText: String
    let targetSection: ArchiveSectionKind
    let accessibilityText: String
}

enum MomentSummarySelector {
    static func select(from moment: MomentMetadata) -> [MomentSummaryItem] {
        var result: [MomentSummaryItem] = []

        // P1: 拍摄方向
        if let orientation = moment.cameraOrientation,
           let az = orientation.normalizedAzimuth,
           let cn = orientation.chineseDirection {
            let deg = Int(az.rounded())
            result.append(MomentSummaryItem(
                id: .direction,
                priority: 1,
                icon: .compass(azimuthDegrees: az),
                valueText: "\(cn) \(deg)°",
                labelText: "方向",
                targetSection: .direction,
                accessibilityText: "拍摄方向：\(cn)\(deg)度"
            ))
        }

        // P2: 当时天气
        if let weather = moment.weather,
           weather.status == .available,
           let temp = weather.temperatureCelsius {
            let cond = weather.condition ?? ""
            let tempText = "\(Int(temp.rounded()))°C"
            let label = cond.isEmpty ? tempText : "\(cond)\(tempText)"
            result.append(MomentSummaryItem(
                id: .weather,
                priority: 2,
                icon: .symbol(name: weather.symbolName ?? "cloud", isGoldAccent: false),
                valueText: label,
                labelText: "天气",
                targetSection: .atmosphere,
                accessibilityText: "当时天气：\(label)"
            ))
        }

        // P3: 自然光照时段
        if let solar = moment.solarPosition {
            result.append(MomentSummaryItem(
                id: .lightPeriod,
                priority: 3,
                icon: .symbol(name: solar.lightPeriod.symbolName, isGoldAccent: true),
                valueText: solar.lightPeriod.chineseName,
                labelText: "光照",
                targetSection: .lightAndSky,
                accessibilityText: "自然光照：\(solar.lightPeriod.chineseName)"
            ))
        }

        // P4: 拍摄姿态
        if let orientation = moment.cameraOrientation,
           orientation.isValid,
           orientation.elevationDegrees.isFinite {
            let category = orientation.perspectiveCategory
            let angle = Int(abs(orientation.elevationDegrees).rounded())
            let value = "\(category.chineseTitle)\(angle)°"
            result.append(MomentSummaryItem(
                id: .perspective,
                priority: 4,
                icon: .perspective(elevationDegrees: orientation.elevationDegrees),
                valueText: value,
                labelText: "姿态",
                targetSection: .perspective,
                accessibilityText: "拍摄姿态：\(value)"
            ))
        }

        // P5: 月相
        if let lunar = moment.lunarPhase {
            result.append(MomentSummaryItem(
                id: .lunarPhase,
                priority: 5,
                icon: .lunar(illuminationPercent: lunar.illuminationPercent, lunarAgeDays: lunar.lunarAgeDays),
                valueText: lunar.phase.chineseName,
                labelText: "月相",
                targetSection: .lightAndSky,
                accessibilityText: "月相：\(lunar.phase.chineseName)"
            ))
        }

        // P6: 35mm 等效焦距
        if let exif = moment.cameraEXIF,
           let focal = exif.formattedLens {
            result.append(MomentSummaryItem(
                id: .focalLength,
                priority: 6,
                icon: .symbol(name: "camera.aperture", isGoldAccent: false),
                valueText: focal,
                labelText: "焦距",
                targetSection: .camera,
                accessibilityText: "焦距：\(focal)"
            ))
        }

        // P7: 曝光时间
        if let exif = moment.cameraEXIF,
           let shutter = exif.formattedShutter {
            result.append(MomentSummaryItem(
                id: .shutterSpeed,
                priority: 7,
                icon: .symbol(name: "timer", isGoldAccent: false),
                valueText: shutter,
                labelText: "快门",
                targetSection: .camera,
                accessibilityText: "曝光时间：\(shutter)"
            ))
        }

        // P8: ISO
        if let exif = moment.cameraEXIF,
           let iso = exif.iso {
            let value = "ISO \(iso)"
            result.append(MomentSummaryItem(
                id: .iso,
                priority: 8,
                icon: .symbol(name: "dial.low", isGoldAccent: false),
                valueText: value,
                labelText: "感光度",
                targetSection: .camera,
                accessibilityText: "感光度：\(iso)"
            ))
        }

        return Array(result.prefix(3))
    }
}

struct MomentSummaryView: View {
    let items: [MomentSummaryItem]
    let onSelectSection: (ArchiveSectionKind) -> Void

    init(moment: MomentMetadata, onSelectSection: @escaping (ArchiveSectionKind) -> Void) {
        self.items = MomentSummarySelector.select(from: moment)
        self.onSelectSection = onSelectSection
    }

    init(items: [MomentSummaryItem], onSelectSection: @escaping (ArchiveSectionKind) -> Void) {
        self.items = items
        self.onSelectSection = onSelectSection
    }

    var body: some View {
        if items.count >= 2 {
            VStack(spacing: 0) {
                SettingsDivider(subtle: false)
                    .padding(.bottom, 14)

                HStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        Button {
                            onSelectSection(item.targetSection)
                        } label: {
                            VStack(spacing: 7) {
                                MomentSummaryIconView(kind: item.icon, size: 26)
                                VStack(spacing: 3) {
                                    Text(item.valueText)
                                        .font(.system(size: 15).monospacedDigit())
                                        .foregroundStyle(LuminousTheme.ink)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                    Text(item.labelText)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.accessibilityText)

                        if index < items.count - 1 {
                            Rectangle()
                                .fill(LuminousTheme.divider)
                                .frame(width: 0.6, height: 38)
                        }
                    }
                }
                .padding(.bottom, 14)
            }
        }
    }
}

struct MomentArchiveView: View {
    let moment: MomentMetadata
    let thumbnail: UIImage?
    let promptTitle: String
    let mode: InspirationMode
    let archiveNumberText: String?
    let currentFilmTitle: String?
    var initialSection: ArchiveSectionKind? = nil
    var onShare: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    topBar

                    archiveHeader

                    let sections = visibleSections
                    ForEach(Array(sections.enumerated()), id: \.element) { index, section in
                        VStack(alignment: .leading, spacing: 14) {
                            SettingsDivider(subtle: false)
                            sectionHeader(number: index + 1, kind: section)
                            sectionBody(for: section)
                        }
                        .id(section)
                    }

                    SettingsDivider(subtle: false)
                    EditorialFooter()
                }
                .padding(.horizontal, LuminousSpacing.large)
                .padding(.top, LuminousSpacing.small)
                .padding(.bottom, LuminousSpacing.large)
            }
            .onAppear {
                if let initialSection {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(initialSection, anchor: .top)
                        }
                    }
                }
            }
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(LuminousTheme.ink)
                    .frame(width: 44, height: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")

            Spacer()

            VStack(spacing: 1) {
                Text("瞬间档案")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(LuminousTheme.ink)
                Text("MOMENT ARCHIVE")
                    .font(.system(size: 9.5, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }

            Spacer()

            if let onShare {
                Button("分享", action: onShare)
                    .font(.subheadline)
                    .foregroundStyle(LuminousTheme.forest)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
    }

    private var archiveHeader: some View {
        HStack(alignment: .center, spacing: 16) {
            if let thumbnail {
                Button {
                    dismiss()
                } label: {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回照片详情")
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(mode == .freestyle ? "无题" : promptTitle)
                        .font(.system(size: 22, weight: .regular, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                        .lineLimit(2)
                    if let archiveNumberText {
                        Text(archiveNumberText)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    }
                }

                Text(preciseDateTimeText)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)

                if let city = moment.location?.city {
                    Text(city)
                        .font(.footnote)
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var visibleSections: [ArchiveSectionKind] {
        var result: [ArchiveSectionKind] = []
        if moment.cameraOrientation != nil {
            result.append(.direction)
        }
        if let w = moment.weather, w.status == .available {
            result.append(.atmosphere)
        }
        if moment.solarPosition != nil || moment.lunarPhase != nil {
            result.append(.lightAndSky)
        }
        if moment.cameraOrientation != nil {
            result.append(.perspective)
        }
        if moment.cameraEXIF != nil || currentFilmTitle != nil {
            result.append(.camera)
        }
        if moment.location?.city != nil || (moment.location?.latitude != nil && moment.location?.longitude != nil) {
            result.append(.location)
        }
        return result
    }

    private func sectionHeader(number: Int, kind: ArchiveSectionKind) -> some View {
        let prefix = String(format: "%02d", number)
        let title: String
        switch kind {
        case .direction: title = "DIRECTION · 拍摄方向"
        case .atmosphere: title = "ATMOSPHERE · 当时天气"
        case .lightAndSky: title = "LIGHT & SKY · 光与天际"
        case .perspective: title = "PERSPECTIVE · 拍摄姿态"
        case .camera: title = "CAMERA · 摄影参数"
        case .location: title = "LOCATION · 拍摄位置"
        }
        return Text("\(prefix) / \(title)")
            .font(.system(size: 11, weight: .medium))
            .tracking(1.1)
            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
    }

    @ViewBuilder private func sectionBody(for kind: ArchiveSectionKind) -> some View {
        switch kind {
        case .direction:
            if let orientation = moment.cameraOrientation {
                DirectionCompassView(orientation: orientation)
            }

        case .atmosphere:
            if let weather = moment.weather, weather.status == .available {
                atmosphereSection(weather)
            }

        case .lightAndSky:
            VStack(alignment: .leading, spacing: 20) {
                if let solar = moment.solarPosition {
                    SolarTrajectoryView(
                        solar: solar,
                        capturedAt: moment.capturedAt,
                        latitude: moment.location?.latitude,
                        longitude: moment.location?.longitude,
                        timeZone: TimeZone(identifier: moment.timeZoneIdentifier) ?? .current
                    )
                }
                if let lunar = moment.lunarPhase {
                    LunarPhaseView(lunar: lunar)
                }
            }

        case .perspective:
            if let orientation = moment.cameraOrientation {
                CameraPerspectiveView(elevationDegrees: orientation.elevationDegrees)
            }

        case .camera:
            cameraEXIFSection

        case .location:
            if let loc = moment.location {
                locationSection(loc)
            }
        }
    }

    private func atmosphereSection(_ weather: WeatherMetadata) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 20) {
                Image(systemName: weather.symbolName ?? "cloud")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(LuminousTheme.forest)
                    .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    if let temp = weather.temperatureCelsius {
                        Text("\(Int(temp.rounded()))°C")
                            .font(.system(size: 26, weight: .regular).monospacedDigit())
                            .foregroundStyle(LuminousTheme.ink)
                    }
                    if let condition = weather.condition {
                        Text(condition)
                            .font(.subheadline)
                            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    }
                }

                Spacer(minLength: 12)

                VStack(alignment: .leading, spacing: 3) {
                    if let humidity = weather.humidityPercent {
                        Text("湿度 \(Int(humidity.rounded()))%")
                    }
                    if let wind = weather.windSpeedMetersPerSecond {
                        let dir = weather.windDirection ?? ""
                        Text("\(dir)风 \(String(format: "%.1f", wind))m/s")
                    }
                    if let apparent = weather.apparentTemperatureCelsius {
                        Text("体感 \(Int(apparent.rounded()))°C")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }

            if let source = weather.source {
                Link("数据来源：\(source)", destination: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
                    .font(.caption2)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }
        }
    }

    private var cameraEXIFSection: some View {
        let exif = moment.cameraEXIF
        var cells: [(label: String, value: String)] = []
        if let lens = exif?.formattedLens { cells.append(("LENS", lens)) }
        if let aperture = exif?.formattedAperture { cells.append(("APERTURE", aperture)) }
        if let shutter = exif?.formattedShutter { cells.append(("SHUTTER", shutter)) }
        if let iso = exif?.iso { cells.append(("ISO", "\(iso)")) }
        if let ev = exif?.exposureBias {
            let evText = abs(ev) < 0.05 ? "0.0" : String(format: "%+.1f", ev)
            cells.append(("EV", evText))
        }
        if let flash = exif?.flashFired {
            cells.append(("FLASH", flash ? "开启" : "关闭"))
        }
        if let film = currentFilmTitle {
            cells.append(("FILM", film))
        }
        if let paper = moment.filmMetadata?.paperTemplateName {
            cells.append(("PAPER", paper))
        }

        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), alignment: .leading)], alignment: .leading, spacing: 14) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.label)
                        .font(.system(size: 10, weight: .medium))
                        .tracking(1.0)
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    Text(item.value)
                        .font(.system(size: 17, weight: .regular).monospacedDigit())
                        .foregroundStyle(LuminousTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    private func locationSection(_ loc: LocationMetadata) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(LuminousTheme.forest)
                .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                if let city = loc.city {
                    Text(city)
                        .font(.title3)
                        .foregroundStyle(LuminousTheme.ink)
                }
                if let alt = loc.altitudeMeters {
                    Text("海拔 \(Int(alt.rounded()))m")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
                if let lat = loc.latitude, let lon = loc.longitude {
                    let latDir = lat >= 0 ? "N" : "S"
                    let lonDir = lon >= 0 ? "E" : "W"
                    Text(String(format: "%.2f° %@  %.2f° %@", abs(lat), latDir, abs(lon), lonDir))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var preciseDateTimeText: String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: moment.timeZoneIdentifier) ?? .current
        formatter.dateFormat = "yyyy.MM.dd · HH:mm:ss"
        return formatter.string(from: moment.capturedAt)
    }
}
