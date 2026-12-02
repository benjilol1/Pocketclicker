import SwiftUI
import WidgetKit

@main
struct PocketClickerApp: App {
    @StateObject private var vm = StageViewModel()

    var body: some Scene {
        WindowGroup {
            MainTabView(vm: vm)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    vm.handleIncomingFile(url)
                }
        }
    }
}

struct MainTabView: View {
    @ObservedObject var vm: StageViewModel

    var body: some View {
        TabView {
            StageView(vm: vm)
                .tabItem {
                    Label("Stage", systemImage: "sparkles")
                }

            ImportAndSettingsView(vm: vm)
                .tabItem {
                    Label("Characters & Island", systemImage: "square.and.arrow.down")
                }
        }
        .tint(Color(hex: "#EBC387"))
    }
}
