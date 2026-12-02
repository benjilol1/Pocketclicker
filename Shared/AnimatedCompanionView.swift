import SwiftUI
import UIKit
import WidgetKit
import CoreText

public enum FontRegistrar {
    public static let isReady: Bool = {
        for digit in 0..<10 {
            if let url = Bundle.main.url(forResource: "PocketDigit\(digit)", withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        return UIFont(name: "PocketDigit0", size: 32) != nil
    }()
}

public struct AnimatedCompanionView: View {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    public let characterId: String
    public let expression: PuppetExpression
    public let compactIsland: Bool
    public let animated: Bool
    public let refDate: Date
    public let preserveFullColorInWidget: Bool

    public init(
        characterId: String,
        expression: PuppetExpression = .idle,
        compactIsland: Bool = false,
        animated: Bool = true,
        refDate: Date = AnimatedCompanionView.stableReferenceDate,
        preserveFullColorInWidget: Bool = true
    ) {
        self.characterId = characterId
        self.expression = expression
        self.compactIsland = compactIsland
        self.animated = animated
        self.refDate = refDate
        self.preserveFullColorInWidget = preserveFullColorInWidget
    }

    public static var stableReferenceDate: Date {
        Calendar.current.startOfDay(for: Date()).addingTimeInterval(-60)
    }

    private var assetPrefix: String {
        let safeId = (characterId == "chaz" || characterId == "riley") ? characterId : "chaz"
        return compactIsland ? "\(safeId)_head_" : "\(safeId)_f"
    }

    private var clickedAssetName: String {
        let safeId = (characterId == "chaz" || characterId == "riley") ? characterId : "chaz"
        return compactIsland ? "\(safeId)_head_click" : "\(safeId)_click"
    }

    public var body: some View {
        ZStack {
            if expression == .clicked {
                catalogImage(clickedAssetName)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            } else if animated && FontRegistrar.isReady && !isLuminanceReduced {
                // Full 10-frame choreography driven by PocketDigit0..9!
                ForEach(0..<10, id: \.self) { digit in
                    catalogImage("\(assetPrefix)\(digit)")
                        .mask {
                            TrailingDigitMask(refDate: refDate, digit: digit, compact: compactIsland)
                        }
                }
            } else {
                catalogImage("\(assetPrefix)0")
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder
    private func catalogImage(_ name: String) -> some View {
        if preserveFullColorInWidget {
            if #available(iOS 18.0, *) {
                Image(name, bundle: .main)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .scaledToFit()
            } else {
                Image(name, bundle: .main)
                    .resizable()
                    .scaledToFit()
            }
        } else {
            Image(name, bundle: .main)
                .resizable()
                .scaledToFit()
        }
    }
}

/// Properly right-aligns `Text(refDate, style: .timer)` so the rightmost seconds digit (0..9)
/// reliably masks each of the 10 choreography frames cleanly on Lock Screen, Home Screen, AND Compact Island.
private struct TrailingDigitMask: View {
    let refDate: Date
    let digit: Int
    let compact: Bool

    var body: some View {
        Text(refDate, style: .timer)
            .font(.custom("PocketDigit\(digit)", size: compact ? 20 : 32))
            .tracking(0)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.white)
            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
            .lineLimit(1)
            .frame(width: compact ? 200 : 320, height: compact ? 24 : 36, alignment: .trailing)
            .offset(x: compact ? 2 : 3)
            .frame(width: compact ? 6 : 10, height: compact ? 16 : 24, alignment: .trailing)
            .clipped()
            .scaleEffect(x: compact ? 6.5 : 30, y: compact ? 2.5 : 14, anchor: .center)
    }
}
