import KeyboardCore
import UIKit

enum Page { case letters, numbers, symbols }

enum Key: Equatable {
    /// A letter or sign, as it should be typed.
    case text(String)
    case shift, delete, space, enter, globe
    case show(Page)
}

enum KeyColor {
    static let letter = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.33) : .white }
    static let other = UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.14) : UIColor(red: 0.68, green: 0.70, blue: 0.74, alpha: 1)
    }
    static let preview = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.45, alpha: 1) : .white }
}

/// Draws the keys and turns touches into key presses.
final class KeysView: UIView {
    var onKey: ((Key) -> Void)?
    /// iOS opens its list of keyboards from this button, so it takes its own touches.
    let globe = UIButton(type: .custom)

    var page = Page.letters { didSet { if page != oldValue { build() } } }
    var shift = TouchLayout.Shift.off { didSet { if shift != oldValue { relabel() } } }
    var showsGlobe = false { didSet { if showsGlobe != oldValue { build() } } }

    private let layout = TouchLayout.easternPhonetic
    private var rows: [[Cap]] = []
    private var pressed: [UITouch: Cap] = [:]
    private var repeating: Timer?
    private let preview = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        preview.isHidden = true
        preview.textAlignment = .center
        preview.font = .systemFont(ofSize: 30)
        preview.textColor = .label
        preview.backgroundColor = KeyColor.preview
        preview.layer.cornerRadius = 8
        preview.layer.masksToBounds = true
        addSubview(globe)
        addSubview(preview)
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Keys

    private func build() {
        release()
        rows.joined().forEach { $0.removeFromSuperview() }

        let signs: [[String]], side: Key
        switch page {
        case .letters: (signs, side) = (layout.letters, .shift)
        case .numbers: (signs, side) = (layout.numbers, .show(.symbols))
        case .symbols: (signs, side) = (layout.symbols, .show(.numbers))
        }
        rows = signs.dropLast().map { $0.map { Cap(.text($0)) } }
        // The last row of signs shares its line with two wider keys.
        let last = signs.last ?? []
        let sideWidth = (CGFloat(signs.map(\.count).max() ?? 10) - CGFloat(last.count)) / 2
        rows.append([Cap(side, width: sideWidth)] + last.map { Cap(.text($0)) } + [Cap(.delete, width: sideWidth)])

        let globeWidth: CGFloat = showsGlobe ? 1.2 : 0
        rows.append([Cap(.show(page == .letters ? .numbers : .letters), width: 1.5)]
            + (showsGlobe ? [Cap(.globe, width: globeWidth)] : [])
            + [Cap(.text(",")), Cap(.space, width: 4.5 - globeWidth), Cap(.text("։")), Cap(.enter, width: 2)])

        for cap in rows.joined() { insertSubview(cap, belowSubview: globe) }
        globe.isHidden = !showsGlobe
        relabel()
        setNeedsLayout()
    }

    private func relabel() {
        for cap in rows.joined() {
            switch cap.key {
            case .text(let text): cap.show(typed(text))
            case .space: cap.show("")
            case .shift: cap.show(symbol: shift == .off ? "shift" : shift == .once ? "shift.fill" : "capslock.fill")
            case .delete: cap.show(symbol: "delete.left")
            case .enter: cap.show(symbol: "return")
            case .globe: cap.show(symbol: "globe")
            case .show(.letters): cap.show("ԱԲԳ", size: 16)
            case .show(.numbers): cap.show("123", size: 16)
            case .show(.symbols): cap.show("#+=", size: 16)
            }
        }
    }

    private func typed(_ text: String) -> String {
        page == .letters ? TouchLayout.text(for: text, shift: shift) : text
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !rows.isEmpty else { return }
        let rowHeight = bounds.height / CGFloat(rows.count)
        for (y, row) in rows.enumerated() {
            // Every row fills the width, so there is no dead space beside a key.
            let unit = bounds.width / row.reduce(0) { $0 + $1.width }
            var x: CGFloat = 0
            for cap in row {
                cap.slot = CGRect(x: x, y: CGFloat(y) * rowHeight, width: cap.width * unit, height: rowHeight)
                cap.frame = cap.slot.insetBy(dx: 2.5, dy: rowHeight > 38 ? 4 : 3)
                if cap.key == .globe { globe.frame = cap.slot }
                x += cap.slot.width
            }
        }
    }

    /// The key a touch was meant for: the nearest one, even from between keys.
    private func cap(at point: CGPoint) -> Cap? {
        guard !rows.isEmpty, bounds.height > 0 else { return nil }
        let y = min(max(Int(point.y / bounds.height * CGFloat(rows.count)), 0), rows.count - 1)
        return rows[y].first { point.x < $0.slot.maxX } ?? rows[y].last
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            // A second finger coming down means the key under the first was meant.
            for other in Array(pressed.keys) { lift(other, types: true) }
            guard let cap = cap(at: touch.location(in: self)) else { continue }
            press(cap, for: touch)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            // Sliding to the next key corrects the aim.
            guard let old = pressed[touch], let new = cap(at: touch.location(in: self)), new !== old,
                  case .text = old.key, case .text = new.key else { continue }
            old.isPressed = false
            new.isPressed = true
            pressed[touch] = new
            showPreview(of: new)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { lift(touch, types: true) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { lift(touch, types: false) }
    }

    private func press(_ cap: Cap, for touch: UITouch) {
        pressed[touch] = cap
        cap.isPressed = true
        UIDevice.current.playInputClick()
        switch cap.key {
        case .text:
            showPreview(of: cap)
        case .delete:
            onKey?(.delete)
            repeating = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
                self?.repeating = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { _ in self?.onKey?(.delete) }
            }
        case .shift, .show:
            onKey?(cap.key) // at once, as on the system keyboard
        default:
            break
        }
    }

    private func lift(_ touch: UITouch, types: Bool) {
        guard let cap = pressed.removeValue(forKey: touch) else { return }
        cap.isPressed = false
        preview.isHidden = true
        switch cap.key {
        case .delete:
            repeating?.invalidate()
            repeating = nil
        case .shift, .show, .globe:
            break
        case .text(let text):
            if types { onKey?(.text(typed(text))) }
        case .space, .enter:
            if types { onKey?(cap.key) }
        }
    }

    /// Forgets the fingers that are down. The keys under them are about to change.
    private func release() {
        repeating?.invalidate()
        repeating = nil
        pressed.values.forEach { $0.isPressed = false }
        pressed = [:]
        preview.isHidden = true
    }

    /// Shows the letter above the finger that hides it.
    private func showPreview(of cap: Cap) {
        guard case .text(let text) = cap.key else { return }
        let size = CGSize(width: max(cap.frame.width + 14, 44), height: cap.frame.height + 10)
        let x = min(max(cap.frame.midX - size.width / 2, 0), bounds.width - size.width)
        preview.frame = CGRect(x: x, y: cap.frame.minY - size.height - 2, width: size.width, height: size.height)
        preview.text = typed(text)
        preview.isHidden = false
    }
}

/// One key as it is drawn. The touches go to `KeysView`.
private final class Cap: UIView {
    let key: Key
    /// How wide the key is, counted in letter keys.
    let width: CGFloat
    /// The key's whole share of the keyboard, gaps included.
    var slot = CGRect.zero
    var isPressed = false { didSet { backgroundColor = color } }

    private let label = UILabel()
    private let icon = UIImageView()

    /// Letters are light and darken when pressed. The other keys do the opposite.
    private var color: UIColor {
        let isSign: Bool
        switch key {
        case .text, .space: isSign = true
        default: isSign = false
        }
        return isSign != isPressed ? KeyColor.letter : KeyColor.other
    }

    init(_ key: Key, width: CGFloat = 1) {
        self.key = key
        self.width = width
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = color
        layer.cornerRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 0
        layer.shadowOpacity = 0.3
        label.textAlignment = .center
        label.textColor = .label
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        icon.contentMode = .center
        icon.tintColor = .label
        for view in [label, icon] {
            view.frame = bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 5).cgPath
    }

    func show(_ text: String, size: CGFloat? = nil) {
        icon.image = nil
        label.text = text
        label.font = .systemFont(ofSize: size ?? (text.count > 1 ? 17 : 23))
    }

    func show(symbol: String) {
        label.text = nil
        icon.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18))
    }
}
