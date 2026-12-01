/// A dismissed or reopened You page cannot finish an earlier activity navigation.
struct NativeYouPresentationState: Equatable {
    var isPresented = false
    private(set) var generation: UInt64 = 0

    mutating func present() {
        generation &+= 1
        isPresented = true
    }

    func isCurrent(_ expectedGeneration: UInt64) -> Bool {
        isPresented && generation == expectedGeneration
    }
}
