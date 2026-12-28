import CloudKit
import Foundation

/// The common list in iCloud: the bottles, the second screen's entries and the two names. It lives in the private iCloud of the parent who makes the link;
/// whoever opens the link reaches it there. Nobody else can read it.
struct CloudKitList: CommonList {
    let log: BottleLog
    let container: CKContainer

    private static let zoneName = "Bottles"
    private static let recordType = "Bottle"
    /// One record holds the baby's name, and one the second screen's name.
    private static let babyName = "baby"
    private static let alsoName = "also"
    private static let ownerKey = "listOwner"
    private static let zoneReadyKey = "zoneReady"
    private static let subscribedKey = "subscribed"
    private static let missingKey = "timesMissing"

    /// nil when sharing is switched off in Config/Settings.xcconfig.
    init?(log: BottleLog = .shared) {
        guard let name = Bundle.main.object(forInfoDictionaryKey: "CloudContainer") as? String,
              Bundle.main.object(forInfoDictionaryKey: "SharingMode") as? String == "Shared" else { return nil }
        self.log = log
        container = CKContainer(identifier: name)
    }

    // MARK: Where the list is

    /// The other parent's iCloud name after opening their link. nil while this phone's own iCloud holds the list.
    private var otherOwner: String? { log.defaults.string(forKey: Self.ownerKey) }
    var isOwner: Bool { otherOwner == nil }

    private var database: CKDatabase { isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase }
    private var zoneID: CKRecordZone.ID {
        CKRecordZone.ID(zoneName: Self.zoneName, ownerName: otherOwner ?? CKCurrentUserDefaultName)
    }

    private func prepare() async throws {
        if isOwner, !log.defaults.bool(forKey: Self.zoneReadyKey) {
            _ = try await database.save(CKRecordZone(zoneID: zoneID))
            log.defaults.set(true, forKey: Self.zoneReadyKey)
        }
        if !log.defaults.bool(forKey: Self.subscribedKey) {
            // iCloud then wakes the app quietly when the other phone logs a bottle.
            let subscription = CKDatabaseSubscription(subscriptionID: isOwner ? "own-list" : "shared-list")
            let info = CKSubscription.NotificationInfo()
            info.shouldSendContentAvailable = true
            subscription.notificationInfo = info
            if (try? await database.save(subscription)) != nil {
                log.defaults.set(true, forKey: Self.subscribedKey)
            }
        }
    }

    // MARK: CommonList

    func send(_ changes: BottleLog.Changes) async throws -> BottleLog.Changes {
        try await translatingErrors {
            try await prepare()
            var sent = BottleLog.Changes()
            // iCloud takes at most 400 changes at once.
            var records = changes.added.sorted { $0.key < $1.key }.map { item in
                let record = CKRecord(recordType: Self.recordType, recordID: recordID(item.key))
                record["at"] = BottleLog.date(item.key)
                record["ml"] = item.value
                return record
            }
            if let name = changes.babyName {
                let record = CKRecord(recordType: "Baby", recordID: babyID)
                record["name"] = name
                records.append(record)
            }
            // The second screen: its entries, and its name. An empty name means it is switched off.
            for (minute, name) in changes.extras.sorted(by: { $0.key < $1.key }) {
                let record = CKRecord(recordType: "Extra", recordID: extraID(minute))
                record["at"] = BottleLog.date(minute)
                record["name"] = name
                records.append(record)
            }
            if let name = changes.also {
                let record = CKRecord(recordType: "Also", recordID: alsoID)
                record["name"] = name
                records.append(record)
            }
            for group in records.inGroups(of: 200) {
                let result = try await database.modifyRecords(saving: group, deleting: [],
                                                              savePolicy: .allKeys, atomically: false)
                for (id, outcome) in result.saveResults {
                    switch outcome {
                    case .success:
                        if id.recordName == Self.babyName { sent.babyName = changes.babyName }
                        if id.recordName == Self.alsoName { sent.also = changes.also }
                        if let minute = Self.minute(id) { sent.added[minute] = changes.added[minute] }
                        if let minute = Self.extraMinute(id) { sent.extras[minute] = changes.extras[minute] }
                    case .failure(let error):
                        if Self.isMissing(error) { throw CommonListError.listMissing }
                    }
                }
            }
            let gone = changes.removed.sorted().map(recordID) + changes.extrasRemoved.sorted().map(extraID)
            for group in gone.inGroups(of: 200) {
                let result = try await database.modifyRecords(saving: [], deleting: group,
                                                              savePolicy: .allKeys, atomically: false)
                for (id, outcome) in result.deleteResults {
                    var isGone = true
                    if case .failure(let error) = outcome {
                        if Self.isMissing(error) { throw CommonListError.listMissing }
                        // Already deleted by the other phone.
                        isGone = (error as? CKError)?.code == .unknownItem
                    }
                    guard isGone else { continue }
                    if let minute = Self.minute(id) { sent.removed.insert(minute) }
                    if let minute = Self.extraMinute(id) { sent.extrasRemoved.insert(minute) }
                }
            }
            return sent
        }
    }

    func changes(since bookmark: Data?) async throws -> (changes: BottleLog.Changes, bookmark: Data) {
        try await translatingErrors {
            try await prepare()
            var token = try bookmark.flatMap {
                try NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
            }
            var changes = BottleLog.Changes()
            var more = true
            while more {
                let page = try await database.recordZoneChanges(inZoneWith: zoneID, since: token)
                for (id, result) in page.modificationResultsByID {
                    guard case .success(let modification) = result else { continue }
                    if id.recordName == Self.babyName { changes.babyName = modification.record["name"] as? String }
                    if id.recordName == Self.alsoName { changes.also = modification.record["name"] as? String ?? "" }
                    if let minute = Self.extraMinute(id) {
                        changes.extras[minute] = modification.record["name"] as? String ?? ""
                        changes.extrasRemoved.remove(minute)
                    }
                    guard let minute = Self.minute(id) else { continue }
                    changes.added[minute] = modification.record["ml"] as? Int ?? 120
                    changes.removed.remove(minute)
                }
                for deletion in page.deletions {
                    if let minute = Self.extraMinute(deletion.recordID) {
                        changes.extrasRemoved.insert(minute)
                        changes.extras[minute] = nil
                    }
                    guard let minute = Self.minute(deletion.recordID) else { continue }
                    changes.removed.insert(minute)
                    changes.added[minute] = nil
                }
                token = page.changeToken
                more = page.moreComing
            }
            guard let token else { throw CommonListError.bookmarkExpired }
            return (changes, try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true))
        }
    }

    // MARK: Sharing

    /// Who has the list, for the settings screen.
    enum Sharing: Equatable {
        case onlyMe
        /// A link was made, and nobody has opened it yet.
        case waiting
        /// The names iCloud gives. A name can be missing.
        case shared(with: [String])
        /// This phone joined someone else's list.
        case joined(owner: String?)
    }

    private var shareID: CKRecord.ID { CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID) }

    private func currentShare() async throws -> CKShare? {
        do {
            return try await database.record(for: shareID) as? CKShare
        } catch let error as CKError where error.code == .unknownItem || Self.isMissing(error) {
            return nil
        }
    }

    func sharing() async throws -> Sharing {
        guard let share = try await currentShare() else { return .onlyMe }
        if !isOwner { return .joined(owner: Self.name(of: share.owner)) }
        let people = share.participants.filter { $0.role != .owner && $0.acceptanceStatus == .accepted }
        return people.isEmpty ? .waiting : .shared(with: people.map { Self.name(of: $0) ?? "Someone" })
    }

    /// The link to send. Whoever opens it, with the app installed, joins the list.
    func makeLink() async throws -> URL {
        try await prepare()
        if let url = try await currentShare()?.url { return url }
        let share = CKShare(recordZoneID: zoneID)
        share[CKShare.SystemFieldKey.title] = "Bottles"
        share.publicPermission = .readWrite
        let result = try await database.modifyRecords(saving: [share], deleting: [])
        guard case .success(let saved as CKShare)? = result.saveResults[share.recordID], let url = saved.url else {
            throw CommonListError.listMissing
        }
        return url
    }

    /// The owner stops sharing with everyone, or someone who joined leaves. Both phones keep the bottles they have.
    func stopSharing() async throws {
        _ = try await database.deleteRecord(withID: shareID)
        if !isOwner { useOwnList() }
    }

    private static func name(of person: CKShare.Participant) -> String? {
        guard let parts = person.userIdentity.nameComponents else { return nil }
        let name = PersonNameComponentsFormatter.localizedString(from: parts, style: .short, options: [])
        return name.isEmpty ? nil : name
    }

    /// Called on the invited phone. Bottles already on it are added to the common list.
    func join(_ invitation: CKShare.Metadata) async throws {
        _ = try await container.accept(invitation)
        let owner = invitation.share.recordID.zoneID.ownerName
        guard owner != CKCurrentUserDefaultName else { return }
        useList(ownedBy: owner)
    }

    /// iCloud says the list is gone. For this phone's own list, make it again. For the other parent's list,
    /// be sure first: iCloud can say this for a moment right after joining.
    func recoverFromMissingList() -> Bool {
        let times = log.defaults.integer(forKey: Self.missingKey) + 1
        guard isOwner || times >= 5 else {
            log.defaults.set(times, forKey: Self.missingKey)
            return false
        }
        useOwnList()
        return true
    }

    func listWasFound() { log.defaults.removeObject(forKey: Self.missingKey) }

    /// Starts again with a list in this phone's own iCloud, keeping every bottle.
    private func useOwnList() { useList(ownedBy: nil) }

    private func useList(ownedBy owner: String?) {
        log.defaults.set(owner, forKey: Self.ownerKey)
        log.defaults.set(false, forKey: Self.zoneReadyKey)
        log.defaults.set(false, forKey: Self.subscribedKey)
        listWasFound()
        Sync.forgetBookmark(in: log)
        log.sendEverythingAgain(withName: owner == nil)
    }

    // MARK: Names and errors

    /// The minute is the record's name, so the same bottle logged on both phones is one record.
    private func recordID(_ minute: Int) -> CKRecord.ID {
        CKRecord.ID(recordName: "bottle-\(minute)", zoneID: zoneID)
    }

    private func extraID(_ minute: Int) -> CKRecord.ID {
        CKRecord.ID(recordName: "extra-\(minute)", zoneID: zoneID)
    }

    private var babyID: CKRecord.ID { CKRecord.ID(recordName: Self.babyName, zoneID: zoneID) }
    private var alsoID: CKRecord.ID { CKRecord.ID(recordName: Self.alsoName, zoneID: zoneID) }

    private static func minute(_ id: CKRecord.ID) -> Int? { number(in: id, after: "bottle-") }
    private static func extraMinute(_ id: CKRecord.ID) -> Int? { number(in: id, after: "extra-") }

    private static func number(in id: CKRecord.ID, after prefix: String) -> Int? {
        guard id.recordName.hasPrefix(prefix) else { return nil }
        return Int(id.recordName.dropFirst(prefix.count))
    }

    private static func isMissing(_ error: Error) -> Bool {
        guard let code = (error as? CKError)?.code else { return false }
        return code == .zoneNotFound || code == .userDeletedZone
    }

    private func translatingErrors<T>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch let error as CKError {
            if error.code == .changeTokenExpired { throw CommonListError.bookmarkExpired }
            if Self.isMissing(error) { throw CommonListError.listMissing }
            throw error
        }
    }
}

extension Array {
    func inGroups(of size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}

/// One place to start a sync from: the app, the widget, or a quiet wake-up from iCloud.
enum CloudSync {
    private static let lastKey = "lastSync"

    static var isOn: Bool { CloudKitList() != nil }

    /// Never throws: whatever could not be sent stays waiting and goes out next time.
    static func run() async {
        guard let list = CloudKitList() else { return }
        do {
            try await Sync(log: list.log, list: list).run()
            list.listWasFound()
            list.log.defaults.set(Date.now.timeIntervalSince1970, forKey: lastKey)
        } catch CommonListError.listMissing {
            guard list.recoverFromMissingList() else { return }
            try? await Sync(log: list.log, list: list).run()
        } catch {
            // No connection, or not signed in to iCloud.
        }
    }

    /// For the widget, which has to answer quickly.
    static func run(atMost seconds: Double) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await run() }
            group.addTask { try? await Task.sleep(for: .seconds(seconds)) }
            _ = await group.next()
            group.cancelAll()
        }
    }

    static func ranRecently(within seconds: Double) -> Bool {
        let last = BottleLog.shared.defaults.double(forKey: lastKey)
        return Date.now.timeIntervalSince1970 - last < seconds
    }
}
