import Foundation
import MistCore
import os

/// Result returned from an iCloud Drive backup sync operation.
public struct CloudSyncOutcome: Sendable, Equatable {
    public let downloadedBackupData: Data?
    public let uploadedBytes: Int
    public let syncedAt: Date
    public let statusMessage: String

    public init(
        downloadedBackupData: Data?,
        uploadedBytes: Int,
        syncedAt: Date = Date(),
        statusMessage: String
    ) {
        self.downloadedBackupData = downloadedBackupData
        self.uploadedBytes = uploadedBytes
        self.syncedAt = syncedAt
        self.statusMessage = statusMessage
    }
}

/// Safe iCloud Drive & Key-Value Store synchronization manager.
/// Gracefully reports unavailable iCloud containers (e.g. simulator or unsigned capability) without crashing.
@MainActor
public final class CloudSyncManager: ObservableObject {
    private static let enabledDefaultsKey = "mist_of_eras.icloud_sync_enabled"
    private static let lastSyncDateDefaultsKey = "mist_of_eras.icloud_last_sync_at"
    private static let kvsExplorerNameKey = "mist_of_eras.kvs.explorer_name"
    private static let kvsThemePresetKey = "mist_of_eras.kvs.theme_preset"
    private static let cloudBackupFileName = "MistOfEras_CloudSync.json"

    private nonisolated static let logger = Logger(subsystem: "com.mistoferas.app", category: "CloudSyncManager")

    @Published public var isCloudSyncEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isCloudSyncEnabled, forKey: Self.enabledDefaultsKey)
            refreshAvailability()
        }
    }

    @Published public private(set) var isCloudContainerAvailable: Bool = false
    @Published public private(set) var isSyncing: Bool = false
    @Published public private(set) var lastSyncedAt: Date?
    @Published public private(set) var statusMessage: String = "尚未檢查 iCloud 狀態"

    public init() {
        self.isCloudSyncEnabled = UserDefaults.standard.object(forKey: Self.enabledDefaultsKey) as? Bool ?? false
        if let epoch = UserDefaults.standard.object(forKey: Self.lastSyncDateDefaultsKey) as? Double {
            self.lastSyncedAt = Date(timeIntervalSince1970: epoch)
        }
        refreshAvailability()
    }

    /// Probes iCloud ubiquity container availability off-main without blocking UI.
    public func refreshAvailability() {
        Task.detached(priority: .utility) { [weak self] in
            let containerURL = FileManager.default.url(forUbiquityContainerIdentifier: nil)
            let available = containerURL != nil
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isCloudContainerAvailable = available
                if !available {
                    self.statusMessage = "尚未偵測到 iCloud 容器（請於 Xcode 開啟 iCloud Capability 並登入帳號）"
                } else if self.isCloudSyncEnabled {
                    self.statusMessage = self.lastSyncedAt != nil ? "iCloud 同步就緒" : "已連線 iCloud，可點擊立即同步"
                } else {
                    self.statusMessage = "已偵測到 iCloud 容器（同步目前關閉）"
                }
            }
        }
    }

    /// Syncs explorer name and theme preset via `NSUbiquitousKeyValueStore` when available.
    public func syncPreferences(explorerName: String, themePresetRawValue: String) -> (explorerName: String?, themePresetRawValue: String?) {
        guard isCloudSyncEnabled, isCloudContainerAvailable else {
            return (nil, nil)
        }
        let store = NSUbiquitousKeyValueStore.default
        store.synchronize()

        let remoteName = store.string(forKey: Self.kvsExplorerNameKey)
        let remoteTheme = store.string(forKey: Self.kvsThemePresetKey)

        if !explorerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.set(explorerName, forKey: Self.kvsExplorerNameKey)
        }
        store.set(themePresetRawValue, forKey: Self.kvsThemePresetKey)
        store.synchronize()

        return (remoteName, remoteTheme)
    }

    /// Reads any existing iCloud Drive backup file for `.mergeSafely`, then writes the merged archive back to iCloud Drive.
    public func syncBackup(
        prepareMergedBackupData: @escaping @MainActor (Data?) throws -> Data
    ) async -> CloudSyncOutcome {
        guard !isSyncing else {
            return CloudSyncOutcome(downloadedBackupData: nil, uploadedBytes: 0, statusMessage: "同步正在進行中…")
        }

        isSyncing = true
        defer { isSyncing = false }

        let fileName = Self.cloudBackupFileName
        let containerReadResult: (url: URL?, existingData: Data?, errorMessage: String?) = await Task.detached(priority: .utility) {
            guard let containerRoot = FileManager.default.url(forUbiquityContainerIdentifier: nil) else {
                return (nil, nil, "尚未偵測到 iCloud 容器（請於 Xcode 開啟 iCloud Capability 並登入帳號）")
            }
            let docsDir = containerRoot.appendingPathComponent("Documents", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
                let fileURL = docsDir.appendingPathComponent(fileName, isDirectory: false)
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    let existing = try Data(contentsOf: fileURL)
                    return (fileURL, existing, nil)
                }
                return (fileURL, nil, nil)
            } catch {
                Self.logger.error("iCloud container read failed: \(error.localizedDescription, privacy: .public)")
                return (nil, nil, "讀取 iCloud 同步檔案失敗：\(error.localizedDescription)")
            }
        }.value

        guard let targetFileURL = containerReadResult.url else {
            isCloudContainerAvailable = false
            let msg = containerReadResult.errorMessage ?? "尚未偵測到 iCloud 容器（請於 Xcode 開啟 iCloud Capability 並登入帳號）"
            statusMessage = msg
            return CloudSyncOutcome(downloadedBackupData: nil, uploadedBytes: 0, statusMessage: msg)
        }

        isCloudContainerAvailable = true

        let payloadToUpload: Data
        do {
            payloadToUpload = try prepareMergedBackupData(containerReadResult.existingData)
        } catch {
            let msg = "合併本機與 iCloud 紀錄失敗：\(error.localizedDescription)"
            statusMessage = msg
            return CloudSyncOutcome(downloadedBackupData: containerReadResult.existingData, uploadedBytes: 0, statusMessage: msg)
        }

        let writeError: String? = await Task.detached(priority: .utility) {
            do {
                try payloadToUpload.write(to: targetFileURL, options: [.atomic])
                return nil
            } catch {
                Self.logger.error("iCloud container write failed: \(error.localizedDescription, privacy: .public)")
                return "寫入 iCloud 同步檔案失敗：\(error.localizedDescription)"
            }
        }.value

        if let writeError {
            statusMessage = writeError
            return CloudSyncOutcome(downloadedBackupData: containerReadResult.existingData, uploadedBytes: 0, statusMessage: writeError)
        }

        let now = Date()
        lastSyncedAt = now
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastSyncDateDefaultsKey)
        let msg = containerReadResult.existingData != nil
            ? "已完成 iCloud 雙向合併同步（\(payloadToUpload.count) bytes）"
            : "已上傳本機探索與旅程備份至 iCloud（\(payloadToUpload.count) bytes）"
        statusMessage = msg
        return CloudSyncOutcome(
            downloadedBackupData: containerReadResult.existingData,
            uploadedBytes: payloadToUpload.count,
            syncedAt: now,
            statusMessage: msg
        )
    }
}
