import KeyboardCore
import UIKit

enum Page { case letters, numbers, symbols }

enum Key: Equatable {
    /// A letter or sign, as it should be typed.
    case text(String)
    case shift, delete, space, enter, globe
    /// Puts the keyboard away. iPads have this key.
    case hide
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
    /// The space bar was dragged: the caret should move this many characters, back when negative.
    var onCaret: ((Int) -> Void)?
    /// The finger slid left from Delete: the word before the caret should go.
    var onDeleteWord: (() -> Void)?
    /// iOS opens its list of keyboards from this button, so it takes its own touches.
    let globe = UIButton(type: .custom)

    var page = Page.letters { didSet { if page != oldValue { build() } } }
    var shift = TouchLayout.Shift.off { didSet { if shift != oldValue { relabel() } } }
    var showsGlobe = false { didSet { if showsGlobe != oldValue { build() } } }
    /// An iPad's keyboard: bigger letters, wider gaps and a key that hides it.
    var isLarge = false { didSet { if isLarge != oldValue { build() } } }

    /// A finger slid over the letters without lifting: the line it drew and where
    /// the letter keys are. Returns false if the line gave no word.
    var onSwipe: (([SwipePoint], [SwipeKey]) -> Bool)?
    var swipes = true

    var layout = TouchLayout.easternPhonetic { didSet { build() } }
    var clicks = true
    private var rows: [[Cap]] = []
    private var pressed: [UITouch: Cap] = [:]
    private var repeating: Timer?
    private let preview = UILabel()

    /// Runs out when a key has been held long enough to do its second job.
    private var hold: Timer?
    /// The held key's other characters, and the finger choosing among them.
    private let more = MoreView()
    private var chooser: UITouch?
    /// The finger moving the caret from the space bar, and where it last moved it.
    private var steering: (touch: UITouch, x: CGFloat)?
    private var spaceDownX: CGFloat = 0
    /// Where the finger came down on Delete, and how many words its slide has taken.
    private var deleteDownX: CGFloat = 0
    private var deletedWords = 0
    /// Where each finger has been since it came down on a letter.
    private var lines: [UITouch: [CGPoint]] = [:]
    /// The finger that is writing a word by sliding, and the line drawn behind it.
    private var swiper: UITouch?
    private let trail = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        trail.fillColor = nil
        trail.lineWidth = 7
        trail.lineCap = .round
        trail.lineJoin = .round
        trail.zPosition = 10 // over the keys
        layer.addSublayer(trail)
        preview.isHidden = true
        preview.textAlignment = .center
        preview.font = .systemFont(ofSize: 30)
        preview.textColor = .label
        preview.backgroundColor = KeyColor.preview
        preview.layer.cornerRadius = 8
        preview.layer.masksToBounds = true
        addSubview(globe)
        addSubview(preview)
        addSubview(more)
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
            + [Cap(.text(",")), Cap(.space, width: 4.5 - globeWidth), Cap(.text("։")), Cap(.enter, width: 2)]
            + (isLarge ? [Cap(.hide, width: 1.2)] : []))
        preview.font = .systemFont(ofSize: isLarge ? 38 : 30)
        more.letterSize = isLarge ? 30 : 24

        for cap in rows.joined() { insertSubview(cap, belowSubview: globe) }
        globe.isHidden = !showsGlobe
        relabel()
        setNeedsLayout()
    }

    private func relabel() {
        for cap in rows.joined() {
            cap.scale = isLarge ? 1.3 : 1
            switch cap.key {
            case .hide: cap.show(symbol: "keyboard.chevron.compact.down")
            case .text(let text):
                cap.show(typed(text))
                // The top row says which digit a hold gives.
                cap.hint = page == .letters ? layout.digit(for: text) : nil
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
                cap.frame = isLarge ? cap.slot.insetBy(dx: 4, dy: 5) : cap.slot.insetBy(dx: 2.5, dy: rowHeight > 38 ? 4 : 3)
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
            let point = touch.location(in: self)
            if steering?.touch === touch {
                steer(to: point.x)
            } else if chooser === touch {
                more.choose(at: point)
            } else if swiper === touch {
                lines[touch]?.append(point)
                drawTrail(lines[touch] ?? [])
            } else if let old = pressed[touch], old.key == .space {
                // A drag along the space bar need not wait for the hold.
                if abs(point.x - spaceDownX) > 16 { steer(with: touch) }
            } else if pressed[touch]?.key == .delete {
                deleteWords(to: point.x)
            } else if lines[touch] != nil, goesFar(touch, to: point) {
                startSwipe(with: touch)
            } else if let old = pressed[touch], let new = cap(at: point), new !== old,
                      case .text = old.key, case .text = new.key {
                // Sliding to the next key corrects the aim.
                old.isPressed = false
                new.isPressed = true
                pressed[touch] = new
                showPreview(of: new)
                waitForMore(on: new, under: touch)
            }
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
        if clicks { UIDevice.current.playInputClick() }
        switch cap.key {
        case .text(let text):
            showPreview(of: cap)
            waitForMore(on: cap, under: touch)
            // A word can only be drawn from a letter, one finger at a time.
            if swipes, page == .letters, swiper == nil, text.count == 1, text.allSatisfy(ArmenianText.isLetter) {
                lines[touch] = [touch.location(in: self)]
            }
        case .space:
            spaceDownX = touch.location(in: self).x
            hold = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in self?.steer(with: touch) }
        case .delete:
            deleteDownX = touch.location(in: self).x
            deletedWords = 0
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
        hold?.invalidate()
        hold = nil
        let line = lines.removeValue(forKey: touch)
        if swiper === touch {
            swiper = nil
            trail.path = nil
            if types, let line {
                let keys = rows.joined().compactMap { cap -> SwipeKey? in
                    guard case .text(let text) = cap.key, text.count == 1, let letter = text.first else { return nil }
                    return SwipeKey(letter: letter, middle: SwipePoint(x: cap.slot.midX, y: cap.slot.midY))
                }
                _ = onSwipe?(line.map { SwipePoint(x: $0.x, y: $0.y) }, keys)
            }
            return
        }
        if steering?.touch === touch { return stopSteering() } // the caret moved; no space
        if chooser === touch {
            chooser = nil
            more.isHidden = true
            // A vowel and its mark go in as two keys, so they stay in one word.
            if types { more.chosen?.forEach { onKey?(.text(String($0))) } }
            return
        }
        switch cap.key {
        case .delete:
            repeating?.invalidate()
            repeating = nil
        case .shift, .show, .globe:
            break
        case .text(let text):
            if types { onKey?(.text(typed(text))) }
        case .space, .enter, .hide:
            if types { onKey?(cap.key) }
        }
    }

    /// Forgets the fingers that are down. The keys under them are about to change.
    private func release() {
        repeating?.invalidate()
        repeating = nil
        hold?.invalidate()
        hold = nil
        pressed.values.forEach { $0.isPressed = false }
        pressed = [:]
        preview.isHidden = true
        chooser = nil
        more.isHidden = true
        stopSteering()
        lines = [:]
        swiper = nil
        trail.path = nil
    }

    // MARK: Swiping

    /// True once the finger has gone further than a slide to the next key would.
    private func goesFar(_ touch: UITouch, to point: CGPoint) -> Bool {
        guard var line = lines[touch], let cap = pressed[touch] else { return false }
        line.append(point)
        lines[touch] = line
        let length = zip(line, line.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        return length > cap.slot.width * 1.4
    }

    /// From here on the finger draws a word. The keys under it stay quiet.
    private func startSwipe(with touch: UITouch) {
        hold?.invalidate()
        hold = nil
        preview.isHidden = true
        pressed[touch]?.isPressed = false
        swiper = touch
        drawTrail(lines[touch] ?? [])
    }

    private func drawTrail(_ line: [CGPoint]) {
        // The last stretch is enough to show where the finger went.
        let recent = line.suffix(60)
        guard let first = recent.first else { return trail.path = nil }
        let path = UIBezierPath()
        path.move(to: first)
        recent.dropFirst().forEach(path.addLine(to:))
        trail.strokeColor = tintColor.withAlphaComponent(0.45).cgColor
        trail.path = path.cgPath
    }

    // MARK: Held keys

    /// A key with more to offer shows it once the finger has stayed a while.
    private func waitForMore(on cap: Cap, under touch: UITouch) {
        hold?.invalidate()
        hold = nil
        guard case .text(let text) = cap.key else { return }
        let extra = layout.held(text, onLetters: page == .letters)
        guard !extra.isEmpty else { return }
        hold = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            guard let self, self.pressed[touch] === cap else { return }
            self.preview.isHidden = true
            // Up to the keyboard's top edge, over the suggestions. iOS draws nothing past it.
            self.more.show(extra.map(self.typed), above: cap.frame, within: self.bounds.width, top: -self.frame.minY)
            self.chooser = touch
        }
    }

    /// Delete slid leftwards takes a word for each key's width the finger has gone.
    /// Sliding back gives nothing back.
    private func deleteWords(to x: CGFloat) {
        let keyWidth = bounds.width / CGFloat(layout.letters.first?.count ?? 10)
        let wanted = Int((deleteDownX - x) / keyWidth)
        guard wanted > deletedWords else { return }
        // The finger is choosing words now, so the key stops repeating.
        repeating?.invalidate()
        repeating = nil
        for _ in deletedWords..<wanted {
            if clicks { UIDevice.current.playInputClick() }
            onDeleteWord?()
        }
        deletedWords = wanted
    }

    /// The space bar becomes a trackpad: from here on the finger moves the caret.
    private func steer(with touch: UITouch) {
        hold?.invalidate()
        hold = nil
        guard steering == nil, pressed[touch]?.key == .space else { return }
        steering = (touch, touch.location(in: self).x)
        rows.joined().forEach { $0.isFaded = true }
    }

    private func steer(to x: CGFloat) {
        guard let from = steering?.x else { return }
        let width: CGFloat = 9 // about one letter of the text above
        let steps = Int((x - from) / width)
        guard steps != 0 else { return }
        steering?.x = from + CGFloat(steps) * width
        onCaret?(steps)
    }

    private func stopSteering() {
        guard steering != nil else { return }
        steering = nil
        rows.joined().forEach { $0.isFaded = false }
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
    /// The keys go pale while the keyboard is a trackpad.
    var isFaded = false { didSet { [label, icon, corner].forEach { $0.alpha = isFaded ? 0.2 : 1 } } }
    /// A small sign in the key's corner: what holding the key gives.
    var hint: String? {
        didSet {
            corner.text = hint
            corner.font = .systemFont(ofSize: 9 * scale, weight: .medium)
            setNeedsLayout()
        }
    }

    private let label = UILabel()
    private let icon = UIImageView()
    private let corner = UILabel()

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
        corner.textAlignment = .right
        corner.textColor = .secondaryLabel
        addSubview(corner)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 5).cgPath
        corner.frame = CGRect(x: 0, y: 1, width: bounds.width - 3 * scale, height: 11 * scale)
    }

    /// How much bigger than a phone's the label is drawn. Set before `show`.
    var scale: CGFloat = 1

    func show(_ text: String, size: CGFloat? = nil) {
        icon.image = nil
        label.text = text
        label.font = .systemFont(ofSize: (size ?? (text.count > 1 ? 17 : 23)) * scale)
    }

    func show(symbol: String) {
        label.text = nil
        icon.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18 * scale))
    }
}

/// The other characters of a held key, in a row above it.
private final class MoreView: UIView {
    /// The one under the finger. None once the finger has left for good.
    private(set) var chosen: String?
    var letterSize: CGFloat = 24
    private var labels: [UILabel] = []
    private var key = CGRect.zero
    /// How many stand side by side, in how many rows, and whether they run leftwards.
    private var perRow = 1, rowCount = 1, opensLeft = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isUserInteractionEnabled = false
        backgroundColor = KeyColor.preview
        layer.cornerRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 3
        layer.shadowOpacity = 0.3
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// `key` is the held key's frame, in the coordinates this view is placed in.
    /// The row stays below `top`, getting lower if it must.
    func show(_ options: [String], above key: CGRect, within width: CGFloat, top: CGFloat) {
        labels.forEach { $0.removeFromSuperview() }
        self.key = key
        let bottom = key.minY - 2
        // More than five would be a long way to slide, so they take two rows,
        // the first ones in the row nearest the finger.
        perRow = options.count > 5 ? (options.count + 1) / 2 : max(options.count, 1)
        rowCount = options.count > perRow ? 2 : 1
        let size = CGSize(width: max(key.width + 4, 40), height: min(key.height + 10, (bottom - top) / CGFloat(rowCount)))
        let total = size.width * CGFloat(perRow)
        // The first one sits above the key. Near the right edge the row opens leftwards.
        opensLeft = key.midX - size.width / 2 + total > width
        let x = opensLeft ? key.midX + size.width / 2 - total : key.midX - size.width / 2
        let height = size.height * CGFloat(rowCount)
        frame = CGRect(x: min(max(x, 0), width - total), y: bottom - height, width: total, height: height)
        labels = options.enumerated().map { index, text in
            let column = opensLeft ? perRow - 1 - index % perRow : index % perRow
            let label = UILabel(frame: CGRect(x: CGFloat(column) * size.width, y: height - CGFloat(index / perRow + 1) * size.height,
                                              width: size.width, height: size.height).insetBy(dx: 3, dy: 3))
            label.text = text
            label.textAlignment = .center
            // ՛ ՜ ՝ ՞ are drawn small and high, so alone they get a little more size
            // to be told apart. Every other sign is the size of a letter.
            let isSmallMark = text.count == 1 && ("\u{055B}"..."\u{055E}").contains(text)
            label.font = .systemFont(ofSize: isSmallMark ? letterSize * 1.15 : letterSize)
            label.layer.cornerRadius = 6
            label.layer.masksToBounds = true
            addSubview(label)
            return label
        }
        isHidden = false
        choose(at: CGPoint(x: key.midX, y: key.midY))
    }

    func choose(at point: CGPoint) {
        guard !labels.isEmpty else { return chosen = nil }
        // A finger dragged well below the key wants none of them.
        var index: Int?
        if point.y <= key.maxY + key.height {
            let across = min(max(Int((point.x - frame.minX) / (frame.width / CGFloat(perRow))), 0), perRow - 1)
            // A finger still on the key, below them all, means the nearest row.
            let up = min(max(Int((frame.maxY - point.y) / (frame.height / CGFloat(rowCount))), 0), rowCount - 1)
            index = min(up * perRow + (opensLeft ? perRow - 1 - across : across), labels.count - 1)
        }
        for (offset, label) in labels.enumerated() {
            label.backgroundColor = offset == index ? .systemBlue : .clear
            label.textColor = offset == index ? .white : .label
        }
        chosen = index.map { labels[$0].text ?? "" }
    }
}
