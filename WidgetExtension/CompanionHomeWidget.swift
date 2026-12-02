import WidgetKit
import SwiftUI
import AppIntents

struct CompanionWidgetEntry: TimelineEntry {
    let date: Date
    let state: CompanionSharedState
    let animRefDate: Date
}

struct CompanionWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompanionWidgetEntry {
        CompanionWidgetEntry(date: Date(), state: .initial, animRefDate: AnimatedCompanionView.stableReferenceDate)
    }

    func getSnapshot(in context: Context, completion: @escaping (CompanionWidgetEntry) -> Void) {
        completion(CompanionWidgetEntry(date: Date(), state: CompanionStore.shared.loadState(), animRefDate: AnimatedCompanionView.stableReferenceDate))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CompanionWidgetEntry>) -> Void) {
        let now = Date()
        let ref = AnimatedCompanionView.stableReferenceDate
        let state = CompanionStore.shared.loadState()
        var entries: [CompanionWidgetEntry] = [
            CompanionWidgetEntry(date: now, state: state, animRefDate: ref)
        ]

        if (state.leftExpression == .clicked || state.rightExpression == .clicked),
           now.timeIntervalSince(state.lastUpdated) < 4.0 {
            var relaxed = state
            relaxed.leftExpression = .idle
            relaxed.rightExpression = .idle
            entries.append(CompanionWidgetEntry(date: now.addingTimeInterval(2.0), state: relaxed, animRefDate: ref))
        }

        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }
}

struct CompanionHomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CompanionWidgetEntry

    var body: some View {
        if family == .accessoryRectangular {
            HStack(spacing: 4) {
                AnimatedCompanionView(
                    characterId: entry.state.leftCharacterId,
                    expression: entry.state.leftExpression,
                    compactIsland: true,
                    animated: false,
                    refDate: entry.animRefDate,
                    preserveFullColorInWidget: false
                )
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.state.activeSpeakerName.components(separatedBy: " ").first ?? entry.state.activeSpeakerName)
                        .font(.caption2.weight(.bold))
                    Text(entry.state.currentLine)
                        .font(.caption2)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                AnimatedCompanionView(
                    characterId: entry.state.rightCharacterId,
                    expression: entry.state.rightExpression,
                    compactIsland: true,
                    animated: false,
                    refDate: entry.animRefDate,
                    preserveFullColorInWidget: false
                )
                .frame(width: 44, height: 44)
            }
            .containerBackground(for: .widget) { Color.clear }
        } else {
            VStack(spacing: family == .systemLarge ? 8 : 3) {
                Button(intent: NextBanterIntent()) {
                    HStack(spacing: 6) {
                        Text((entry.state.activeSpeakerName.components(separatedBy: " ").first ?? entry.state.activeSpeakerName) + ":")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(hex: entry.state.activeBubbleTextHex).opacity(0.75))
                        Text(entry.state.currentLine)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(hex: entry.state.activeBubbleTextHex))
                            .lineLimit(family == .systemLarge ? 3 : 2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.96))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(hex: entry.state.activeBubbleTextHex).opacity(0.35), lineWidth: 1.5)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                HStack(spacing: -8) {
                    Button(intent: PokeCharacterIntent(characterId: entry.state.leftCharacterId)) {
                        AnimatedCompanionView(
                            characterId: entry.state.leftCharacterId,
                            expression: entry.state.leftExpression,
                            compactIsland: false,
                            animated: entry.state.animateWidgets,
                            refDate: entry.animRefDate,
                            preserveFullColorInWidget: true
                        )
                    }
                    .buttonStyle(.plain)

                    if entry.state.rightCharacterId != entry.state.leftCharacterId {
                        Button(intent: PokeCharacterIntent(characterId: entry.state.rightCharacterId)) {
                            AnimatedCompanionView(
                                characterId: entry.state.rightCharacterId,
                                expression: entry.state.rightExpression,
                                compactIsland: false,
                                animated: entry.state.animateWidgets,
                                refDate: entry.animRefDate,
                                preserveFullColorInWidget: true
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(family == .systemLarge ? 10 : 6)
            .containerBackground(for: .widget) {
                widgetBackground
            }
        }
    }

    @ViewBuilder
    private var widgetBackground: some View {
        if entry.state.useWallpaperBackground,
           let bgImg = ImageDownsampler.load(url: CompanionStore.shared.wallpaperSliceURL, maxPixelSize: 600) {
            if #available(iOS 18.0, *) {
                Image(uiImage: bgImg)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .scaledToFill()
            } else {
                Image(uiImage: bgImg)
                    .resizable()
                    .scaledToFill()
            }
        } else {
            LinearGradient(
                colors: [Color(hex: "#161923"), Color(hex: "#212636")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

struct CompanionHomeWidget: Widget {
    let kind: String = "CompanionHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CompanionWidgetProvider()) { entry in
            CompanionHomeWidgetView(entry: entry)
        }
        .configurationDisplayName("Chaz & Riley Stage")
        .description("Animated Chaz & Riley on your Home Screen and Lock Screen.")
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}
