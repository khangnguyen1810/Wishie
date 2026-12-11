//
//  ShareViewModel.swift
//  WishieShare
//

import Foundation
import os
import UIKit
import UniformTypeIdentifiers

/// State of the "Add to Wishie" sheet. It never calls the API or reads tokens: it writes a
/// `PendingShareItem` into the App Group inbox and the app uploads it later.
@MainActor
final class ShareViewModel: ObservableObject {
    enum Phase: Equatable {
        case loading
        /// Blocks the whole sheet (no link, signed out, no lists); only Close is offered.
        case error(String)
        case ready
        case saved(String)
    }

    /// Link preview shown in the tile while the user picks a list.
    enum Preview: Equatable {
        case loading
        case loaded
        case unavailable
    }

    static let previewTimeout: Duration = .seconds(5)
    static let savedDisplayDuration: Duration = .seconds(1)
    static let lastWishlistIdKey = "share.lastWishlistId"
    /// Spec: inbox images are at most 600 px on the long side, JPEG 0.8.
    private nonisolated static let imageMaxPixel = 600
    private nonisolated static let imageQuality = 0.8

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var preview: Preview = .loading
    @Published private(set) var options: [ShareListOption] = []
    @Published private(set) var host = ""
    /// Inline error after a failed Add (inbox full, disk); the sheet stays open.
    @Published private(set) var addError: String?
    @Published private(set) var isSaving = false
    @Published private(set) var hasFinished = false
    @Published var selectedListId: String?
    /// The one downsampled preview image; the full-size LinkPresentation image is dropped right away.
    @Published var previewImage: UIImage?
    @Published var name = "" {
        didSet {
            if !isApplyingPreview { isNameEdited = true }
        }
    }

    private let inbox: (any ShareInboxStoring)?
    private let snapshotReader: WidgetSnapshotReader?
    private let defaults: UserDefaults?
    private let now: () -> Date
    private let onDone: @MainActor () -> Void
    private let onCancel: @MainActor () -> Void

    private var url: URL?
    private var accountUserId: String?
    private var imageJPEG: Data?
    private var isNameEdited = false
    private var isApplyingPreview = false
    private var previewTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?

    private let logger = Logger(subsystem: "com.khangnguyen.Wishie.WishieShare", category: "ShareSheet")

    init(
        inbox: (any ShareInboxStoring)? = ShareInboxStore.appGroupRoot().map(ShareInboxStore.init(root:)),
        snapshotReader: WidgetSnapshotReader? = WidgetStorage.rootDirectory().map(WidgetSnapshotReader.init(root:)),
        defaults: UserDefaults? = UserDefaults(suiteName: WidgetStorage.appGroupId),
        now: @escaping () -> Date = Date.init,
        onDone: @escaping @MainActor () -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) {
        self.inbox = inbox
        self.snapshotReader = snapshotReader
        self.defaults = defaults
        self.now = now
        self.onDone = onDone
        self.onCancel = onCancel
    }

    var selectedOption: ShareListOption? {
        options.first { $0.id == selectedListId }
    }

    var canAdd: Bool {
        phase == .ready && selectedOption != nil && !isSaving && !hasFinished
    }

    /// Cancel is gone once a write has started: the item may already be in the inbox, so the
    /// extension must end with `completeRequest`, never `cancelRequest`.
    var canCancel: Bool {
        guard !hasFinished, !isSaving else { return false }
        if case .saved = phase { return false }
        return true
    }

    // MARK: - Load

    func load(items: [NSExtensionItem]) async {
        let providers = items.flatMap { $0.attachments ?? [] }
        let attachedURLs = await Self.attachedURLs(in: providers)
        // Item texts go last: the post body attachments are what the app meant to share.
        let itemTexts = items.flatMap { [$0.attributedContentText?.string, $0.attributedTitle?.string] }.compactMap { $0 }
        let sharedTexts = await Self.sharedTexts(in: providers) + itemTexts
        // The sheet may have been dismissed while the providers loaded.
        guard !Task.isCancelled, !hasFinished else { return }

        guard let url = ShareSheetRules.link(attachedURLs: attachedURLs, sharedTexts: sharedTexts) else {
            phase = .error(ShareSheetCopy.noLink)
            return
        }

        // Read once: the same account gates the list state and owns the pending item.
        let accountUserId = snapshotReader?.accountUserId()
        let state = ShareListState.make(
            snapshot: snapshotReader?.snapshot(),
            accountUserId: accountUserId,
            lastUsedId: defaults?.string(forKey: Self.lastWishlistIdKey),
            now: now(),
            calendar: .current
        )
        guard case let .ready(options, preselectedId) = state else {
            phase = .error(ShareSheetRules.blockingMessage(for: state) ?? ShareSheetCopy.signedOut)
            return
        }

        self.url = url
        self.accountUserId = accountUserId
        self.options = options
        self.selectedListId = preselectedId
        self.host = ShareSheetRules.hostLabel(for: url)
        phase = .ready
        startPreview(for: url)
    }

    /// Races LinkPresentation against `previewTimeout`. The timeout settles the UI on its own, so a
    /// provider that ignores cancellation can't keep the shimmer going past 5 s.
    private func startPreview(for url: URL) {
        preview = .loading
        previewTask = Task { [weak self] in
            let metadata = try? await LinkPresentationMetadataExtractor().extract(from: url)
            guard !Task.isCancelled, let self, self.preview == .loading else { return }
            await self.applyPreview(metadata)
        }
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.previewTimeout)
            guard !Task.isCancelled, let self, self.preview == .loading else { return }
            self.logger.info("Link preview timed out")
            self.previewTask?.cancel()
            self.preview = .unavailable
        }
    }

    private func applyPreview(_ metadata: ProductMetadata?) async {
        guard let metadata else {
            timeoutTask?.cancel()
            preview = .unavailable
            return
        }
        isApplyingPreview = true
        name = ShareSheetRules.nameAfterPreview(current: name, isEdited: isNameEdited, previewTitle: metadata.title)
        isApplyingPreview = false

        if let image = metadata.localImage {
            let jpeg = await Self.downsampledJPEG(from: image)
            guard !Task.isCancelled, preview == .loading else { return }
            imageJPEG = jpeg
            previewImage = jpeg.flatMap(UIImage.init(data:))
        }
        timeoutTask?.cancel()
        preview = .loaded
    }

    // MARK: - Actions

    /// Writes the pending item. Returns `true` once it is in the inbox; the sheet closes after a short pause.
    @discardableResult
    func add() async -> Bool {
        guard canAdd, let list = selectedOption, let url, let accountUserId else { return false }
        guard let inbox else {
            addError = ShareSheetRules.message(for: .unavailable)
            return false
        }

        isSaving = true
        addError = nil
        let item = ShareSheetRules.pendingItem(
            id: UUID(), userId: accountUserId, list: list, url: url, name: name, createdAt: now()
        )
        do {
            try await inbox.add(item, imageJPEG: imageJPEG)
        } catch {
            logger.error("Share inbox write failed: \(String(describing: error), privacy: .public)")
            addError = ShareSheetRules.message(for: error)
            isSaving = false
            return false
        }

        defaults?.set(list.id, forKey: Self.lastWishlistIdKey)
        previewTask?.cancel()
        timeoutTask?.cancel()
        phase = .saved(ShareSheetCopy.saved(listName: list.name))
        try? await Task.sleep(for: Self.savedDisplayDuration)
        finish(with: onDone)
        return true
    }

    /// No-op while saving, after saving and after the sheet has finished.
    func cancel() {
        guard canCancel else { return }
        finish(with: onCancel)
    }

    /// Exactly one of `onDone` / `onCancel` runs, exactly once: the extension context rejects a second finish.
    private func finish(with completion: @MainActor () -> Void) {
        guard !hasFinished else { return }
        hasFinished = true
        previewTask?.cancel()
        timeoutTask?.cancel()
        completion()
    }

    // MARK: - Item providers

    /// Every URL attachment, web or not: `ShareSheetRules.link` picks the web one, and searches the
    /// others' text (Shopee shares its whole message as a URL).
    private static func attachedURLs(in providers: [NSItemProvider]) async -> [URL] {
        var urls: [URL] = []
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await loadObject(URL.self, from: provider) { urls.append(url) }
        }
        return urls
    }

    /// Text from any `public.text` attachment, not just plain text: activation accepts all of them.
    private static func sharedTexts(in providers: [NSItemProvider]) async -> [String] {
        var texts: [String] = []
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
            if provider.canLoadObject(ofClass: String.self), let text = try? await loadObject(String.self, from: provider) {
                texts.append(text)
            } else if let text = await loadTextItem(from: provider) {
                texts.append(text)
            }
        }
        return texts
    }

    /// Fallback for text types `String` can't read directly (e.g. plain `public.text` registered as data).
    private static func loadTextItem(from provider: NSItemProvider) async -> String? {
        guard let typeId = provider.registeredTypeIdentifiers.first(where: {
            UTType($0)?.conforms(to: .text) == true
        }) else { return nil }
        return await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: typeId, options: nil) { item, _ in
                let text: String? = switch item {
                case let string as String: string
                case let attributed as NSAttributedString: attributed.string
                case let data as Data: String(data: data, encoding: .utf8)
                default: nil
                }
                continuation.resume(returning: text)
            }
        }
    }

    /// Bridges `loadObject(ofClass:)`; its completion handler is called exactly once.
    private static func loadObject<T: _ObjectiveCBridgeable & Sendable>(
        _ type: T.Type,
        from provider: NSItemProvider
    ) async throws -> T? where T._ObjectiveCType: NSItemProviderReading {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { object, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: object)
                }
            }
        }
    }

    // MARK: - Image

    /// Off the main actor: encoding a full-size LinkPresentation image is the heaviest step of the sheet.
    @concurrent
    private static func downsampledJPEG(from image: UIImage) async -> Data? {
        guard let data = image.jpegData(compressionQuality: 1) else { return nil }
        return ImageDownsampler.jpeg(from: data, maxPixel: imageMaxPixel, quality: imageQuality)
    }
}

#if DEBUG
extension ShareViewModel {
    /// A ready sheet with sample lists, for `#Preview` only.
    static func preview(phase: Phase = .ready, preview: Preview = .unavailable) -> ShareViewModel {
        let model = ShareViewModel(inbox: nil, snapshotReader: nil, defaults: nil, onDone: {}, onCancel: {})
        model.options = [
            ShareListOption(id: "w1", name: "Birthday Bash", theme: "gold", daysLeftText: "12d"),
            ShareListOption(id: "w2", name: "Tết 2027", theme: "mint", daysLeftText: "53d"),
            ShareListOption(id: "w3", name: "Wedding", theme: "coral", daysLeftText: "180d"),
        ]
        model.selectedListId = "w1"
        model.host = "shopee.vn"
        model.isApplyingPreview = true
        model.name = "Nike Air Max 90 – Trắng"
        model.isApplyingPreview = false
        model.phase = phase
        model.preview = preview
        return model
    }
}
#endif
