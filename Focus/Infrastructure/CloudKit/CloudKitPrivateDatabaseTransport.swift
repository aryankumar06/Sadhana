@preconcurrency import CloudKit
import FocusCore
import Foundation

/// Safe disabled transport for unit test hosts or environments lacking iCloud container entitlements.
actor DisabledCloudKitTransport: CloudKitTransport {
    private let accountState: CloudSyncAccountState

    init(accountState: CloudSyncAccountState = .couldNotDetermine) {
        self.accountState = accountState
    }

    func checkAccountState() async -> CloudSyncAccountState {
        accountState
    }

    func ensureZoneExists() async throws {}
    func fetchZoneChanges(since changeTokenData: Data?) async throws -> CloudSyncPullResult { CloudSyncPullResult() }
    func pushRecords(_ records: [CloudSyncRecordPayload]) async throws -> CloudSyncBatchResult { CloudSyncBatchResult() }
}

/// Real Apple CloudKit Private Database transport backed by the configured iCloud container
/// (default `iCloud.dev.sadhana.focus`) and custom zone `FocusPersonalZone`. Never runs inside extensions, widgets, or Watch targets.
actor CloudKitPrivateDatabaseTransport: CloudKitTransport {
    private let containerIdentifier: String
    private let zoneID: CKRecordZone.ID

    init(
        containerIdentifier: String = CloudSyncConstants.containerIdentifier,
        zoneName: String = CloudSyncConstants.zoneName
    ) {
        self.containerIdentifier = containerIdentifier
        self.zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
    }

    private var container: CKContainer {
        CKContainer(identifier: containerIdentifier)
    }

    private var database: CKDatabase {
        container.privateCloudDatabase
    }

    func checkAccountState() async -> CloudSyncAccountState {
        do {
            let status = try await container.accountStatus()
            switch status {
            case .available: return .available
            case .noAccount: return .noAccount
            case .restricted: return .restricted
            case .couldNotDetermine: return .couldNotDetermine
            case .temporarilyUnavailable: return .temporarilyUnavailable
            @unknown default: return .couldNotDetermine
            }
        } catch {
            return .couldNotDetermine
        }
    }

    func ensureZoneExists() async throws {
        let zone = CKRecordZone(zoneID: zoneID)
        do {
            _ = try await database.save(zone)
        } catch let ckError as CKError {
            throw mapError(ckError)
        }
    }

    func fetchZoneChanges(since changeTokenData: Data?) async throws -> CloudSyncPullResult {
        var token: CKServerChangeToken? = changeTokenData.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }

        var changedRecords: [CloudSyncRecordPayload] = []
        var deletedRecordNames: [String] = []
        var moreComing = true

        do {
            while moreComing {
                let result = try await database.recordZoneChanges(inZoneWith: zoneID, since: token)
                for (_, modResult) in result.modificationResultsByID {
                    if case let .success(modification) = modResult,
                       let mapped = Self.decodeCKRecord(modification.record) {
                        changedRecords.append(mapped)
                    }
                }
                for deletion in result.deletions {
                    deletedRecordNames.append(deletion.recordID.recordName)
                }
                token = result.changeToken
                moreComing = result.moreComing
            }
        } catch let ckError as CKError {
            throw mapError(ckError)
        }

        let nextTokenData = token.flatMap {
            try? NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true)
        }

        return CloudSyncPullResult(
            changedRecords: changedRecords,
            deletedRecordNames: deletedRecordNames,
            nextChangeTokenData: nextTokenData
        )
    }

    func pushRecords(_ records: [CloudSyncRecordPayload]) async throws -> CloudSyncBatchResult {
        let ckRecords = records.map { encodeCKRecord($0) }
        do {
            let (saveResults, _) = try await database.modifyRecords(
                saving: ckRecords,
                deleting: [],
                savePolicy: .ifServerRecordUnchanged,
                atomically: false
            )

            var savedPayloads: [CloudSyncRecordPayload] = []
            var conflicts: [CloudSyncConflictPair] = []
            var quotaExceeded = false
            var firstTransientError: CloudSyncTransportError?

            for (recordID, result) in saveResults {
                switch result {
                case let .success(savedCKRecord):
                    if let decoded = Self.decodeCKRecord(savedCKRecord) {
                        savedPayloads.append(decoded)
                    }
                case let .failure(error):
                    if let ckError = error as? CKError {
                        switch ckError.code {
                        case .quotaExceeded:
                            quotaExceeded = true
                        case .serverRecordChanged:
                            if let serverCK = ckError.serverRecord,
                               let serverPayload = Self.decodeCKRecord(serverCK) {
                                conflicts.append(
                                    CloudSyncConflictPair(
                                        localRecordName: recordID.recordName,
                                        serverRecord: serverPayload
                                    )
                                )
                            }
                        default:
                            if firstTransientError == nil {
                                firstTransientError = mapError(ckError)
                            }
                        }
                    } else if firstTransientError == nil {
                        firstTransientError = .unknown(error.localizedDescription)
                    }
                }
            }

            return CloudSyncBatchResult(
                savedRecords: savedPayloads,
                conflicts: conflicts,
                quotaExceeded: quotaExceeded,
                transientError: firstTransientError
            )
        } catch let ckError as CKError {
            throw mapError(ckError)
        }
    }

    // MARK: - CKRecord Serialization

    private func encodeCKRecord(_ payload: CloudSyncRecordPayload) -> CKRecord {
        let record: CKRecord
        if let archive = payload.systemFieldsArchive,
           let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: archive),
           let decoded = CKRecord(coder: unarchiver) {
            unarchiver.finishDecoding()
            record = decoded
        } else {
            let recordID = CKRecord.ID(recordName: payload.recordName, zoneID: zoneID)
            record = CKRecord(recordType: payload.entityType.recordTypeName, recordID: recordID)
        }

        record["idString"] = payload.id.uuidString as NSString
        record["schemaVersion"] = NSNumber(value: Int64(payload.schemaVersion))
        record["createdAt"] = payload.createdAt as NSDate
        record["updatedAt"] = payload.updatedAt as NSDate
        record["isDeleted"] = NSNumber(value: payload.isDeleted ? 1 : 0)
        record["deletedAt"] = payload.deletedAt as NSDate?
        record["originDeviceID"] = payload.originDeviceID as NSString

        for (key, value) in payload.fields {
            guard !CloudSyncMerger.forbiddenFieldKeysLowercased.contains(key.lowercased()) else { continue }
            switch value {
            case let .string(v), let .uuidString(v):
                record[key] = v as NSString
            case let .int64(v):
                record[key] = NSNumber(value: v)
            case let .double(v):
                record[key] = NSNumber(value: v)
            case let .bool(v):
                record[key] = NSNumber(value: v ? 1 : 0)
            case let .date(v):
                record[key] = v as NSDate
            case let .bytes(v):
                record[key] = v as NSData
            }
        }

        return record
    }

    private static func decodeCKRecord(_ record: CKRecord) -> CloudSyncRecordPayload? {
        guard let entityType = CloudSyncEntityType(rawValue: record.recordType) else {
            return nil
        }

        let id: UUID
        if let idString = record["idString"] as? String, let parsedID = UUID(uuidString: idString) {
            id = parsedID
        } else if let parsedFromName = CloudSyncEntityType.parseRecordName(record.recordID.recordName)?.id {
            id = parsedFromName
        } else {
            return nil
        }

        let schemaVersion = (record["schemaVersion"] as? NSNumber)?.intValue ?? 1
        let createdAt = (record["createdAt"] as? Date) ?? record.creationDate ?? Date()
        let updatedAt = (record["updatedAt"] as? Date) ?? record.modificationDate ?? createdAt
        let isDeleted = ((record["isDeleted"] as? NSNumber)?.intValue ?? 0) != 0
        let deletedAt = record["deletedAt"] as? Date
        let originDeviceID = (record["originDeviceID"] as? String) ?? ""

        let envelopeKeys: Set<String> = [
            "idString", "schemaVersion", "createdAt", "updatedAt", "isDeleted", "deletedAt", "originDeviceID",
        ]

        var fields: [String: CloudSyncValue] = [:]
        for key in record.allKeys() where !envelopeKeys.contains(key) {
            guard !CloudSyncMerger.forbiddenFieldKeysLowercased.contains(key.lowercased()),
                  let rawValue = record[key] else { continue }

            if let str = rawValue as? String {
                fields[key] = .string(str)
            } else if let date = rawValue as? Date {
                fields[key] = .date(date)
            } else if let data = rawValue as? Data {
                fields[key] = .bytes(data)
            } else if let number = rawValue as? NSNumber {
                if CFNumberIsFloatType(number) {
                    fields[key] = .double(number.doubleValue)
                } else {
                    fields[key] = .int64(number.int64Value)
                }
            }
        }

        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: archiver)
        archiver.finishEncoding()

        return CloudSyncRecordPayload(
            id: id,
            entityType: entityType,
            recordName: record.recordID.recordName,
            schemaVersion: schemaVersion,
            createdAt: createdAt,
            updatedAt: updatedAt,
            isDeleted: isDeleted,
            deletedAt: deletedAt,
            originDeviceID: originDeviceID,
            fields: fields,
            systemFieldsArchive: archiver.encodedData
        )
    }

    private func mapError(_ error: CKError) -> CloudSyncTransportError {
        switch error.code {
        case .notAuthenticated:
            return .notAuthenticated
        case .quotaExceeded:
            return .quotaExceeded
        case .networkUnavailable, .networkFailure:
            return .networkUnavailable
        case .requestRateLimited, .serviceUnavailable, .zoneBusy:
            return .rateLimited(retryAfterSeconds: error.retryAfterSeconds)
        case .zoneNotFound:
            return .zoneNotFound
        case .userDeletedZone:
            return .userDeletedZone
        case .changeTokenExpired:
            return .changeTokenExpired
        default:
            return .unknown(error.localizedDescription)
        }
    }
}
