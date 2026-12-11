//
//  ShareViewController.swift
//  WishieShare
//

import SwiftUI
import UIKit

/// Principal class of the share extension (`NSExtensionPrincipalClass`); hosts the SwiftUI sheet.
final class ShareViewController: UIViewController {
    private var model: ShareViewModel?
    private var loadTask: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        let model = ShareViewModel(
            onDone: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil)
            },
            onCancel: { [weak self] in
                self?.loadTask?.cancel()
                self?.extensionContext?.cancelRequest(
                    withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
                )
            }
        )
        self.model = model
        embed(UIHostingController(rootView: ShareRootView(model: model)))

        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        loadTask = Task { await model.load(items: items) }
    }

    private func embed(_ host: UIViewController) {
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        host.didMove(toParent: self)
    }
}
