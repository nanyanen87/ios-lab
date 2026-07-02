import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "hammer.fill")
                .font(.largeTitle)
            Text("__APP_NAME__")
                .font(.title.bold())
            Text("ios-lab テンプレートから生成")
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    ContentView()
}
