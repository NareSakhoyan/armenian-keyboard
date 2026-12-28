import KeyboardCore
import UIKit

/// The keyboard's settings, shown where the keys are.
final class SettingsView: UIView {
    var settings = Settings() { didSet { if settings != oldValue { show() } } }
    /// Called with the new settings after each change.
    var onChange: ((Settings) -> Void)?
    var onDone: (() -> Void)?
    /// The user asked, twice, to forget what the keyboard learned from them.
    var onForget: (() -> Void)?

    /// In the order of `Dialect.allCases`, each named in its own spelling.
    private let dialects = UISegmentedControl(items: ["Արևելյան · Eastern", "Արեւմտեան · Western"])
    /// In the order of `Settings.Layout.allCases`.
    private let layouts = UISegmentedControl(items: ["Հնչյունային · Phonetic", "Գրամեքենա · Typewriter"])
    private let corrects = UISwitch(), endsSentences = UISwitch(), swipes = UISwitch(), clicks = UISwitch()
    private let scroll = UIScrollView()
    private let forget = UIButton(type: .system)
    /// A keyboard cannot show an alert, so the button asks by needing a second tap.
    private enum Forgetting { case idle, asked, done }
    private var forgetting = Forgetting.idle { didSet { showForget() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        let title = UILabel()
        title.text = "Կարգավորումներ · Settings"
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        let done = UIButton(type: .system)
        done.setTitle("Փակել · Done", for: .normal)
        done.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        done.setContentHuggingPriority(.required, for: .horizontal)
        done.addTarget(self, action: #selector(close), for: .touchUpInside)
        dialects.addTarget(self, action: #selector(changed), for: .valueChanged)
        layouts.addTarget(self, action: #selector(changed), for: .valueChanged)

        let header = UIStackView(arrangedSubviews: [title, done])
        let rows = UIStackView(arrangedSubviews: [
            dialects,
            layouts,
            row("Ինքնաուղղում", "Space fixes misspelled words", corrects),
            row("Երկու բացատ՝ վերջակետ", "Two quick spaces type «։»", endsSentences),
            row("Սահելով գրել", "Slide over the letters to write a word", swipes),
            row("Ստեղների ձայն", "Key sounds", clicks),
            row("Սովորած բառերը", "Learned from your typing", forget),
        ])
        forget.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        forget.setContentHuggingPriority(.required, for: .horizontal)
        forget.setContentCompressionResistancePriority(.required, for: .horizontal)
        forget.addTarget(self, action: #selector(tapForget), for: .touchUpInside)
        showForget()
        rows.axis = .vertical
        rows.spacing = 10

        // A phone on its side has less room than the rows need, so they scroll
        // under the title, which stays.
        if #available(iOS 26.0, *) {
            // The blur iOS puts on a scroll view's edges makes the first row unreadable here.
            scroll.topEdgeEffect.isHidden = true
            scroll.bottomEdgeEffect.isHidden = true
        }
        for (view, parent) in [(header, self), (scroll, self), (rows, scroll)] as [(UIView, UIView)] {
            view.translatesAutoresizingMaskIntoConstraints = false
            parent.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            header.heightAnchor.constraint(equalToConstant: 32),
            header.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 14),
            header.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -14),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            rows.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            rows.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -8),
            rows.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 14),
            rows.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -14),
            rows.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -28),
        ])
        show()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func row(_ armenian: String, _ english: String, _ control: UIControl) -> UIView {
        let name = UILabel(), note = UILabel()
        name.text = armenian
        name.font = .systemFont(ofSize: 16)
        note.text = english
        note.font = .systemFont(ofSize: 12)
        note.textColor = .secondaryLabel
        note.numberOfLines = 2
        let text = UIStackView(arrangedSubviews: [name, note])
        text.axis = .vertical
        if control is UISwitch {
            control.accessibilityLabel = english
            control.addTarget(self, action: #selector(changed), for: .valueChanged)
        }
        let row = UIStackView(arrangedSubviews: [text, control])
        row.alignment = .center
        row.spacing = 8
        return row
    }

    /// Call when the settings come on screen: a half-given answer does not wait.
    func willShow() {
        forgetting = .idle
        scroll.contentOffset = .zero
        // On a phone held sideways there are rows below the edge. This shows it.
        scroll.flashScrollIndicators()
    }

    private func showForget() {
        switch forgetting {
        case .idle: forget.setTitle("Մոռանալ · Forget", for: .normal)
        case .asked: forget.setTitle("Հաստատել · Confirm", for: .normal)
        case .done: forget.setTitle("Մոռացված է · Forgotten", for: .normal)
        }
        forget.tintColor = forgetting == .done ? .secondaryLabel : .systemRed
        forget.isEnabled = forgetting != .done
    }

    @objc private func tapForget() {
        guard forgetting == .asked else { return forgetting = .asked }
        onForget?()
        forgetting = .done
    }

    private func show() {
        dialects.selectedSegmentIndex = Dialect.allCases.firstIndex(of: settings.dialect) ?? 0
        layouts.selectedSegmentIndex = Settings.Layout.allCases.firstIndex(of: settings.layout) ?? 0
        corrects.isOn = settings.correctsWords
        endsSentences.isOn = settings.endsSentences
        clicks.isOn = settings.clicks
        swipes.isOn = settings.swipes
    }

    @objc private func changed() {
        settings.dialect = Dialect.allCases[max(dialects.selectedSegmentIndex, 0)]
        settings.layout = Settings.Layout.allCases[max(layouts.selectedSegmentIndex, 0)]
        settings.correctsWords = corrects.isOn
        settings.endsSentences = endsSentences.isOn
        settings.clicks = clicks.isOn
        settings.swipes = swipes.isOn
        onChange?(settings)
    }

    @objc private func close() { onDone?() }
}
