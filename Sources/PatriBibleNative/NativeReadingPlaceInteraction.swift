import SwiftUI
import UniformTypeIdentifiers

/// Only an item minted by this Reader instance can produce a mutation. The
/// accepted intent survives native source-end, but cancellation/context changes
/// revoke it before asynchronous provider decoding can finish.
@MainActor
final class NativeReadingPlaceDragController: ObservableObject {
    struct Item {
        let id = UUID()
        let change: NativeReadingPlaceChange
        let destination: String
        let contextGeneration: UInt64
    }
    struct Completion { let id: UUID; let change: NativeReadingPlaceChange }
    static let type = UTType(exportedAs: "com.patribible.reading-place", conformingTo: .data)
    @Published private(set) var active: Item?
    @Published private(set) var completedChange: Completion?
    @Published var destination: Destination?
    private var accepted: (item: Item, destination: Destination)?
    private var decodedID: UUID?
    private var successfulEndID: UUID?
    private(set) var generation: UInt64 = 0
    enum Destination { case chapter, removal }

    func begin(change: NativeReadingPlaceChange, destination: String) -> Item {
        let item = prepare(change: change, destination: destination)
        _ = activate(item)
        return item
    }
    func prepare(change: NativeReadingPlaceChange, destination: String) -> Item {
        Item(change: change, destination: destination, contextGeneration: generation)
    }
    func activate(_ item: Item) -> Bool {
        guard item.contextGeneration == generation else { return false }
        cancel(); active = item
        return true
    }
    func accept(_ destination: Destination) -> UUID? {
        guard let item = active else { return nil }
        accepted = (item, destination); self.destination = nil
        return item.id
    }
    func decoded(id: UUID, data: Data?) {
        guard let accepted, accepted.item.id == id,
              data == Data(id.uuidString.utf8) else { return }
        decodedID = id
        publishIfFinished()
    }
    private func publishIfFinished() {
        guard let accepted, decodedID == accepted.item.id, successfulEndID == accepted.item.id else { return }
        let intent = accepted.item.change
        completedChange = Completion(id: accepted.item.id, change: NativeReadingPlaceChange(slot: intent.slot,
            before: intent.before, after: accepted.destination == .removal ? nil : intent.after, source: intent.source))
        self.accepted = nil; active = nil; destination = nil
        decodedID = nil; successfulEndID = nil
    }
    func end(id: UUID, accepted: Bool) {
        if active?.id == id { active = nil; destination = nil }
        if accepted, self.accepted?.item.id == id { successfulEndID = id; publishIfFinished() }
        else if self.accepted?.item.id == id { self.accepted = nil; decodedID = nil; successfulEndID = nil }
    }
    func cancel() { generation &+= 1; active = nil; accepted = nil; decodedID = nil; successfulEndID = nil; destination = nil; completedChange = nil }
    func takeCompleted() -> Completion? { defer { completedChange = nil }; return completedChange }
}

struct NativeReadingPlaceDrop: DropDelegate {
    let drag: NativeReadingPlaceDragController
    let destination: NativeReadingPlaceDragController.Destination
    var validHeight: (() -> CGFloat)? = nil
    private var maximumHeight: CGFloat? { validHeight?() }
    static func visibleChapterHeight(scripture: CGRect, dock: CGRect) -> CGFloat {
        func measured(_ frame: CGRect) -> Bool {
            !frame.isEmpty && [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
        }
        guard measured(scripture), measured(dock) else { return 0 }
        return max(0, min(scripture.height, dock.minY - scripture.minY))
    }
    private func isInside(_ info: DropInfo) -> Bool { info.location.y >= 0 && (maximumHeight.map { info.location.y < $0 } ?? true) }
    func validateDrop(info: DropInfo) -> Bool {
        let active = drag.active != nil, inside = isInside(info)
        let typed = info.hasItemsConforming(to: [NativeReadingPlaceDragController.type])
        return active && inside && typed
    }
    func dropEntered(info: DropInfo) {
        guard validateDrop(info: info) else { return }
        drag.destination = destination; NativeReadingPlaceFeedback.entered()
    }
    func dropExited(info: DropInfo) { if drag.destination == destination { drag.destination = nil } }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        let valid = validateDrop(info: info)
        if valid && drag.destination != destination { drag.destination = destination; NativeReadingPlaceFeedback.entered() }
        if !valid && drag.destination == destination { drag.destination = nil }
        return DropProposal(operation: valid ? .move : .forbidden)
    }
    func performDrop(info: DropInfo) -> Bool {
        guard validateDrop(info: info), let provider = info.itemProviders(for: [NativeReadingPlaceDragController.type]).first,
              let id = drag.accept(destination) else { return false }
        provider.loadDataRepresentation(forTypeIdentifier: NativeReadingPlaceDragController.type.identifier) { data, _ in
            Task { @MainActor in drag.decoded(id: id, data: data) }
        }
        return true
    }
}

#if os(iOS)
import UIKit

/// A stationary hold presents actions after release, leaving UIKit in charge
/// of the entire drag. Both gestures begin in the bookmark's 44-point area.
struct NativeReadingPlaceControl: UIViewRepresentable {
    let slot: NativeReadingPlaceSlot
    let reference: NativeReaderResume?
    let current: NativeReaderResume
    let savedLabel: String
    let currentLabel: String
    let appearance: NativeReaderAppearance
    let disabled: Bool
    let onTap: () -> Void
    let prepare: () -> NativeReadingPlaceActions?
    let onBeginDrag: () -> NativeReadingPlaceDragController.Item?
    let onActivateDrag: (NativeReadingPlaceDragController.Item) -> Bool
    let onEndDrag: (UUID, Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> NativeReadingPlaceHost {
        let host = NativeReadingPlaceHost()
        host.onActivate = { [weak coordinator = context.coordinator] in coordinator?.tap() }
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.hold(_:)))
        hold.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap))
        tap.require(toFail: hold)
        host.addGestureRecognizer(tap); host.addGestureRecognizer(hold)
        let drag = UIDragInteraction(delegate: context.coordinator); drag.isEnabled = true
        host.addInteraction(drag)
        return host
    }
    static func dismantleUIView(_ host: NativeReadingPlaceHost, coordinator: Coordinator) {
        host.onActivate = nil; host.isUserInteractionEnabled = false; coordinator.detach()
    }
    func updateUIView(_ host: NativeReadingPlaceHost, context: Context) {
        context.coordinator.update(self)
        let button = host.appearance
        let selected = reference?.hasSameChapter(as: current) == true
        var configuration = UIButton.Configuration.plain()
        configuration.title = String(slot.rawValue)
        configuration.image = UIImage(systemName: reference == nil ? "bookmark" : "bookmark.fill")
        let metrics = UIFontMetrics(forTextStyle: .caption1)
        let numberFont = metrics.scaledFont(for: .systemFont(ofSize: NativeReadingPlaceStyle.numberPointSize, weight: .semibold),
            maximumPointSize: NativeReadingPlaceStyle.maximumNumberPointSize, compatibleWith: host.traitCollection)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes; attributes.font = numberFont; return attributes
        }
        let symbolSize = min(NativeReadingPlaceStyle.maximumSymbolPointSize,
            metrics.scaledValue(for: NativeReadingPlaceStyle.symbolPointSize, compatibleWith: host.traitCollection))
        configuration.preferredSymbolConfigurationForImage = .init(pointSize: symbolSize, weight: .regular)
        configuration.cornerStyle = .fixed
        configuration.imagePadding = NativeCompactStyle.gap
        configuration.contentInsets = .init(top: 0, leading: NativeCompactStyle.gap, bottom: 0, trailing: NativeCompactStyle.gap)
        configuration.baseForegroundColor = UIColor(appearance.ink)
        configuration.background.backgroundColor = UIColor(reference == nil ? appearance.surface : slot.color.background(appearance: appearance))
        configuration.background.cornerRadius = NativeHighlightStyle.cornerRadius
        configuration.background.strokeColor = UIColor(selected ? appearance.ink : slot.color.background(appearance: appearance))
        configuration.background.strokeWidth = selected ? 2 : 1
        button.configuration = configuration; button.isEnabled = !disabled
        button.titleLabel?.adjustsFontForContentSizeCategory = false
        button.adjustsImageSizeForAccessibilityContentSizeCategory = false
        button.plus.isHidden = reference != nil; button.plus.tintColor = UIColor(appearance.ink)
        host.isUserInteractionEnabled = !disabled
        host.accessibilityIdentifier = "reading-place-\(slot.rawValue)"
        host.accessibilityLabel = "\(slot.name), \(savedLabel)"
        host.accessibilityValue = reference == nil ? "Empty bookmark" : selected ? "Current place" : "Saved reading place"
        host.accessibilityHint = reference == nil ? "Saves the current chapter" : "Opens the saved chapter. Hold and release for actions, or drag to move or remove."
        host.accessibilityTraits = selected ? [.button, .selected] : [.button]
        if disabled { host.accessibilityTraits.insert(.notEnabled) }
        let actions = reference == nil || disabled ? nil : prepare()
        host.accessibilityCustomActions = actions.map { actions in [
            UIAccessibilityCustomAction(name: "Go to \(savedLabel)") { _ in actions.open(); return true },
            UIAccessibilityCustomAction(name: "Move here (\(currentLabel))") { _ in actions.move(); return true },
            UIAccessibilityCustomAction(name: "Remove bookmark") { _ in actions.remove(); return true },
        ] } ?? []
    }
    final class Coordinator: NSObject, @MainActor UIDragInteractionDelegate, UIGestureRecognizerDelegate {
        var control: NativeReadingPlaceControl
        private struct PendingHold {
            let origin: CGPoint
            let actions: NativeReadingPlaceActions
        }
        private var pendingHold: PendingHold?
        private weak var sheet: UIAlertController?
        private var sheetActions: NativeReadingPlaceActions?
        private var dragging: NativeReadingPlaceDragController.Item?
        private var nativeSession: ObjectIdentifier?
        private var activated = false
        init(_ control: NativeReadingPlaceControl) { self.control = control }
        func update(_ control: NativeReadingPlaceControl) {
            let changed = self.control.slot != control.slot || self.control.reference != control.reference
                || self.control.current != control.current
            self.control = control
            if changed || control.disabled || pendingHold?.actions.isCurrent() == false || sheetActions?.isCurrent() == false {
                cancelActions()
            }
        }
        @objc func tap() { if !control.disabled && !activated { control.onTap() } }
        private func cancelActions() {
            pendingHold = nil; sheetActions = nil
            sheet?.dismiss(animated: false); sheet = nil
        }
        func detach() {
            cancelActions()
            if let dragging { control.onEndDrag(dragging.id, false) }
            dragging = nil; nativeSession = nil; activated = false
        }
        @objc func hold(_ gesture: UILongPressGestureRecognizer) {
            switch gesture.state {
            case .began:
                guard !activated, !control.disabled, control.reference != nil,
                      sheet?.presentingViewController == nil, let actions = control.prepare() else { return }
                pendingHold = PendingHold(origin: gesture.location(in: gesture.view), actions: actions)
            case .changed, .ended:
                guard let pending = pendingHold else { return }
                let location = gesture.location(in: gesture.view)
                guard hypot(location.x - pending.origin.x, location.y - pending.origin.y) <= gesture.allowableMovement else {
                    pendingHold = nil; return
                }
                if gesture.state == .ended {
                    pendingHold = nil
                    guard !activated, !control.disabled, control.reference != nil, pending.actions.isCurrent(),
                          let host = gesture.view, host.window != nil else { return }
                    present(pending.actions, from: host)
                }
            case .cancelled, .failed:
                pendingHold = nil
            default: break
            }
        }
        private func present(_ actions: NativeReadingPlaceActions, from host: UIView) {
            var responder: UIResponder? = host
            while responder != nil && !(responder is UIViewController) { responder = responder?.next }
            guard let presenter = responder as? UIViewController, presenter.presentedViewController == nil,
                  !presenter.isBeingDismissed, !presenter.isBeingPresented else { return }
            let sheet = UIAlertController(title: control.slot.name, message: nil, preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: "Go to \(control.savedLabel)", style: .default) { _ in actions.open() })
            sheet.addAction(UIAlertAction(title: "Move here (\(control.currentLabel))", style: .default) { _ in actions.move() })
            sheet.addAction(UIAlertAction(title: "Remove bookmark", style: .destructive) { _ in actions.remove() })
            sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            if let popover = sheet.popoverPresentationController {
                popover.sourceView = host; popover.sourceRect = host.bounds
            }
            self.sheet = sheet; sheetActions = actions
            presenter.present(sheet, animated: true)
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // No menu is presented while this recognizer shares the native lift.
            gestureRecognizer is UILongPressGestureRecognizer && gestureRecognizer.view === otherGestureRecognizer.view
        }
        func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
            guard !control.disabled, let item = control.onBeginDrag() else { return [] }
            dragging = item; activated = false
            nativeSession = ObjectIdentifier(session)
            let provider = NSItemProvider()
            let bytes = Data(item.id.uuidString.utf8)
            provider.registerDataRepresentation(forTypeIdentifier: NativeReadingPlaceDragController.type.identifier, visibility: .ownProcess) { completion in
                completion(bytes, nil); return nil
            }
            return [UIDragItem(itemProvider: provider)]
        }
        func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: any UIDragSession) {
            guard !activated, let dragging,
                  nativeSession == ObjectIdentifier(session) else { return }
            activated = true
            cancelActions()
            let accepted = control.onActivateDrag(dragging)
            guard accepted else { return }
            NativeReadingPlaceFeedback.entered()
        }
        func dragInteraction(_ interaction: UIDragInteraction, sessionIsRestrictedToDraggingApplication session: any UIDragSession) -> Bool { true }
        func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, didEndWith operation: UIDropOperation) {
            guard let dragging, nativeSession == ObjectIdentifier(session) else { return }
            control.onEndDrag(dragging.id, operation == .move); self.dragging = nil; nativeSession = nil; activated = false
        }
    }
}

final class NativeReadingPlaceHost: UIView {
    fileprivate let appearance = NativeReadingPlaceButton(type: .system)
    var onActivate: (() -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        appearance.isUserInteractionEnabled = false
        appearance.isAccessibilityElement = false; appearance.accessibilityElementsHidden = true
        addSubview(appearance)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); appearance.frame = bounds }
    override func accessibilityActivate() -> Bool {
        guard isUserInteractionEnabled, let onActivate else { return false }
        onActivate(); return true
    }
}

private final class NativeReadingPlaceButton: UIButton {
    let plus = UIImageView(image: UIImage(systemName: "plus.circle.fill"))
    override init(frame: CGRect) {
        super.init(frame: frame)
        plus.isAccessibilityElement = false; plus.isUserInteractionEnabled = false
        addSubview(plus)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard let imageView else { return }
        let size = NativeReadingPlaceStyle.badgeSize
        plus.frame = CGRect(x: imageView.frame.maxX - size / 2, y: imageView.frame.minY - size / 2, width: size, height: size)
    }
}

@MainActor enum NativeReadingPlaceFeedback {
    static func entered() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func changed() { UISelectionFeedbackGenerator().selectionChanged() }
}
#else
struct NativeReadingPlaceControl: View {
    let slot: NativeReadingPlaceSlot
    let reference: NativeReaderResume?
    let current: NativeReaderResume
    let savedLabel: String
    let currentLabel: String
    let appearance: NativeReaderAppearance
    let disabled: Bool
    let onTap: () -> Void
    let prepare: () -> NativeReadingPlaceActions?
    let onBeginDrag: () -> NativeReadingPlaceDragController.Item?
    let onActivateDrag: (NativeReadingPlaceDragController.Item) -> Bool
    let onEndDrag: (UUID, Bool) -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: NativeCompactStyle.gap) {
                Image(systemName: reference == nil ? "bookmark" : "bookmark.fill")
                    .overlay(alignment: .topTrailing) {
                        if reference == nil {
                            Image(systemName: "plus.circle.fill").font(.system(size: NativeReadingPlaceStyle.badgeSize))
                                .offset(x: NativeReadingPlaceStyle.badgeSize / 2, y: -NativeReadingPlaceStyle.badgeSize / 2)
                        }
                    }
                Text(String(slot.rawValue))
            }
        }
            .buttonStyle(.plain)
            .frame(minWidth: NativeCompactStyle.touchTarget, minHeight: NativeCompactStyle.touchTarget)
            .background(reference == nil ? appearance.surface : slot.color.background(appearance: appearance),
                        in: RoundedRectangle(cornerRadius: NativeHighlightStyle.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: NativeHighlightStyle.cornerRadius)
                    .stroke(reference?.hasSameChapter(as: current) == true ? appearance.ink : slot.color.background(appearance: appearance),
                            lineWidth: reference?.hasSameChapter(as: current) == true ? 2 : 1)
            }
            .disabled(disabled)
            .accessibilityLabel("\(slot.name), \(savedLabel)")
            .accessibilityIdentifier("reading-place-\(slot.rawValue)")
            .contextMenu {
                if reference != nil, let actions = prepare() {
                    Button("Go to \(savedLabel)") { actions.open() }
                    Button("Move here (\(currentLabel))") { actions.move() }
                    Button("Remove bookmark", role: .destructive) { actions.remove() }
                }
            }
    }
}
enum NativeReadingPlaceFeedback { static func entered() {}; static func changed() {} }
#endif
