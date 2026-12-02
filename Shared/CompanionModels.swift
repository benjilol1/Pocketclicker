import Foundation
import SwiftUI
import UIKit
import ImageIO

public enum PuppetExpression: String, Codable, Hashable, Sendable {
    case idle
    case clicked
    case blink
    case petted
    case lifted
}

public enum StageBackdrop: String, Codable, CaseIterable, Identifiable, Sendable {
    case fireflies = "fireflies"
    case drive = "drive"
    case rain = "rain"
    case oled = "oled"
    case slate = "slate"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fireflies: return "Autumn Fireflies"
        case .drive: return "Late-Night Drive"
        case .rain: return "Rainy Window"
        case .oled: return "Pure OLED Black"
        case .slate: return "Dark Slate"
        }
    }

    public var iconName: String {
        switch self {
        case .fireflies: return "sparkles"
        case .drive: return "car.fill"
        case .rain: return "cloud.rain.fill"
        case .oled: return "moon.fill"
        case .slate: return "circle.lefthalf.filled"
        }
    }
}

public struct WidgetCharacterMeta: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var role: String
    public var bubbleTextHex: String
    public var bubbleBackgroundHex: String
    public var lines: [String]
    public var idleLines: [String]
    public var patLines: [String]
}

public struct BanterBeat: Codable, Hashable, Sendable {
    public var who: String
    public var text: String
}

public struct BanterConversation: Codable, Hashable, Sendable {
    public var topic: String
    public var beats: [BanterBeat]
}

public struct DialogueBank: Codable, Sendable {
    public var chaz: [String: [String]]
    public var riley: [String: [String]]
    public var banter: [BanterConversation]
}

public struct CompanionSharedState: Codable, Hashable, Sendable {
    public var leftCharacterId: String
    public var rightCharacterId: String
    public var activeSpeakerId: String
    public var activeSpeakerName: String
    public var currentLine: String
    public var activeBubbleTextHex: String
    public var leftExpression: PuppetExpression
    public var rightExpression: PuppetExpression
    public var activeBanterIndex: Int
    public var activeBanterBeat: Int
    public var clickCount: Int
    public var lastUpdated: Date
    public var useWallpaperBackground: Bool
    public var animateWidgets: Bool
    public var animateCompactIsland: Bool
    public var backdrop: StageBackdrop
    public var pipHideAllControls: Bool
    public var pipAutoFloat: Bool
    public var pipBackdrop: StageBackdrop
    public var reminderWater: Bool
    public var reminderBreak: Bool
    public var reminderFood: Bool
    public var reminderLateNight: Bool

    public static let initial = CompanionSharedState(
        leftCharacterId: "chaz",
        rightCharacterId: "riley",
        activeSpeakerId: "chaz",
        activeSpeakerName: "Chaz Barkley",
        currentLine: "Hey! What you gonna do today?",
        activeBubbleTextHex: "#5B5AB5",
        leftExpression: .idle,
        rightExpression: .idle,
        activeBanterIndex: -1,
        activeBanterBeat: 0,
        clickCount: 0,
        lastUpdated: Date(),
        useWallpaperBackground: false,
        animateWidgets: true,
        animateCompactIsland: true,
        backdrop: .fireflies,
        pipHideAllControls: true,
        pipAutoFloat: true,
        pipBackdrop: .oled,
        reminderWater: false,
        reminderBreak: false,
        reminderFood: false,
        reminderLateNight: false
    )

    public init(
        leftCharacterId: String, rightCharacterId: String, activeSpeakerId: String,
        activeSpeakerName: String, currentLine: String, activeBubbleTextHex: String,
        leftExpression: PuppetExpression, rightExpression: PuppetExpression,
        activeBanterIndex: Int, activeBanterBeat: Int, clickCount: Int, lastUpdated: Date,
        useWallpaperBackground: Bool, animateWidgets: Bool = true, animateCompactIsland: Bool = true,
        backdrop: StageBackdrop = .fireflies, pipHideAllControls: Bool = true,
        pipAutoFloat: Bool = true, pipBackdrop: StageBackdrop = .oled,
        reminderWater: Bool = false, reminderBreak: Bool = false,
        reminderFood: Bool = false, reminderLateNight: Bool = false
    ) {
        self.leftCharacterId = leftCharacterId
        self.rightCharacterId = rightCharacterId
        self.activeSpeakerId = activeSpeakerId
        self.activeSpeakerName = activeSpeakerName
        self.currentLine = currentLine
        self.activeBubbleTextHex = activeBubbleTextHex
        self.leftExpression = leftExpression
        self.rightExpression = rightExpression
        self.activeBanterIndex = activeBanterIndex
        self.activeBanterBeat = activeBanterBeat
        self.clickCount = clickCount
        self.lastUpdated = lastUpdated
        self.useWallpaperBackground = useWallpaperBackground
        self.animateWidgets = animateWidgets
        self.animateCompactIsland = animateCompactIsland
        self.backdrop = backdrop
        self.pipHideAllControls = pipHideAllControls
        self.pipAutoFloat = pipAutoFloat
        self.pipBackdrop = pipBackdrop
        self.reminderWater = reminderWater
        self.reminderBreak = reminderBreak
        self.reminderFood = reminderFood
        self.reminderLateNight = reminderLateNight
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        leftCharacterId = try c.decodeIfPresent(String.self, forKey: .leftCharacterId) ?? "chaz"
        rightCharacterId = try c.decodeIfPresent(String.self, forKey: .rightCharacterId) ?? "riley"
        activeSpeakerId = try c.decodeIfPresent(String.self, forKey: .activeSpeakerId) ?? "chaz"
        activeSpeakerName = try c.decodeIfPresent(String.self, forKey: .activeSpeakerName) ?? "Chaz Barkley"
        currentLine = try c.decodeIfPresent(String.self, forKey: .currentLine) ?? "Hey! What you gonna do today?"
        activeBubbleTextHex = try c.decodeIfPresent(String.self, forKey: .activeBubbleTextHex) ?? "#5B5AB5"
        leftExpression = try c.decodeIfPresent(PuppetExpression.self, forKey: .leftExpression) ?? .idle
        rightExpression = try c.decodeIfPresent(PuppetExpression.self, forKey: .rightExpression) ?? .idle
        activeBanterIndex = try c.decodeIfPresent(Int.self, forKey: .activeBanterIndex) ?? -1
        activeBanterBeat = try c.decodeIfPresent(Int.self, forKey: .activeBanterBeat) ?? 0
        clickCount = try c.decodeIfPresent(Int.self, forKey: .clickCount) ?? 0
        lastUpdated = try c.decodeIfPresent(Date.self, forKey: .lastUpdated) ?? Date()
        useWallpaperBackground = try c.decodeIfPresent(Bool.self, forKey: .useWallpaperBackground) ?? false
        animateWidgets = try c.decodeIfPresent(Bool.self, forKey: .animateWidgets) ?? true
        animateCompactIsland = try c.decodeIfPresent(Bool.self, forKey: .animateCompactIsland) ?? true
        backdrop = try c.decodeIfPresent(StageBackdrop.self, forKey: .backdrop) ?? .fireflies
        pipHideAllControls = try c.decodeIfPresent(Bool.self, forKey: .pipHideAllControls) ?? true
        pipAutoFloat = try c.decodeIfPresent(Bool.self, forKey: .pipAutoFloat) ?? true
        pipBackdrop = try c.decodeIfPresent(StageBackdrop.self, forKey: .pipBackdrop) ?? .oled
        reminderWater = try c.decodeIfPresent(Bool.self, forKey: .reminderWater) ?? false
        reminderBreak = try c.decodeIfPresent(Bool.self, forKey: .reminderBreak) ?? false
        reminderFood = try c.decodeIfPresent(Bool.self, forKey: .reminderFood) ?? false
        reminderLateNight = try c.decodeIfPresent(Bool.self, forKey: .reminderLateNight) ?? false
    }
}

public enum ImageDownsampler {
    public static func load(url: URL?, maxPixelSize: CGFloat) -> UIImage? {
        guard let url = url else { return nil }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return UIImage(contentsOfFile: url.path)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return UIImage(cgImage: cgImage)
        }
        return UIImage(contentsOfFile: url.path)
    }
}

public extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6: (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default: (r, g, b) = (255, 255, 255)
        }
        self.init(.sRGB, red: Double(r) / 255.0, green: Double(g) / 255.0, blue: Double(b) / 255.0, opacity: 1.0)
    }
}
