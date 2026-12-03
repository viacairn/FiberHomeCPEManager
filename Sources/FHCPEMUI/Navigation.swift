import SwiftUI
import FHCPECore

private struct GlassEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

private struct AppLanguageKey: EnvironmentKey {
    static let defaultValue: AppLanguage = .system
}

public extension EnvironmentValues {
    var fhcpemGlassEnabled: Bool {
        get { self[GlassEnabledKey.self] }
        set { self[GlassEnabledKey.self] = newValue }
    }

    var fhcpemLanguage: AppLanguage {
        get { self[AppLanguageKey.self] }
        set { self[AppLanguageKey.self] = newValue }
    }
}

/// Segmented control backed by `ShadcnTabs`.
public struct WideTabBar: View {
    public struct Item: Identifiable, Hashable {
        public let id: Int
        public let title: String
        public init(id: Int, title: String) { self.id = id; self.title = title }
    }

    public let items: [Item]
    @Binding public var selection: Int

    public init(items: [Item], selection: Binding<Int>) {
        self.items = items; self._selection = selection
    }

    public var body: some View {
        ShadcnTabs(
            items: items.map { ShadcnTabs.Item(id: $0.id, title: $0.title) },
            selection: $selection,
            height: 30
        )
    }
}
