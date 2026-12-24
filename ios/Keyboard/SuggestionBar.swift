import KeyboardCore
import UIKit

/// The row of suggested words above the keys. A tap uses one.
final class SuggestionBar: UIView {
    /// Called with the place of the tapped word among those shown.
    var onChoose: ((Int) -> Void)?
    /// The button at the end of the row was tapped.
    var onSettings: (() -> Void)?

    private let buttons = (0..<3).map { _ in UIButton(type: .custom) }
    /// The words, each kept a little inside its button so long ones don't touch.
    private let labels = (0..<3).map { _ in UILabel() }
    private lazy var stack = UIStackView(arrangedSubviews: buttons)
    private let gear = UIButton(type: .system)

    override func layoutSubviews() {
        super.layoutSubviews()
        let gearWidth: CGFloat = 40
        gear.frame = CGRect(x: bounds.maxX - gearWidth, y: 0, width: gearWidth, height: bounds.height)
        stack.frame = CGRect(x: 4, y: 4, width: bounds.width - gearWidth - 6, height: bounds.height - 8)
        stack.layoutIfNeeded()
        for (button, label) in zip(buttons, labels) {
            label.frame = button.bounds.insetBy(dx: 6, dy: 0)
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        stack.distribution = .fillEqually
        stack.spacing = 6
        addSubview(stack)
        gear.setImage(UIImage(systemName: "gearshape", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16)), for: .normal)
        gear.tintColor = .secondaryLabel
        gear.accessibilityLabel = "Settings"
        gear.addTarget(self, action: #selector(openSettings), for: .touchUpInside)
        addSubview(gear)
        for (index, button) in buttons.enumerated() {
            button.tag = index
            button.layer.cornerRadius = 6
            let label = labels[index]
            label.textAlignment = .center
            label.textColor = .label
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            button.addSubview(label)
            button.addTarget(self, action: #selector(choose(_:)), for: .touchUpInside)
        }
        show([])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ suggestions: [Suggestion]) {
        for (index, button) in buttons.enumerated() {
            let suggestion = index < suggestions.count ? suggestions[index] : nil
            // Space is about to type the one that stands out.
            let isAutomatic = suggestion?.isAutomatic == true
            labels[index].text = suggestion?.text
            button.accessibilityLabel = suggestion?.text
            button.isEnabled = suggestion != nil
            button.backgroundColor = isAutomatic ? KeyColor.letter : .clear
            labels[index].font = .systemFont(ofSize: 17, weight: isAutomatic ? .semibold : .regular)
        }
    }

    @objc private func choose(_ button: UIButton) {
        onChoose?(button.tag)
    }

    @objc private func openSettings() {
        onSettings?()
    }
}
