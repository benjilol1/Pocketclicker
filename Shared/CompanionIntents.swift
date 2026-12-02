import Foundation
import AppIntents
import WidgetKit
import ActivityKit

@available(iOS 17.0, *)
public struct PokeCharacterIntent: AppIntent {
    public static var title: LocalizedStringResource = "Poke Companion"
    public static var description = IntentDescription("Pokes Chaz or Riley to squish them and show a new line.")

    @Parameter(title: "Character ID")
    public var characterId: String

    public init() { self.characterId = "chaz" }
    public init(characterId: String) { self.characterId = characterId }

    public func perform() async throws -> some IntentResult {
        let updated = CompanionStore.shared.handlePoke(characterId: characterId)
        WidgetCenter.shared.reloadAllTimelines()
        await LiveActivitySync.pushStateToActiveActivities(updated)

        try? await Task.sleep(nanoseconds: 1_100_000_000)
        let relaxed = CompanionStore.shared.resetExpressionsToIdle()
        await LiveActivitySync.pushStateToActiveActivities(relaxed)
        return .result()
    }
}

@available(iOS 17.0, *)
public struct NextBanterIntent: AppIntent {
    public static var title: LocalizedStringResource = "Next Companion Line"
    public static var description = IntentDescription("Steps through Chaz and Riley's banter conversations.")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let updated = CompanionStore.shared.advanceBanterOrIdle()
        WidgetCenter.shared.reloadAllTimelines()
        await LiveActivitySync.pushStateToActiveActivities(updated)
        return .result()
    }
}

public enum LiveActivitySync {
    public static func pushStateToActiveActivities(_ state: CompanionSharedState) async {
        let contentState = CompanionActivityAttributes.ContentState(
            leftCharacterId: state.leftCharacterId,
            rightCharacterId: state.rightCharacterId,
            activeSpeakerId: state.activeSpeakerId,
            activeSpeakerName: state.activeSpeakerName,
            currentLine: state.currentLine,
            activeBubbleTextHex: state.activeBubbleTextHex,
            leftExpression: state.leftExpression,
            rightExpression: state.rightExpression,
            clickCount: state.clickCount,
            animateSprites: state.animateWidgets,
            animateCompactIsland: state.animateCompactIsland
        )
        let content = ActivityContent(state: contentState, staleDate: Date().addingTimeInterval(8 * 3600))
        for activity in Activity<CompanionActivityAttributes>.activities {
            await activity.update(content)
        }
    }
}
