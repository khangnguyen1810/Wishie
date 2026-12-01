//
//  AsyncGate.swift
//  WishieTests
//

import Foundation
import os

/// Holds a mocked async call until the test opens it, so a test can look at "request in flight"
/// state without guessing how long to sleep.
///
/// A cancelled waiter is released with `CancellationError`, the same way Alamofire fails a
/// cancelled request.
final class AsyncGate: Sendable {
    private struct State {
        var isOpen = false
        var waiters: [UUID: CheckedContinuation<Void, Error>] = [:]
        var enteredCount = 0
        var entryWatchers: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    /// Suspends until `open()` is called or the calling task is cancelled.
    func wait() async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let (resumeNow, watchersToResume) = state.withLock { state -> (Result<Void, Error>?, [CheckedContinuation<Void, Never>]) in
                    state.enteredCount += 1
                    let ready = state.entryWatchers.filter { $0.count <= state.enteredCount }.map(\.continuation)
                    state.entryWatchers.removeAll { $0.count <= state.enteredCount }
                    if state.isOpen { return (.success(()), ready) }
                    // The cancellation handler may have run before we registered: check here too.
                    if Task.isCancelled { return (.failure(CancellationError()), ready) }
                    state.waiters[id] = continuation
                    return (nil, ready)
                }
                watchersToResume.forEach { $0.resume() }
                if let resumeNow { continuation.resume(with: resumeNow) }
            }
        } onCancel: {
            let continuation = state.withLock { $0.waiters.removeValue(forKey: id) }
            continuation?.resume(throwing: CancellationError())
        }
    }

    /// Releases every current waiter and lets later ones through without waiting.
    func open() {
        let waiters = state.withLock { state -> [CheckedContinuation<Void, Error>] in
            state.isOpen = true
            defer { state.waiters.removeAll() }
            return Array(state.waiters.values)
        }
        waiters.forEach { $0.resume() }
    }

    /// Returns once `count` calls have reached `wait()` in total.
    func waitUntilEntered(count: Int = 1) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let isAlreadyEntered = state.withLock { state -> Bool in
                if state.enteredCount >= count { return true }
                state.entryWatchers.append((count, continuation))
                return false
            }
            if isAlreadyEntered { continuation.resume() }
        }
    }
}
