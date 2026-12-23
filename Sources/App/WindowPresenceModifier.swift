import SwiftUI

private struct WindowPresenceModifier: ViewModifier {
    let service: any DockVisibilityService
    let id: String
    @State private var windowID = UUID().uuidString

    func body(content: Content) -> some View {
        content
            .onAppear { service.windowAppeared("\(id)-\(windowID)") }
            .onDisappear { service.windowDisappeared("\(id)-\(windowID)") }
    }
}

extension View {
    /// Reports this window to the service while it is on screen.
    public func tracksWindowPresence(
        _ service: any DockVisibilityService,
        id: String
    ) -> some View {
        modifier(WindowPresenceModifier(service: service, id: id))
    }
}
