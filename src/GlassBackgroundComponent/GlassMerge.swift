import Foundation
import UIKit
import ComponentFlow

/// An interactive glass button that melts into its neighbours while a finger stretches it (`GlassMergeGroup`). `container`
/// is the button's own glass container, placed where the glass was, or one it shares with buttons beside it. Its glass
/// lies in a plain view there, which the group can move without the button's layout knowing. Glass whose owner must find it
/// where it put it (the chat's input field, the navigation bar's capsules) stays there and leaves only while lent: such an
/// owner calls `returnGlass` before it lays the glass out.
public final class GlassMergeMember {
    private final class HomeView: UIView {
        var touched: (() -> Void)?
        /// The glass this view stands in for while it is lent: takes the touch once it is back.
        weak var standsInFor: UIView?
        var leftWindow: (() -> Void)?

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            if let glass = self.standsInFor {
                guard self.bounds.contains(point), self.isUserInteractionEnabled else {
                    return nil
                }
                // In the window's coordinates: this view is gone once the glass is back.
                let location = self.convert(point, to: nil)
                self.touched?()
                return glass.hitTest(glass.convert(location, from: nil), with: event)
            }
            if self.bounds.contains(point) {
                self.touched?()
            }
            return super.hitTest(point, with: event)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if self.window == nil {
                self.leftWindow?()
            }
        }
    }

    private enum Storage {
        /// The glass lies in `host`, in `home`.
        case hosted
        /// The glass is where its owner put it; `home` holds its place while it is lent.
        case inPlace(glass: UIView)
        /// As `inPlace`, for glass that can be lent by itself.
        case capsule(GlassContextExtractableContainer)
    }

    public let container: GlassBackgroundContainerView
    private let storage: Storage
    private let home = HomeView()
    private let host = UIView()
    private weak var borrower: UIView?
    private var placeBounds = CGRect()
    private var placeCenter = CGPoint()
    private var pressRecognizer: GlassPressRecognizer?
    private var holdingWatcher: HomeView?
    fileprivate weak var group: GlassMergeGroup?
    /// A finger is on the button.
    public private(set) var isPressed = false
    private let ownsContainer: Bool
    /// A view drawn over the glass from outside its container (a badge), taking no touches: it goes with the glass, above
    /// the container that holds it.
    private let overlay: UIView?
    private weak var overlayHome: UIView?
    private var overlayFrame = CGRect()

    /// A button with a container of its own.
    public convenience init(container: GlassBackgroundContainerView = GlassBackgroundContainerView(), glass: UIView, overlay: UIView? = nil) {
        self.init(container: container, ownsContainer: true, home: container.contentView, glass: glass, overlay: overlay)
    }

    /// A button whose glass lies in `view`, somewhere inside a container it shares.
    public convenience init(sharedContainer: GlassBackgroundContainerView, view: UIView, glass: UIView) {
        self.init(container: sharedContainer, ownsContainer: false, home: view, glass: glass, overlay: nil)
    }

    private init(container: GlassBackgroundContainerView, ownsContainer: Bool, home: UIView, glass: UIView, overlay: UIView?) {
        self.container = container
        self.storage = .hosted
        self.ownsContainer = ownsContainer
        self.overlay = overlay
        home.insertSubview(self.home, at: 0)
        self.host.addSubview(glass)
        self.home.addSubview(self.host)
        self.home.touched = { [weak self] in
            // A touch on a button whose glass is still with a neighbour that springs back: the glass comes home to take it.
            guard let self, self.isLent, let group = self.group, !group.isPressed else {
                return
            }
            group.end()
        }
        self.watchWindow()
    }

    /// Glass that stays where its owner lays it out, somewhere inside `container`. The presses on it are followed here.
    public convenience init(container: GlassBackgroundContainerView, inPlace glass: UIView) {
        self.init(container: container, storage: .inPlace(glass: glass), pressView: glass)
        self.home.standsInFor = glass
        self.home.touched = { [weak self] in
            guard let self, let group = self.group, !group.isPressed else {
                return
            }
            group.end()
        }
    }

    /// As `init(container:inPlace:)`, for a capsule that can open a context menu (which ends the merge).
    public convenience init(container: GlassBackgroundContainerView, capsule: GlassContextExtractableContainer) {
        self.init(container: container, storage: .capsule(capsule), pressView: capsule.contentView)
        self.home.isHidden = true
        capsule.glassWillExtract = { [weak self] in
            self?.endMerge()
        }
    }

    private init(container: GlassBackgroundContainerView, storage: Storage, pressView: UIView) {
        self.container = container
        self.storage = storage
        self.ownsContainer = false
        self.overlay = nil
        let pressRecognizer = GlassPressRecognizer(pressedChanged: { [weak self] isPressed in
            self?.setPressed(isPressed)
        })
        self.pressRecognizer = pressRecognizer
        pressView.addGestureRecognizer(pressRecognizer)
        self.watchWindow()
    }

    deinit {
        if let pressRecognizer = self.pressRecognizer {
            pressRecognizer.view?.removeGestureRecognizer(pressRecognizer)
        }
    }

    private func watchWindow() {
        self.home.leftWindow = { [weak self] in
            // On the next turn: this runs inside a change of the view hierarchy.
            DispatchQueue.main.async {
                guard let self, self.place.window == nil || (self.isLent && self.home.window == nil) else {
                    return
                }
                self.group?.memberLeftWindow(self)
            }
        }
    }

    var isLent: Bool {
        switch self.storage {
        case .hosted:
            return self.host.superview !== self.home
        case .inPlace, .capsule:
            return self.borrower != nil
        }
    }

    /// The view that lies where the glass belongs, whether the glass is lent or not.
    private var place: UIView {
        switch self.storage {
        case .hosted:
            return self.home
        case let .inPlace(glass):
            return self.isLent ? self.home : glass
        case let .capsule(capsule):
            return capsule
        }
    }

    /// The glass back in its own place if it is lent: its owner is about to lay it out.
    public func returnGlass() {
        if self.isLent {
            self.group?.end()
        }
    }

    /// Lays out the container (its frame is the owner's) and the glass's place in it. The glass's own frame is in
    /// `size`'s coordinates, set by the owner.
    public func update(size: CGSize, isDark: Bool, transition: ComponentTransition) {
        guard case .hosted = self.storage else {
            return
        }
        if self.ownsContainer {
            self.container.update(size: size, isDark: isDark, transition: transition)
        }
        let bounds = CGRect(origin: CGPoint(), size: size)
        transition.setFrame(view: self.home, frame: bounds)
        if !self.isLent {
            transition.setFrame(view: self.host, frame: bounds)
        }
    }

    public func setPressed(_ isPressed: Bool) {
        if self.isPressed != isPressed {
            self.isPressed = isPressed
            self.group?.pressedChanged(self, isPressed: isPressed)
        }
    }

    /// On screen at full strength: glass in a shared container ignores its own alpha, so one that fades stays home.
    fileprivate var canBeLent: Bool {
        guard self.place.window != nil, !self.isLent else {
            return false
        }
        if case let .capsule(capsule) = self.storage, capsule.isGlassLent {
            return false
        }
        var view: UIView? = self.place
        while let current = view {
            if current.isHidden || current.alpha < 1.0 || (current.layer.presentation()?.opacity ?? 1.0) < 0.99 {
                return false
            }
            view = current.superview
        }
        return true
    }

    /// Whether this button's glass joins `other`'s container while `other` is stretched: near it, and not scaled (it is
    /// appearing or leaving then, and would come in at its full size).
    fileprivate func isNeighbour(of other: GlassMergeMember, reach: CGFloat) -> Bool {
        guard self !== other, self.container !== other.container, self.canBeLent, self.place.window === other.place.window else {
            return false
        }
        let place = self.place
        let frame = place.convert(place.bounds, to: other.place)
        guard !frame.isEmpty, abs(frame.width - place.bounds.width) < 1.0 else {
            return false
        }
        return other.place.bounds.insetBy(dx: -reach, dy: -reach).intersects(frame)
    }

    fileprivate func lend(to other: GlassMergeMember) {
        let target = other.container.contentView
        let frame = self.place.convert(self.place.bounds, to: target)
        switch self.storage {
        case .hosted:
            target.insertSubview(self.host, at: 0)
            self.host.frame = frame
        case let .inPlace(glass):
            guard let superview = glass.superview else {
                return
            }
            self.placeBounds = glass.bounds
            self.placeCenter = glass.center
            self.home.isUserInteractionEnabled = glass.isUserInteractionEnabled
            self.home.frame = glass.frame
            superview.insertSubview(self.home, aboveSubview: glass)
            // Straight from one superview to the other: an input field in the glass stays first responder.
            target.insertSubview(glass, at: 0)
            glass.frame = frame
            self.borrower = target
        case let .capsule(capsule):
            capsule.addSubview(self.home)
            let glass = capsule.lendGlass()
            target.insertSubview(glass, at: 0)
            glass.frame = frame
            self.borrower = target
        }
        if let overlay = self.overlay, let overlayHome = overlay.superview, let target = other.container.superview {
            self.overlayHome = overlayHome
            self.overlayFrame = overlay.frame
            let frame = overlayHome.convert(overlay.frame, to: target)
            target.insertSubview(overlay, aboveSubview: other.container)
            overlay.frame = frame
        }
    }

    fileprivate func takeBack() {
        switch self.storage {
        case .hosted:
            self.home.addSubview(self.host)
            self.host.frame = self.home.bounds
        case let .inPlace(glass):
            // Unless the owner has moved it since.
            if let superview = self.home.superview, glass.superview === self.borrower {
                superview.insertSubview(glass, aboveSubview: self.home)
                glass.bounds = self.placeBounds
                glass.center = self.placeCenter
            }
            self.borrower = nil
            self.home.removeFromSuperview()
        case let .capsule(capsule):
            if capsule.isGlassLent, capsule.lendGlass().superview === self.borrower {
                capsule.reclaimGlass()
            }
            self.borrower = nil
            self.home.removeFromSuperview()
        }
        if let overlay = self.overlay, let overlayHome = self.overlayHome {
            self.overlayHome = nil
            overlayHome.addSubview(overlay)
            overlay.frame = self.overlayFrame
        }
    }

    /// Glass that stays in place tells when its screen goes away only while something watches the container for it.
    fileprivate func beginHolding() {
        if case .hosted = self.storage {
            return
        }
        self.holdingWatcher = HomeView()
        self.holdingWatcher?.isHidden = true
        self.holdingWatcher?.leftWindow = self.home.leftWindow
        if let holdingWatcher = self.holdingWatcher {
            self.container.contentView.addSubview(holdingWatcher)
        }
    }

    fileprivate func endHolding() {
        self.holdingWatcher?.leftWindow = nil
        self.holdingWatcher?.removeFromSuperview()
        self.holdingWatcher = nil
    }

    /// The glasses back in their own places (`GlassMergeGroup.end`).
    public func endMerge() {
        self.group?.end()
    }
}

/// A view with one glass to melt with its neighbours', for owners that know it only as a view.
public protocol GlassMergeView: UIView {
    var glassMember: GlassMergeMember { get }
}

/// Melts neighbouring glass buttons together while one is stretched. UIKit joins glass shapes smoothly only inside one
/// `UIGlassContainerEffect`, but buttons that fade or scale one by one need containers of their own: glass in a shared
/// container ignores its alpha. So the neighbours' glass moves into the pressed button's container at the touch, and back
/// once the button has sprung home. The pressed glass itself never moves: its touch goes on. Buttons that always show
/// together need none of this: put them in one `GlassBackgroundContainerView`.
public final class GlassMergeGroup {
    private struct WeakMember {
        weak var value: GlassMergeMember?
    }

    private var members: [WeakMember] = []
    private weak var current: GlassMergeMember?
    private var lent: [GlassMergeMember] = []
    private var returnTimer: Timer?

    /// How far around a button its neighbours join: past the farthest the glass stretches.
    private static let reach: CGFloat = 60.0
    /// The interactive glass's spring back, after the lift.
    private static let returnDelay: Double = 0.9

    public init() {
    }

    deinit {
        self.returnTimer?.invalidate()
    }

    /// Held weakly: a button that goes away leaves by itself.
    public func add(_ member: GlassMergeMember) {
        self.members.removeAll(where: { $0.value == nil || $0.value === member })
        self.members.append(WeakMember(value: member))
        member.group = self
    }

    /// Whether a button holds the finger.
    public var isPressed: Bool {
        return self.members.contains(where: { $0.value?.isPressed ?? false })
    }

    fileprivate func pressedChanged(_ member: GlassMergeMember, isPressed: Bool) {
        if isPressed {
            self.begin(member)
        } else if self.current === member {
            self.returnTimer?.invalidate()
            let timer = Timer(timeInterval: GlassMergeGroup.returnDelay, repeats: false, block: { [weak self] _ in
                self?.end()
            })
            self.returnTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    fileprivate func memberLeftWindow(_ member: GlassMergeMember?) {
        if let member, self.current === member || member.isLent {
            self.end()
        }
    }

    private func begin(_ member: GlassMergeMember) {
        self.returnTimer?.invalidate()
        self.returnTimer = nil
        if self.current === member {
            return
        }
        self.end()
        guard GlassBackgroundContainerView.mergesShapes else {
            return
        }
        let neighbours = self.members.compactMap { $0.value }.filter { $0.isNeighbour(of: member, reach: GlassMergeGroup.reach) }
        self.current = member
        guard !neighbours.isEmpty else {
            return
        }
        self.lent = neighbours
        self.withoutAnimation {
            member.beginHolding()
            for other in neighbours {
                other.lend(to: member)
            }
        }
    }

    /// Every glass back in its own container at once: the button has settled, or the owner needs the buttons apart (a
    /// scroll, a menu's morph, a button that appears or leaves).
    public func end() {
        self.returnTimer?.invalidate()
        self.returnTimer = nil
        let current = self.current
        self.current = nil
        guard !self.lent.isEmpty else {
            return
        }
        let lent = self.lent
        self.lent.removeAll()
        self.withoutAnimation {
            for member in lent {
                member.takeBack()
            }
            current?.endHolding()
        }
    }

    private func withoutAnimation(_ f: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        UIView.performWithoutAnimation(f)
        CATransaction.commit()
    }
}

/// Reports a finger on a view, from the touch to its end, without taking part in the other gestures.
public final class GlassPressRecognizer: UIGestureRecognizer {
    private let pressedChanged: (Bool) -> Void
    /// The finger has moved enough to stretch the glass (once per touch).
    public var dragBegan: (() -> Void)?
    private var startLocation: CGPoint?
    private var didDrag = false

    public init(pressedChanged: @escaping (Bool) -> Void) {
        self.pressedChanged = pressedChanged
        super.init(target: nil, action: nil)

        self.cancelsTouchesInView = false
        self.delaysTouchesBegan = false
        self.delaysTouchesEnded = false
    }

    override public func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
        return false
    }

    override public func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
        return false
    }

    override public func reset() {
        super.reset()
        self.startLocation = nil
        self.didDrag = false
        self.pressedChanged(false)
    }

    override public func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if self.startLocation == nil {
            self.startLocation = touches.first?.location(in: nil)
        }
        self.pressedChanged(true)
    }

    override public func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard !self.didDrag, let start = self.startLocation, let location = touches.first?.location(in: nil) else {
            return
        }
        if hypot(location.x - start.x, location.y - start.y) > 4.0 {
            self.didDrag = true
            self.dragBegan?()
        }
    }

    override public func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        self.pressedChanged(false)
        self.state = .failed
    }

    override public func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        self.pressedChanged(false)
        self.state = .failed
    }
}
