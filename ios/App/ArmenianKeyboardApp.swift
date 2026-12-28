import SwiftUI

/// The app that carries the keyboard. It explains how to turn the keyboard on
/// and gives a place to try it.
@main
struct ArmenianKeyboardApp: App {
    var body: some Scene {
        WindowGroup { SetupView() }
    }
}

/// Where the project is published. App Review needs the privacy policy to open.
private enum Links {
    static let source = URL(string: "https://github.com/NareSakhoyan/armenian-keyboard")!
    static let privacy = URL(string: "https://github.com/NareSakhoyan/armenian-keyboard/blob/main/docs/PRIVACY.md")!
}

struct SetupView: View {
    @State private var text = ""

    var body: some View {
        NavigationStack {
            List {
                // First, so the keyboard never covers it.
                Section {
                    TextField("Գրեք այստեղ · Type here", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("Փորձել · Try it")
                } footer: {
                    Text("""
                    Ստեղնաշարի կարգավորումները՝ առաջարկների տողի ⚙ կոճակով։
                    Keyboard settings: the ⚙ button beside the suggestions.
                    """)
                }

                Section {
                    Step(1, "Սեղմեք «Բացել կարգավորումները»", "Tap Open Settings below")
                    Step(2, "Սեղմեք Keyboards և միացրեք ԱԲԳ-ն", "Tap Keyboards and turn on ԱԲԳ")
                    Step(3, "Գրելիս սեղմած պահեք 🌐 կոճակը և ընտրեք ԱԲԳ", "While typing, hold 🌐 and choose ԱԲԳ")
                    Button("Բացել կարգավորումները · Open Settings") {
                        if let settings = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(settings)
                        }
                    }
                } header: {
                    Text("Միացնել · Turn it on")
                } footer: {
                    Text("""
                    Եթե Keyboards տողը չկա՝ Settings > General > Keyboard > Keyboards > \
                    Add New Keyboard։
                    If there is no Keyboards row: Settings > General > Keyboard > Keyboards > \
                    Add New Keyboard.

                    Ստեղնաշարը ինտերնետ չի օգտագործում և Full Access չի պահանջում։ \
                    Սովորած բառերը մնում են այս սարքում։

                    The keyboard never uses the internet and does not ask for Full Access. \
                    The words it learns stay on this device.
                    """)
                }

                Section {
                    Link("Գաղտնիության քաղաքականություն · Privacy Policy", destination: Links.privacy)
                    Link("Կոդը և լիցենզիաները · Source and Licenses", destination: Links.source)
                } header: {
                    Text("Ծրագրի մասին · About")
                } footer: {
                    // The word data's licenses ask for this credit.
                    Text("""
                    Open source, MIT License. Spelling data: Eastern and Western Armenian \
                    Hunspell dictionaries (MPL 1.1). Word frequencies and connections: Armenian \
                    and Western Armenian Wikipedia, FrequencyWords and the Western Armenian \
                    ArmTDP treebank (CC BY-SA 4.0).
                    """)
                }
            }
            .navigationTitle("ԱԲԳ")
        }
    }
}

private struct Step: View {
    let number: Int, armenian: String, english: String

    init(_ number: Int, _ armenian: String, _ english: String) {
        self.number = number
        self.armenian = armenian
        self.english = english
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").font(.headline).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(armenian)
                Text(english).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
