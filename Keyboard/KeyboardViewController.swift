// Feasibility spike keyboard: shows what the app last saw and inserts it into the active text field.
// Runs without Full Access; it only reads the App Group container.

import UIKit

final class KeyboardViewController: UIInputViewController {
    private let nameLabel = UILabel()
    private let statusLabel = UILabel()
    private var timer: Timer?
    private var globe = UIButton()

    override func viewDidLoad() {
        super.viewDidLoad()
        nameLabel.font = .preferredFont(forTextStyle: .title2)
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.textAlignment = .center
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center

        let insert = button("Insert name") { [weak self] in
            // No name means no assessed item on screen; inserting anything else would misname the item.
            if let name = SharedStore.read()?.name, !name.isEmpty { self?.textDocumentProxy.insertText(name) }
        }
        globe = button("🌐") { [weak self] in self?.advanceToNextInputMode() }
        // A keyboard cannot select text in the app it types into, so the field is emptied instead.
        let clear = button("Clear") { [weak self] in self?.clearField() }
        let delete = button("⌫") { [weak self] in self?.textDocumentProxy.deleteBackward() }
        let keys = UIStackView(arrangedSubviews: [globe, clear, insert, delete])
        keys.distribution = .fillEqually
        keys.spacing = 8

        let stack = UIStackView(arrangedSubviews: [nameLabel, statusLabel, keys])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            view.heightAnchor.constraint(equalToConstant: 180),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // The system shows its own switch key on most phones; ours is only for when it does not.
        globe.isHidden = !needsInputModeSwitchKey
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
    }

    private func clearField() {
        let proxy = textDocumentProxy
        proxy.adjustTextPosition(byCharacterOffset: proxy.documentContextAfterInput?.count ?? 0)
        // The proxy shows only the text near the cursor, so delete until nothing is left before it.
        for _ in 0..<500 where proxy.hasText { proxy.deleteBackward() }
    }

    private func refresh() {
        guard let latest = SharedStore.read() else {
            nameLabel.text = "No scan"
            statusLabel.text = "Cannot read the shared container"
            return
        }
        nameLabel.text = latest.name.isEmpty ? "No item seen yet" : latest.name
        statusLabel.text = latest.status
    }

    private func button(_ title: String, action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.gray()
        config.title = title
        let button = UIButton(configuration: config, primaryAction: UIAction { _ in action() })
        button.accessibilityLabel = title
        return button
    }
}
