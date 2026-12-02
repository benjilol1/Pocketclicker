import Foundation
import ActivityKit

public struct CompanionActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var leftCharacterId: String
        public var rightCharacterId: String
        public var activeSpeakerId: String
        public var activeSpeakerName: String
        public var currentLine: String
        public var activeBubbleTextHex: String
        public var leftExpression: PuppetExpression
        public var rightExpression: PuppetExpression
        public var clickCount: Int
        public var animateSprites: Bool
        public var animateCompactIsland: Bool

        public init(
            leftCharacterId: String,
            rightCharacterId: String,
            activeSpeakerId: String,
            activeSpeakerName: String,
            currentLine: String,
            activeBubbleTextHex: String,
            leftExpression: PuppetExpression,
            rightExpression: PuppetExpression,
            clickCount: Int,
            animateSprites: Bool = true,
            animateCompactIsland: Bool = true
        ) {
            self.leftCharacterId = leftCharacterId
            self.rightCharacterId = rightCharacterId
            self.activeSpeakerId = activeSpeakerId
            self.activeSpeakerName = activeSpeakerName
            self.currentLine = currentLine
            self.activeBubbleTextHex = activeBubbleTextHex
            self.leftExpression = leftExpression
            self.rightExpression = rightExpression
            self.clickCount = clickCount
            self.animateSprites = animateSprites
            self.animateCompactIsland = animateCompactIsland
        }
    }

    public var sessionTitle: String
    public var animRefDate: Date

    public init(sessionTitle: String = "Chaz & Riley", animRefDate: Date = AnimatedCompanionView.stableReferenceDate) {
        self.sessionTitle = sessionTitle
        self.animRefDate = animRefDate
    }
}
