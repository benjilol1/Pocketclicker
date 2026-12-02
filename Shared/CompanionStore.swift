import Foundation
import UIKit

public final class CompanionStore {
    public static let shared = CompanionStore()
    public static let appGroupId = "group.com.pocketclicker.app"

    private let fm = FileManager.default
    private let stateFileName = "companion_state_v4.json"
    private let wallpaperFileName = "wallpaper_bg.png"

    private init() {}

    public var storageRootURL: URL {
        if let groupURL = fm.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupId) {
            return groupURL
        }
        return fm.urls(for: .documentDirectory, in: .userDomainMask).first!
    }

    public var importedCharactersURL: URL {
        let url = storageRootURL.appendingPathComponent("Characters", isDirectory: true)
        if !fm.fileExists(atPath: url.path) {
            try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    public var bundledCharactersURL: URL? {
        Bundle.main.url(forResource: "SharedCharacters", withExtension: nil)
    }

    public var sharedResourcesURL: URL? {
        Bundle.main.url(forResource: "SharedResources", withExtension: nil)
    }

    public func loadDialogueBank() -> DialogueBank? {
        guard let url = sharedResourcesURL?.appendingPathComponent("dialogue_bank.json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DialogueBank.self, from: data)
    }

    public func loadAllCharacterMeta() -> [WidgetCharacterMeta] {
        var byId: [String: WidgetCharacterMeta] = [:]

        if let metaURL = sharedResourcesURL?.appendingPathComponent("characters_meta.json"),
           let data = try? Data(contentsOf: metaURL),
           let decoded = try? JSONDecoder().decode([WidgetCharacterMeta].self, from: data) {
            for item in decoded { byId[item.id] = item }
        }

        if let dirs = try? fm.contentsOfDirectory(at: importedCharactersURL, includingPropertiesForKeys: [.isDirectoryKey]) {
            for dir in dirs {
                let isDir = (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                guard isDir else { continue }
                let jsonURL = dir.appendingPathComponent("character.json")
                guard let data = try? Data(contentsOf: jsonURL),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                let id = dir.lastPathComponent.lowercased()
                let name = (obj["name"] as? String) ?? dir.lastPathComponent
                let bs = obj["bubbleStyle"] as? [String: Any]
                byId[id] = WidgetCharacterMeta(
                    id: id,
                    name: name,
                    role: byId[id]?.role ?? "left",
                    bubbleTextHex: (bs?["fg"] as? String) ?? "#202026",
                    bubbleBackgroundHex: (bs?["bg"] as? String) ?? "#FFFFFF",
                    lines: (obj["lines"] as? [String]) ?? [],
                    idleLines: (obj["idleLines"] as? [String]) ?? [],
                    patLines: (obj["patLines"] as? [String]) ?? []
                )
            }
        }

        return byId.values.sorted { lhs, rhs in
            if lhs.id == "chaz" { return true }
            if rhs.id == "chaz" { return false }
            if lhs.id == "riley" { return true }
            if rhs.id == "riley" { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    public func meta(id: String) -> WidgetCharacterMeta? {
        loadAllCharacterMeta().first { $0.id.lowercased() == id.lowercased() }
    }

    public func loadState() -> CompanionSharedState {
        let url = storageRootURL.appendingPathComponent(stateFileName)
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(CompanionSharedState.self, from: data) {
            return decoded
        }
        return .initial
    }

    public func saveState(_ state: CompanionSharedState) {
        let url = storageRootURL.appendingPathComponent(stateFileName)
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: url, options: .atomic)
        }
    }

    @discardableResult
    public func handlePoke(characterId: String) -> CompanionSharedState {
        var state = loadState()
        let target = meta(id: characterId) ?? loadAllCharacterMeta().first
        let recent = Date().timeIntervalSince(state.lastUpdated) < 5.0 && state.activeSpeakerId == characterId
        state.clickCount += 1
        state.lastUpdated = Date()
        state.activeBanterIndex = -1
        state.activeBanterBeat = 0

        var pool = target?.lines ?? ["Hey!"]
        if let bank = loadDialogueBank() {
            let dict = (characterId == "riley") ? bank.riley : bank.chaz
            if recent, let spam = dict["clickAgain"], !spam.isEmpty {
                pool = spam + (dict["clickSpam"] ?? [])
            } else if let once = dict["clickOnce"], !once.isEmpty {
                pool = once
            }
        }

        state.activeSpeakerId = target?.id ?? characterId
        state.activeSpeakerName = target?.name ?? characterId.capitalized
        state.currentLine = pool.randomElement() ?? "Hey!"
        state.activeBubbleTextHex = target?.bubbleTextHex ?? "#202026"

        if characterId == state.leftCharacterId {
            state.leftExpression = .clicked
            state.rightExpression = .idle
        } else {
            state.rightExpression = .clicked
            state.leftExpression = .idle
        }
        saveState(state)
        return state
    }

    @discardableResult
    public func resetExpressionsToIdle() -> CompanionSharedState {
        var state = loadState()
        state.leftExpression = .idle
        state.rightExpression = .idle
        saveState(state)
        return state
    }

    /// Walks through real Chaz & Riley banter from Banter-situations.txt when tapping the bubble!
    @discardableResult
    public func advanceBanterOrIdle() -> CompanionSharedState {
        var state = loadState()
        state.lastUpdated = Date()
        state.leftExpression = .idle
        state.rightExpression = .idle

        if let bank = loadDialogueBank(), !bank.banter.isEmpty {
            var idx = state.activeBanterIndex
            var beatIdx = state.activeBanterBeat
            if idx < 0 || idx >= bank.banter.count || beatIdx >= bank.banter[idx].beats.count {
                idx = Int.random(in: 0..<bank.banter.count)
                beatIdx = 0
            }
            let conv = bank.banter[idx]
            let beat = conv.beats[beatIdx]
            let speakerId = beat.who == "riley" ? "riley" : "chaz"
            let m = meta(id: speakerId)
            state.activeSpeakerId = speakerId
            state.activeSpeakerName = m?.name ?? speakerId.capitalized
            state.currentLine = beat.text
            state.activeBubbleTextHex = m?.bubbleTextHex ?? (speakerId == "riley" ? "#A00200" : "#5B5AB5")

            if beatIdx + 1 < conv.beats.count {
                state.activeBanterIndex = idx
                state.activeBanterBeat = beatIdx + 1
            } else {
                state.activeBanterIndex = -1
                state.activeBanterBeat = 0
            }
            saveState(state)
            return state
        }

        let nextId = (state.activeSpeakerId == state.leftCharacterId) ? state.rightCharacterId : state.leftCharacterId
        let target = meta(id: nextId) ?? loadAllCharacterMeta().first
        let pool = (target?.idleLines.isEmpty == false ? target!.idleLines : target?.lines) ?? ["..."]
        state.activeSpeakerId = target?.id ?? nextId
        state.activeSpeakerName = target?.name ?? nextId.capitalized
        state.currentLine = pool.randomElement() ?? "..."
        state.activeBubbleTextHex = target?.bubbleTextHex ?? "#202026"
        saveState(state)
        return state
    }

    @discardableResult
    public func recordWebStageEvent(charId: String, speakerName: String?, text: String?, incrementClick: Bool) -> CompanionSharedState {
        var state = loadState()
        if incrementClick { state.clickCount += 1 }
        if let t = text, !t.isEmpty {
            state.activeSpeakerId = charId
            state.activeSpeakerName = speakerName ?? meta(id: charId)?.name ?? charId.capitalized
            state.currentLine = t
            state.activeBubbleTextHex = meta(id: charId)?.bubbleTextHex ?? state.activeBubbleTextHex
        }
        state.leftExpression = .idle
        state.rightExpression = .idle
        state.lastUpdated = Date()
        saveState(state)
        return state
    }

    public var wallpaperSliceURL: URL {
        storageRootURL.appendingPathComponent(wallpaperFileName)
    }

    public func saveWallpaperSlice(_ image: UIImage) {
        if let data = image.pngData() {
            try? data.write(to: wallpaperSliceURL, options: .atomic)
        }
    }
}
