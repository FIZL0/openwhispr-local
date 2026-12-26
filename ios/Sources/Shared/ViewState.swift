import SwiftUI

/// SwiftUI's `@State`, as the plain property wrapper. The iOS 27 SDK also declares a `State` macro, and `@State`
/// picks it; its plugin (SwiftUIMacros) ships only inside Xcode, so a Linux build can't expand it. A type alias names
/// only the type, so `@ViewState` works the way `@State` always did.
typealias ViewState<Value> = SwiftUI.State<Value>
