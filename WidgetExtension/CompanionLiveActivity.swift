import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

struct CompanionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CompanionActivityAttributes.self) { context in
            LockScreenCompanionView(
                state: context.state,
                refDate: context.attributes.animRefDate
            )
            .activityBackgroundTint(Color(hex: "#151822").opacity(0.94))
            .activitySystemActionForegroundColor(Color(hex: "#EBC387"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Button(intent: PokeCharacterIntent(characterId: context.state.leftCharacterId)) {
                        AnimatedCompanionView(
                            characterId: context.state.leftCharacterId,
                            expression: context.state.leftExpression,
                            compactIsland: false,
                            animated: context.state.animateSprites,
                            refDate: context.attributes.animRefDate,
                            preserveFullColorInWidget: false
                        )
                        .frame(width: 74, height: 74)
                    }
                    .buttonStyle(.plain)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    Button(intent: PokeCharacterIntent(characterId: context.state.rightCharacterId)) {
                        AnimatedCompanionView(
                            characterId: context.state.rightCharacterId,
                            expression: context.state.rightExpression,
                            compactIsland: false,
                            animated: context.state.animateSprites,
                            refDate: context.attributes.animRefDate,
                            preserveFullColorInWidget: false
                        )
                        .frame(width: 74, height: 74)
                    }
                    .buttonStyle(.plain)
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.state.activeSpeakerName.components(separatedBy: " ").first ?? context.state.activeSpeakerName)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(hex: "#EBC387"))
                        Text(context.state.currentLine)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white)
                            .lineLimit(3)
                            .multilineTextAlignment(.center)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        Button(intent: PokeCharacterIntent(characterId: context.state.leftCharacterId)) {
                            Text("Poke Chaz")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(intent: NextBanterIntent()) {
                            Text("Banter")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(Color(hex: "#EBC387").opacity(0.28), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(intent: PokeCharacterIntent(characterId: context.state.rightCharacterId)) {
                            Text("Poke Riley")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } compactLeading: {
                // Animated Chaz peeking out on the left edge of the Dynamic Island!
                AnimatedCompanionView(
                    characterId: context.state.leftCharacterId,
                    expression: context.state.leftExpression,
                    compactIsland: true,
                    animated: context.state.animateCompactIsland,
                    refDate: context.attributes.animRefDate,
                    preserveFullColorInWidget: false
                )
                .frame(width: 26, height: 26)
                .clipped()
            } compactTrailing: {
                // Animated Riley peeking out on the right edge of the Dynamic Island!
                AnimatedCompanionView(
                    characterId: context.state.rightCharacterId,
                    expression: context.state.rightExpression,
                    compactIsland: true,
                    animated: context.state.animateCompactIsland,
                    refDate: context.attributes.animRefDate,
                    preserveFullColorInWidget: false
                )
                .frame(width: 26, height: 26)
                .clipped()
            } minimal: {
                AnimatedCompanionView(
                    characterId: context.state.activeSpeakerId,
                    expression: .idle,
                    compactIsland: true,
                    animated: context.state.animateCompactIsland,
                    refDate: context.attributes.animRefDate,
                    preserveFullColorInWidget: false
                )
                .frame(width: 24, height: 24)
                .clipped()
            }
            .keylineTint(Color(hex: "#EBC387"))
        }
    }
}

private struct LockScreenCompanionView: View {
    let state: CompanionActivityAttributes.ContentState
    let refDate: Date

    var body: some View {
        VStack(spacing: 4) {
            Button(intent: NextBanterIntent()) {
                HStack(spacing: 6) {
                    Text((state.activeSpeakerName.components(separatedBy: " ").first ?? state.activeSpeakerName) + ":")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: state.activeBubbleTextHex).opacity(0.8))
                    Text(state.currentLine)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: state.activeBubbleTextHex))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "bubble.right.fill")
                        .font(.caption2)
                        .foregroundStyle(Color(hex: state.activeBubbleTextHex).opacity(0.45))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Spacer(minLength: 0)
                Button(intent: PokeCharacterIntent(characterId: state.leftCharacterId)) {
                    AnimatedCompanionView(
                        characterId: state.leftCharacterId,
                        expression: state.leftExpression,
                        compactIsland: false,
                        animated: state.animateSprites,
                        refDate: refDate,
                        preserveFullColorInWidget: false
                    )
                    .frame(width: 112, height: 112)
                }
                .buttonStyle(.plain)

                if state.rightCharacterId != state.leftCharacterId {
                    Button(intent: PokeCharacterIntent(characterId: state.rightCharacterId)) {
                        AnimatedCompanionView(
                            characterId: state.rightCharacterId,
                            expression: state.rightExpression,
                            compactIsland: false,
                            animated: state.animateSprites,
                            refDate: refDate,
                            preserveFullColorInWidget: false
                        )
                        .frame(width: 112, height: 112)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(height: 156)
    }
}
