import Foundation
import Observation
import SwiftUI
import UIKit

enum LuminousAppearance: String, CaseIterable, Codable, Identifiable, Sendable {
    case editorial
    case botanical
    case darkroom

    var id: String { rawValue }

    var chineseName: String {
        switch self {
        case .editorial: "经典杂志"
        case .botanical: "苔绿"
        case .darkroom: "暗房"
        }
    }

    var englishName: String {
        switch self {
        case .editorial: "Editorial"
        case .botanical: "Botanical"
        case .darkroom: "Darkroom"
        }
    }

    var subtitle: String {
        switch self {
        case .editorial: "暖白纸张与深森绿，克制留白。"
        case .botanical: "自然苔绿与轻量 Bento 模块布局。"
        case .darkroom: "炭黑展厅与香槟金，沉浸观片。"
        }
    }

    var isDark: Bool {
        self == .darkroom
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .editorial: nil
        case .botanical: .light
        case .darkroom: .dark
        }
    }

    static func from(rawValue: String?) -> LuminousAppearance {
        guard let rawValue, let parsed = LuminousAppearance(rawValue: rawValue) else {
            return .editorial
        }
        return parsed
    }
}

@MainActor @Observable
final class AppearanceStore {
    static let shared = AppearanceStore()
    private static let defaultsKey = "appAppearance"

    var current: LuminousAppearance {
        didSet {
            defaults.set(current.rawValue, forKey: Self.defaultsKey)
        }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.current = LuminousAppearance.from(rawValue: defaults.string(forKey: Self.defaultsKey))
    }

    func select(_ appearance: LuminousAppearance) {
        current = appearance
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
