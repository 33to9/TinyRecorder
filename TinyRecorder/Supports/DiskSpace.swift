//
//  DiskSpace.swift
//  TinyRecorder
//

import Foundation

enum DiskSpace {
    static let startThreshold: Int64 = 2_000_000_000
    static let stopThreshold: Int64 = 500_000_000
    private static let pollInterval: TimeInterval = 5

    private static let lock = NSLock()
    private static var generation: UInt64 = 0
    private static var timer: Timer?

    /// Returns free bytes available for important writes on the volume containing `path`.
    /// Walks up to the nearest existing ancestor when the target file does not exist yet.
    static func availableBytes(at path: String) -> Int64? {
        var url = URL(fileURLWithPath: path)
        while !FileManager.default.fileExists(atPath: url.path) {
            let parent = url.deletingLastPathComponent()
            if parent.path == url.path { break }
            url = parent
        }
        guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]) else {
            return nil
        }
        if let important = values.volumeAvailableCapacityForImportantUsage {
            return important
        }
        if let capacity = values.volumeAvailableCapacity {
            return Int64(capacity)
        }
        return nil
    }

    /// Returns byte size of a regular file, or the total size of regular files inside a
    /// directory package (such as `.qma`).
    static func fileSize(at path: String) -> Int64? {
        let url = URL(fileURLWithPath: path)
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey]) else {
            return nil
        }
        if values.isDirectory == true {
            guard let enumerator = FileManager.default.enumerator(
                at: url,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) else { return nil }
            var total: Int64 = 0
            for case let fileURL as URL in enumerator {
                if let fileValues = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                   fileValues.isRegularFile == true,
                   let size = fileValues.fileSize {
                    total += Int64(size)
                }
            }
            return total
        }
        guard let size = values.fileSize else { return nil }
        return Int64(size)
    }

    static func formatted(_ bytes: Int64) -> String {
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func startMonitoring(_ path: String, onExhausted: @escaping (Int64) -> Void) {
        let token: UInt64 = {
            lock.lock(); defer { lock.unlock() }
            generation &+= 1
            return generation
        }()
        DispatchQueue.main.async {
            let current: UInt64 = {
                lock.lock(); defer { lock.unlock() }
                return generation
            }()
            guard current == token else { return }
            timer?.invalidate()
            let poll = Timer(timeInterval: pollInterval, repeats: true) { _ in
                guard let free = availableBytes(at: path), free < stopThreshold else { return }
                stopMonitoring()
                onExhausted(free)
            }
            poll.tolerance = 1
            RunLoop.main.add(poll, forMode: .common)
            timer = poll
        }
    }

    static func stopMonitoring() {
        lock.lock()
        generation &+= 1
        lock.unlock()
        let invalidate = {
            timer?.invalidate()
            timer = nil
        }
        if Thread.isMainThread {
            invalidate()
        } else {
            DispatchQueue.main.async(execute: invalidate)
        }
    }
}
