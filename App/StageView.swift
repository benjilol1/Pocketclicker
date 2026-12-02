import SwiftUI
import AVFoundation
import ActivityKit
import WidgetKit
import UIKit

@MainActor
final class StageViewModel: ObservableObject {
    @Published var characters: [WidgetCharacterMeta] = []
    @Published var state: CompanionSharedState = .initial
    @Published var interactionMode: String = "drag"
    @Published var isMuted: Bool = false
    @Published var beatBpm: Int = 0
    @Published var scalePx: Double = 186
    @Published var liveActivityRunning = false
    @Published var statusBanner: String?
    @Published var activeTray: StageTray = .none

    enum StageTray {
        case none, snacks, scenes
    }

    let webBridge = WebStageBridge()
    let pipController = PiPStageController()

    init() {
        _ = FontRegistrar.isReady
        CompanionAudioEngine.shared.configureSession()
        reloadData()
        syncPiPConfig()
        refreshLiveActivityStatus()

        webBridge.onMessage = { [weak self] payload in
            Task { @MainActor in
                self?.handleWebMessage(payload)
            }
        }
    }

    func reloadData() {
        characters = CompanionStore.shared.loadAllCharacterMeta()
        state = CompanionStore.shared.loadState()
    }

    func syncPiPConfig() {
        pipController.hideAllControls = state.pipHideAllControls
        pipController.autoFloatOnBackground = state.pipAutoFloat
        pipController.backdrop = state.pipBackdrop
    }

    private func handleWebMessage(_ payload: [String: Any]) {
        guard let type = payload["type"] as? String else { return }
        let charId = (payload["charId"] as? String) ?? "chaz"

        if type == "pressed" {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        } else if type == "sound" {
            if let cue = payload["cue"] as? String {
                CompanionAudioEngine.shared.play(charId: charId, cue: cue)
            }
        } else if type == "clicked" {
            state = CompanionStore.shared.recordWebStageEvent(charId: charId, speakerName: nil, text: nil, incrementClick: true)
        } else if type == "bubble" {
            let speakerName = payload["speakerName"] as? String
            let text = payload["text"] as? String
            state = CompanionStore.shared.recordWebStageEvent(charId: charId, speakerName: speakerName, text: text, incrementClick: false)
            if let t = text {
                pipController.syncBubble(speaker: state.activeSpeakerName, text: t, hex: state.activeBubbleTextHex)
            }
            WidgetCenter.shared.reloadAllTimelines()
            Task { await LiveActivitySync.pushStateToActiveActivities(state) }
        }
    }

    func setMode(_ mode: String) {
        interactionMode = mode
        webBridge.setMode(mode)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func toggleMute() {
        isMuted.toggle()
        CompanionAudioEngine.shared.isMuted = isMuted
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func triggerBanter() {
        webBridge.startBanter()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func giveProp(_ propId: String) {
        webBridge.giveProp(propId)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    func setBackdrop(_ bg: StageBackdrop) {
        state.backdrop = bg
        CompanionStore.shared.saveState(state)
        webBridge.setBackdrop(bg)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func cycleBeatMode() {
        switch beatBpm {
        case 0: beatBpm = 96
        case 96: beatBpm = 120
        case 120: beatBpm = 138
        default: beatBpm = 0
        }
        webBridge.setBeatBpm(beatBpm)
        statusBanner = beatBpm > 0 ? "Beat Mode: \(beatBpm) BPM (ears & tails bounce to the rhythm!)" : "Beat Mode off"
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func togglePiP() {
        syncPiPConfig()
        pipController.togglePiP()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func cycleScale() {
        if scalePx < 165 { scalePx = 186 }
        else if scalePx < 215 { scalePx = 226 }
        else { scalePx = 150 }
        webBridge.setScale(scalePx)
    }

    func resetPositions() {
        webBridge.resetLayout()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func updateActivePair(leftId: String, rightId: String) {
        state.leftCharacterId = leftId
        state.rightCharacterId = rightId
        CompanionStore.shared.saveState(state)
        webBridge.reloadPair(leftId: leftId, rightId: rightId)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await LiveActivitySync.pushStateToActiveActivities(state) }
    }

    func handleIncomingFile(_ url: URL) {
        do {
            let res = try CVCLKImporter.importCVCLK(from: url, into: CompanionStore.shared.importedCharactersURL)
            reloadData()
            statusBanner = "Imported \(res.characterNames.joined(separator: ", ")) (\(res.importedLayerCount) layers, \(res.lineCount) lines)"
            if let first = res.characterIds.first {
                let second = res.characterIds.count > 1 ? res.characterIds[1] : state.rightCharacterId
                updateActivePair(leftId: first, rightId: second)
            }
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    func refreshLiveActivityStatus() {
        liveActivityRunning = !Activity<CompanionActivityAttributes>.activities.isEmpty
    }

    func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            statusBanner = "Turn on Live Activities in iOS Settings -> Apps -> PocketClicker."
            return
        }
        Task {
            await endLiveActivity()
            let attrs = CompanionActivityAttributes(
                sessionTitle: "Chaz & Riley",
                animRefDate: AnimatedCompanionView.stableReferenceDate
            )
            let contentState = CompanionActivityAttributes.ContentState(
                leftCharacterId: state.leftCharacterId,
                rightCharacterId: state.rightCharacterId,
                activeSpeakerId: state.activeSpeakerId,
                activeSpeakerName: state.activeSpeakerName,
                currentLine: state.currentLine,
                activeBubbleTextHex: state.activeBubbleTextHex,
                leftExpression: .idle,
                rightExpression: .idle,
                clickCount: state.clickCount,
                animateSprites: state.animateWidgets,
                animateCompactIsland: state.animateCompactIsland
            )
            do {
                _ = try Activity.request(
                    attributes: attrs,
                    content: ActivityContent(state: contentState, staleDate: Date().addingTimeInterval(8 * 3600)),
                    pushType: nil
                )
                refreshLiveActivityStatus()
                statusBanner = "Live on Dynamic Island & Lock Screen (10-frame animation)!"
            } catch {
                statusBanner = "Live Activity error: \(error.localizedDescription)"
            }
        }
    }

    func endLiveActivity() async {
        for activity in Activity<CompanionActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        refreshLiveActivityStatus()
    }
}

struct StageView: View {
    @ObservedObject var vm: StageViewModel
    @State private var showTalkSheet = false

    var body: some View {
        ZStack {
            // Hidden 1pt PiP source host so iOS can launch Picture-in-Picture cleanly from anywhere
            PiPHostViewRepresentable(hostView: vm.pipController.hostView)
                .frame(width: 2, height: 2)
                .opacity(0.01)
                .allowsHitTesting(false)

            WebStageView(
                bridge: vm.webBridge,
                leftId: vm.state.leftCharacterId,
                rightId: vm.state.rightCharacterId,
                backdrop: vm.state.backdrop
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // TOP BAR
                HStack(spacing: 6) {
                    HStack(spacing: 2) {
                        modeChip(title: "Move", icon: "hand.draw", value: "drag")
                        modeChip(title: "Pet", icon: "hand.wave", value: "pet")
                    }
                    .padding(3)
                    .background(.ultraThinMaterial, in: Capsule())

                    Spacer(minLength: 4)

                    // Floating Invis PiP button!
                    Button {
                        vm.togglePiP()
                    } label: {
                        Label("PiP", systemImage: vm.pipController.isPiPActive ? "pip.exit" : "pip.enter")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(vm.pipController.isPiPActive ? Color.blue.opacity(0.35) : Color.white.opacity(0.14), in: Capsule())
                            .foregroundStyle(.white)
                    }

                    Button { vm.toggleMute() } label: {
                        Image(systemName: vm.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(vm.isMuted ? .red.opacity(0.85) : .white)
                            .frame(width: 31, height: 31)
                            .background(.ultraThinMaterial, in: Circle())
                    }

                    Button { vm.cycleScale() } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 31, height: 31)
                            .background(.ultraThinMaterial, in: Circle())
                    }

                    Button {
                        if vm.liveActivityRunning {
                            Task { await vm.endLiveActivity() }
                        } else {
                            vm.startLiveActivity()
                        }
                    } label: {
                        Label(
                            vm.liveActivityRunning ? "Live" : "Island",
                            systemImage: vm.liveActivityRunning ? "dot.radiowaves.left.and.right" : "platter.filled.top.iphone"
                        )
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(vm.liveActivityRunning ? Color.green.opacity(0.28) : Color(hex: "#EBC387").opacity(0.25))
                        .foregroundStyle(vm.liveActivityRunning ? Color.green : Color(hex: "#EBC387"))
                        .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                if let banner = vm.statusBanner {
                    Text(banner)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.top, 6)
                        .onTapGesture { vm.statusBanner = nil }
                }

                Spacer()

                // SLIDE-UP SUB-TRAY (Snacks & Toys OR Lore Backdrops)
                if vm.activeTray == .snacks {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            snackBtn("🍊", "Creamsicle", "creamsicle")
                            snackBtn("🍎", "Caramel Apple", "caramel_apple")
                            snackBtn("🍬", "Gum", "gum")
                            snackBtn("🍟", "Chips", "chips")
                            snackBtn("🥤", "Cold Soda", "soda")
                            snackBtn("🔴", "Laser Dot", "laser")
                        }
                        .padding(.horizontal, 14)
                    }
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if vm.activeTray == .scenes {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(StageBackdrop.allCases) { bg in
                                Button {
                                    vm.setBackdrop(bg)
                                } label: {
                                    Label(bg.displayName, systemImage: bg.iconName)
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 7)
                                        .background(vm.state.backdrop == bg ? Color(hex: "#EBC387") : Color.black.opacity(0.45), in: Capsule())
                                        .foregroundStyle(vm.state.backdrop == bg ? .black : .white)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // BOTTOM INTERACTIVE DOCK
                HStack(spacing: 10) {
                    dockBtn(title: "Snacks", icon: "takeoutbag.and.cup.and.straw.fill", active: vm.activeTray == .snacks) {
                        withAnimation(.spring(response: 0.28)) {
                            vm.activeTray = (vm.activeTray == .snacks) ? .none : .snacks
                        }
                    }

                    dockBtn(title: "Talk", icon: "text.bubble.fill", active: showTalkSheet) {
                        showTalkSheet = true
                    }

                    dockBtn(title: "Banter", icon: "bubble.left.and.bubble.right.fill", active: false) {
                        vm.triggerBanter()
                    }

                    dockBtn(title: vm.beatBpm > 0 ? "\(vm.beatBpm)" : "Beat", icon: "waveform", active: vm.beatBpm > 0) {
                        vm.cycleBeatMode()
                    }

                    dockBtn(title: "Scene", icon: "photo.fill", active: vm.activeTray == .scenes) {
                        withAnimation(.spring(response: 0.28)) {
                            vm.activeTray = (vm.activeTray == .scenes) ? .none : .scenes
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 12)
            }
        }
        .sheet(isPresented: $showTalkSheet) {
            TalkMoodSheet(vm: vm)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func modeChip(title: String, icon: String, value: String) -> some View {
        let active = vm.interactionMode == value
        return Button { vm.setMode(value) } label: {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(active ? Color(hex: "#EBC387") : Color.clear, in: Capsule())
                .foregroundStyle(active ? .black : .white.opacity(0.85))
        }
    }

    private func dockBtn(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(active ? Color(hex: "#EBC387") : .white.opacity(0.88))
            .frame(minWidth: 50)
        }
    }

    private func snackBtn(_ emoji: String, _ title: String, _ id: String) -> some View {
        Button {
            vm.giveProp(id)
        } label: {
            HStack(spacing: 5) {
                Text(emoji)
                Text(title).font(.caption2.weight(.semibold))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .foregroundStyle(.white)
        }
    }
}

private struct TalkMoodSheet: View {
    @ObservedObject var vm: StageViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var inputText = ""

    private let quickMoods: [(String, String, String)] = [
        ("Say Hi", "hand.wave.fill", "sayHello"),
        ("I'm Tired", "powersleep", "userTired"),
        ("Stressed", "bolt.heart.fill", "userStressed"),
        ("Feeling Down", "cloud.drizzle.fill", "userSad"),
        ("Can't Sleep", "moon.stars.fill", "userCantSleep"),
        ("Rough Day", "flame.fill", "userAngry"),
        ("Did Something Good", "star.fill", "userDidGood"),
        ("Compliment Them", "heart.fill", "compliment"),
        ("Tease Them", "face.smiling", "tease"),
        ("How Are You?", "questionmark.bubble.fill", "askHow"),
        ("What's on Your Mind?", "sparkles", "askThinking"),
        ("Val Round Won", "trophy.fill", "valWin"),
        ("Val Round Lost", "arrow.clockwise", "valLoss"),
        ("Coding / Studio", "chevron.left.forwardslash.chevron.right", "coding"),
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    TextField("Tell Chaz & Riley something...", text: $inputText)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.send)
                        .onSubmit { sendTyped() }

                    Button("Send") { sendTyped() }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(hex: "#EBC387"))
                        .foregroundStyle(.black)
                        .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal)

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10)], spacing: 10) {
                        ForEach(quickMoods, id: \.2) { title, icon, key in
                            Button {
                                vm.webBridge.talkCategory(key)
                                dismiss()
                            } label: {
                                Label(title, systemImage: icon)
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 11)
                                    .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.top, 10)
            .navigationTitle("Talk to Chaz & Riley")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func sendTyped() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        vm.webBridge.talkFreeText(trimmed)
        inputText = ""
        dismiss()
    }
}
