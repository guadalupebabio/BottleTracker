import Foundation

/// The common list that both phones read and write. CloudKitList is the real one; the tests use a pretend one.
protocol CommonList {
    /// Saves changes and returns the ones that arrived.
    func send(_ changes: BottleLog.Changes) async throws -> BottleLog.Changes
    /// What changed since the bookmark. Without a bookmark, `added` is the complete list.
    func changes(since bookmark: Data?) async throws -> (changes: BottleLog.Changes, bookmark: Data)
}

enum CommonListError: Error {
    /// The bookmark is too old: read the complete list.
    case bookmarkExpired
    /// The list is gone, or its owner stopped sharing.
    case listMissing
}

struct Sync {
    let log: BottleLog
    let list: any CommonList

    private static let bookmarkKey = "bookmark"

    static func forgetBookmark(in log: BottleLog) {
        log.defaults.removeObject(forKey: bookmarkKey)
    }

    /// Sends what is waiting, then takes in what the other phone did.
    func run() async throws {
        let waiting = log.waiting
        if !waiting.isEmpty {
            log.markSent(try await list.send(waiting))
        }
        do {
            try await receive(since: log.defaults.data(forKey: Self.bookmarkKey))
        } catch CommonListError.bookmarkExpired {
            try await receive(since: nil)
        }
    }

    private func receive(since bookmark: Data?) async throws {
        let (changes, next) = try await list.changes(since: bookmark)
        if bookmark == nil {
            log.replace(with: changes)
        } else {
            log.receive(changes)
        }
        log.defaults.set(next, forKey: Self.bookmarkKey)
    }
}
