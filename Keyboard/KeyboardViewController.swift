// Feasibility spike keyboard: shows what the app last saw and inserts it into the active text field.
// Runs without Full Access; it only reads the App Group container.

import UIKit

final class KeyboardViewController: UIInputViewController {
    private let nameLabel = UILabel()
    private let statusLabel = UILabel()
    private var timer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        nameLabel.font = .preferredFont(forTextStyle: .title2)
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.textAlignment = .center
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center

        let insert = button("Insert name") { [weak self] in
            // Falls back to a fixed text so insertion can be tested before the shared container works.
            let name = SharedStore.read()?.name ?? ""
            self?.textDocumentProxy.insertText(name.isEmpty ? "Goggles test" : name)
        }
        let globe = button("🌐 Next keyboard") { [weak self] in self?.advanceToNextInputMode() }
        let delete = button("⌫") { [weak self] in self?.textDocumentProxy.deleteBackward() }
        let keys = UIStackView(arrangedSubviews: [globe, insert, delete])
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
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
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
