import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
import WidgetKit

struct ImportAndSettingsView: View {
    @ObservedObject var vm: StageViewModel
    @State private var showCVCLKPicker = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var wallpaperSlot: WallpaperSlot = .topMedium
    @State private var isExportingWallpaper = false
    @State private var exportedWallpaperURL: URL?

    enum WallpaperSlot: String, CaseIterable, Identifiable {
        case topMedium = "Top Medium (4x2)"
        case middleMedium = "Middle Medium (4x2)"
        case topLarge = "Top Large (4x4)"
        var id: String { rawValue }
    }

    private var cvclkType: UTType {
        UTType(filenameExtension: "cvclk") ?? .data
    }

    var body: some View {
        NavigationStack {
            List {
                // 1. LOCK SCREEN & DYNAMIC ISLAND (10-Frame Choreography + Compact Island Animation!)
                Section("Lock Screen & Dynamic Island") {
                    HStack(spacing: 12) {
                        Spacer()
                        AnimatedCompanionView(
                            characterId: vm.state.leftCharacterId,
                            expression: .idle,
                            compactIsland: false,
                            animated: vm.state.animateWidgets,
                            preserveFullColorInWidget: false
                        )
                        .frame(width: 96, height: 96)

                        AnimatedCompanionView(
                            characterId: vm.state.rightCharacterId,
                            expression: .idle,
                            compactIsland: false,
                            animated: vm.state.animateWidgets,
                            preserveFullColorInWidget: false
                        )
                        .frame(width: 96, height: 96)
                        Spacer()
                    }
                    .padding(.vertical, 4)

                    Toggle("Animate Lock Screen & Widgets (10-Frame)", isOn: Binding(
                        get: { vm.state.animateWidgets },
                        set: { val in
                            vm.state.animateWidgets = val
                            CompanionStore.shared.saveState(vm.state)
                            WidgetCenter.shared.reloadAllTimelines()
                            Task { await LiveActivitySync.pushStateToActiveActivities(vm.state) }
                        }
                    ))

                    Toggle("Animate Compact Dynamic Island", isOn: Binding(
                        get: { vm.state.animateCompactIsland },
                        set: { val in
                            vm.state.animateCompactIsland = val
                            CompanionStore.shared.saveState(vm.state)
                            Task { await LiveActivitySync.pushStateToActiveActivities(vm.state) }
                        }
                    ))

                    Button {
                        vm.startLiveActivity()
                    } label: {
                        Label("Start / Refresh Lock Screen & Island (8h)", systemImage: "platter.filled.top.iphone")
                    }

                    if vm.liveActivityRunning {
                        Button(role: .destructive) {
                            Task { await vm.endLiveActivity() }
                        } label: {
                            Label("Stop Live Activity", systemImage: "xmark.circle")
                        }
                    }

                    Text("Tip: Single-tapping the small Dynamic Island opens the app (iOS rule). Touch & hold the Dynamic Island to expand and squish them right inside the Island!")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // 2. MINIMAL / INVIS-CONTROLS FLOATING PiP
                Section("Floating Picture-in-Picture (Over Other Apps)") {
                    Toggle("Hide All PiP Buttons (Invis Controls)", isOn: Binding(
                        get: { vm.state.pipHideAllControls },
                        set: { val in
                            vm.state.pipHideAllControls = val
                            CompanionStore.shared.saveState(vm.state)
                            vm.syncPiPConfig()
                        }
                    ))

                    Toggle("Auto-Float When Swiping Home", isOn: Binding(
                        get: { vm.state.pipAutoFloat },
                        set: { val in
                            vm.state.pipAutoFloat = val
                            CompanionStore.shared.saveState(vm.state)
                            vm.syncPiPConfig()
                        }
                    ))

                    Picker("PiP Backdrop", selection: Binding(
                        get: { vm.state.pipBackdrop },
                        set: { val in
                            vm.state.pipBackdrop = val
                            CompanionStore.shared.saveState(vm.state)
                            vm.syncPiPConfig()
                        }
                    )) {
                        ForEach(StageBackdrop.allCases) { bg in
                            Text(bg.displayName).tag(bg)
                        }
                    }

                    Button {
                        vm.togglePiP()
                    } label: {
                        Label(vm.pipController.isPiPActive ? "Close Floating PiP" : "Launch Floating PiP Now", systemImage: "pip.enter")
                    }

                    Text("Runs smooth 15 FPS Chaz & Riley + live banter over Discord, YouTube, or Safari. Pure OLED Black blends seamlessly over dark-mode apps.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // 3. ANIMATED 30 FPS WALLPAPER EXPORTER (FOR NUGGET ON iOS 26.4!)
                Section("30 FPS Animated Wallpaper (iOS 26.4 / Nugget)") {
                    Button {
                        exportWallpaper()
                    } label: {
                        HStack {
                            Label(
                                isExportingWallpaper ? "Rendering 30 FPS 16 Pro Max Video..." : "Export Animated Wallpaper (.mp4)",
                                systemImage: "film.stack"
                            )
                            if isExportingWallpaper {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isExportingWallpaper)

                    if let url = exportedWallpaperURL {
                        ShareLink(item: url) {
                            Label("Save / Share Exported Wallpaper .mp4", systemImage: "square.and.arrow.up")
                                .foregroundStyle(Color(hex: "#EBC387"))
                        }
                    }

                    Text("Exports a 1290x2796 30 FPS looping video using your current Stage Scene (\(vm.state.backdrop.displayName)) ready to load into Nugget's PosterBoard Live Wallpaper on iOS 26.4.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // 4. IN-CHARACTER CARE REMINDERS
                Section("Chaz & Riley Care Reminders") {
                    Toggle("Water Check (Daytime)", isOn: reminderBinding(\.reminderWater))
                    Toggle("Screen & Eye Break", isOn: reminderBinding(\.reminderBreak))
                    Toggle("Meal Check (Lunch & Dinner)", isOn: reminderBinding(\.reminderFood))
                    Toggle("3 AM Bedtime Check (Riley)", isOn: reminderBinding(\.reminderLateNight))
                }

                // 5. IMPORT & ACTIVE PAIR
                Section("Characters & .cvclk Import") {
                    Button {
                        showCVCLKPicker = true
                    } label: {
                        Label("Import .cvclk File (Supports Locked BCVCLK2)", systemImage: "doc.badge.plus")
                    }

                    Picker("Left Companion", selection: Binding(
                        get: { vm.state.leftCharacterId },
                        set: { newId in vm.updateActivePair(leftId: newId, rightId: vm.state.rightCharacterId) }
                    )) {
                        ForEach(vm.characters) { ch in Text(ch.name).tag(ch.id) }
                    }

                    Picker("Right Companion", selection: Binding(
                        get: { vm.state.rightCharacterId },
                        set: { newId in vm.updateActivePair(leftId: vm.state.leftCharacterId, rightId: newId) }
                    )) {
                        ForEach(vm.characters) { ch in Text(ch.name).tag(ch.id) }
                    }
                }

                // 6. TRANSPARENT HOME SCREEN WIDGET
                Section("Transparent Home Screen Widget") {
                    Toggle("Use Cropped Wallpaper Background", isOn: Binding(
                        get: { vm.state.useWallpaperBackground },
                        set: { val in
                            vm.state.useWallpaperBackground = val
                            CompanionStore.shared.saveState(vm.state)
                            WidgetCenter.shared.reloadAllTimelines()
                        }
                    ))

                    Picker("Widget Position", selection: $wallpaperSlot) {
                        ForEach(WallpaperSlot.allCases) { slot in Text(slot.rawValue).tag(slot) }
                    }

                    PhotosPicker(selection: $selectedPhoto, matching: .screenshots) {
                        Label("Pick Empty Home Screen Screenshot", systemImage: "photo.on.rectangle")
                    }
                    .onChange(of: selectedPhoto) { _, item in
                        guard let item = item else { return }
                        Task {
                            if let data = try? await item.loadTransferable(type: Data.self),
                               let uiImg = UIImage(data: data),
                               let cropped = cropWallpaperFor16ProMax(uiImg, slot: wallpaperSlot) {
                                CompanionStore.shared.saveWallpaperSlice(cropped)
                                vm.state.useWallpaperBackground = true
                                CompanionStore.shared.saveState(vm.state)
                                WidgetCenter.shared.reloadAllTimelines()
                                vm.statusBanner = "Saved transparent wallpaper crop for \(wallpaperSlot.rawValue)."
                            }
                        }
                    }
                }

                if let banner = vm.statusBanner {
                    Section("Status") {
                        Text(banner).font(.caption)
                    }
                }
            }
            .navigationTitle("Island, PiP & Setup")
            .fileImporter(
                isPresented: $showCVCLKPicker,
                allowedContentTypes: [cvclkType, .json, .data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let first = urls.first {
                    vm.handleIncomingFile(first)
                }
            }
        }
    }

    private func reminderBinding(_ keyPath: WritableKeyPath<CompanionSharedState, Bool>) -> Binding<Bool> {
        Binding(
            get: { vm.state[keyPath: keyPath] },
            set: { val in
                vm.state[keyPath: keyPath] = val
                CompanionStore.shared.saveState(vm.state)
                Task {
                    let msg = await ReminderManager.syncReminders(state: vm.state)
                    vm.statusBanner = msg
                }
            }
        )
    }

    private func exportWallpaper() {
        isExportingWallpaper = true
        exportedWallpaperURL = nil
        let bg = vm.state.backdrop
        Task {
            do {
                let url = try await WallpaperExporter.exportAnimatedWallpaper(backdrop: bg)
                exportedWallpaperURL = url
                vm.statusBanner = "Rendered 30 FPS 16 Pro Max wallpaper! Tap Share above to save to Files or Photos."
            } catch {
                vm.statusBanner = "Wallpaper export failed: \(error.localizedDescription)"
            }
            isExportingWallpaper = false
        }
    }

    private func cropWallpaperFor16ProMax(_ image: UIImage, slot: WallpaperSlot) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let rect: CGRect
        switch slot {
        case .topMedium: rect = CGRect(x: w * 0.065, y: h * 0.088, width: w * 0.87, height: h * 0.175)
        case .middleMedium: rect = CGRect(x: w * 0.065, y: h * 0.295, width: w * 0.87, height: h * 0.175)
        case .topLarge: rect = CGRect(x: w * 0.065, y: h * 0.088, width: w * 0.87, height: h * 0.382)
        }
        guard let cropped = cg.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }
}
