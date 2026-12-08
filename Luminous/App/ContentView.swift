import SwiftUI

enum LuminousTheme {
    static let paper = Color(red: 247 / 255, green: 245 / 255, blue: 239 / 255)
    static let forest = Color(red: 52 / 255, green: 75 / 255, blue: 65 / 255)
    static let moss = Color(red: 232 / 255, green: 237 / 255, blue: 228 / 255)
    static let muted = Color(red: 124 / 255, green: 131 / 255, blue: 123 / 255)
}

struct ContentView: View {
    var viewModel: InspirationViewModel?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { InspirationScreen(viewModel: viewModel, onOpenCamera: { selection = 1 }) }
                .tabItem { Label("灵光", systemImage: "sparkles") }.tag(0)
            NavigationStack { CameraScreen() }
                .tabItem { Label("快门", systemImage: "camera") }.tag(1)
            NavigationStack { CalendarScreen() }
                .tabItem { Label("时光", systemImage: "calendar") }.tag(2)
        }
        .tint(LuminousTheme.forest)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: selection)
    }
}

private struct InspirationScreen: View {
    var viewModel: InspirationViewModel?
    let onOpenCamera: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(Date.now, format: .dateTime.year().month().day().weekday())
                    .font(.subheadline).foregroundStyle(LuminousTheme.muted)
                Text("今日灵光").font(.system(.largeTitle, design: .serif, weight: .semibold))
                VStack(alignment: .leading, spacing: 16) {
                    Text("DAILY INSPIRATION").font(.caption.weight(.semibold)).tracking(2)
                    Text(viewModel?.prompt?.title ?? "今日命题读取中")
                        .font(.system(.title, design: .serif))
                    Text(viewModel?.prompt?.hint ?? "每天一个命题，一次快门，一首无字的诗。")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
                .background(LuminousTheme.moss, in: RoundedRectangle(cornerRadius: 16))
                Text("今日快门 1/1").font(.subheadline)
                if let message = viewModel?.errorMessage {
                    Text(message).foregroundStyle(.red)
                }
                Button(action: onOpenCamera) {
                    Text("去寻找灵光").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("前往快门页面")
            }
            .padding(20)
        }
        .background(LuminousTheme.paper)
        .task { viewModel?.refresh() }
        .navigationTitle("灵光摄影")
        .toolbar {
            NavigationLink {
                SettingsScreen()
            } label: {
                Image(systemName: "gearshape").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("设置")
        }
    }
}

private struct CameraScreen: View {
    var body: some View {
        ContentUnavailableView("相机准备中", systemImage: "camera.viewfinder", description: Text("摄影功能正在开发。"))
            .navigationTitle("快门")
    }
}

private struct CalendarScreen: View {
    var body: some View {
        ContentUnavailableView("时光尚空", systemImage: "calendar", description: Text("你的摄影日历将在这里呈现。"))
            .navigationTitle("时光")
    }
}

private struct SettingsScreen: View {
    var body: some View {
        List {
            Section("关于") { Text("每天一个命题，一次快门，一首无字的诗。") }
        }
        .navigationTitle("设置")
    }
}

#Preview { ContentView(viewModel: nil) }

#Preview("相机状态") { NavigationStack { CameraScreen() } }
#Preview("日历空状态") { NavigationStack { CalendarScreen() } }
