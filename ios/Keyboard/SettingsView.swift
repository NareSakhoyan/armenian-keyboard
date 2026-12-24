import UIKit

/// The keyboard's settings, shown where the keys are.
final class SettingsView: UIView {
    var settings = Settings() { didSet { if settings != oldValue { show() } } }
    /// Called with the new settings after each change.
    var onChange: ((Settings) -> Void)?
    var onDone: (() -> Void)?

    /// In the order of `Settings.Layout.allCases`.
    private let layouts = UISegmentedControl(items: ["Հնչյունային · Phonetic", "Գրամեքենա · Typewriter"])
    private let corrects = UISwitch(), endsSentences = UISwitch(), swipes = UISwitch(), clicks = UISwitch()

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
        layouts.addTarget(self, action: #selector(changed), for: .valueChanged)

        let header = UIStackView(arrangedSubviews: [title, done])
        let rows = UIStackView(arrangedSubviews: [
            layouts,
            row("Ինքնաուղղում", "Space fixes misspelled words", corrects),
            row("Երկու բացատ՝ վերջակետ", "Two quick spaces type «։»", endsSentences),
            row("Սահելով գրել", "Slide over the letters to write a word", swipes),
            row("Ստեղների ձայն", "Key sounds", clicks),
        ])
        rows.axis = .vertical
        rows.spacing = 10

        // A phone on its side has less room than the rows need, so they scroll
        // under the title, which stays.
        let scroll = UIScrollView()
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

    private func row(_ armenian: String, _ english: String, _ toggle: UISwitch) -> UIView {
        let name = UILabel(), note = UILabel()
        name.text = armenian
        name.font = .systemFont(ofSize: 16)
        note.text = english
        note.font = .systemFont(ofSize: 12)
        note.textColor = .secondaryLabel
        let text = UIStackView(arrangedSubviews: [name, note])
        text.axis = .vertical
        toggle.accessibilityLabel = english
        toggle.addTarget(self, action: #selector(changed), for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [text, toggle])
        row.alignment = .center
        return row
    }

    private func show() {
        layouts.selectedSegmentIndex = Settings.Layout.allCases.firstIndex(of: settings.layout) ?? 0
        corrects.isOn = settings.correctsWords
        endsSentences.isOn = settings.endsSentences
        clicks.isOn = settings.clicks
        swipes.isOn = settings.swipes
    }

    @objc private func changed() {
        settings.layout = Settings.Layout.allCases[max(layouts.selectedSegmentIndex, 0)]
        settings.correctsWords = corrects.isOn
        settings.endsSentences = endsSentences.isOn
        settings.clicks = clicks.isOn
        settings.swipes = swipes.isOn
        onChange?(settings)
    }

    @objc private func close() { onDone?() }
}
