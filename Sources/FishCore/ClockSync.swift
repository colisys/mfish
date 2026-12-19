import Foundation

public enum ClockSync {
    private struct Entry: Codable, Equatable {
        let version: Double
        let deleted: Bool
        let day: ClockDay?

        func wins(over other: Entry) -> Bool {
            if version != other.version { return version > other.version }
            if deleted != other.deleted { return deleted }
            if day?.end != other.day?.end {
                return (day?.end ?? .distantPast) > (other.day?.end ?? .distantPast)
            }
            return (day?.start ?? .distantFuture) < (other.day?.start ?? .distantFuture)
        }
    }

    public static func exchange(_ records: FishRecords, in directory: URL, device: UUID) throws -> FishRecords {
        let fm = FileManager.default
        let own = directory.appendingPathComponent("clocks-\(device.uuidString).json")
        var entries = (records.clockVersions ?? [:]).mapValues { Entry(version: $0, deleted: true, day: nil) }
        for (key, day) in records.clockIns {
            entries[key] = Entry(version: records.clockVersions?[key] ?? 0, deleted: false, day: day)
        }
        var previous: [String: Entry]?
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for file in files {
            let name = file.lastPathComponent
            if name.hasPrefix(".clocks-"), name.hasSuffix(".json.icloud") {
                try fm.startDownloadingUbiquitousItem(at: file)
                throw CocoaError(.fileReadUnknown)
            }
            guard name.hasPrefix("clocks-"), file.pathExtension == "json" else { continue }
            let status = try file.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
            if status.ubiquitousItemDownloadingStatus == .notDownloaded {
                try fm.startDownloadingUbiquitousItem(at: file)
                throw CocoaError(.fileReadUnknown)
            }
            let remote = try JSONDecoder().decode([String: Entry].self, from: Data(contentsOf: file))
            if name == own.lastPathComponent { previous = remote }
            entries.merge(remote) { $1.wins(over: $0) ? $1 : $0 }
        }
        for (key, entry) in entries {
            guard HolidayCalendar.parseDay(key, calendar: .current) != nil, entry.version >= 0,
                  entry.deleted ? entry.day == nil : entry.day?.isValid == true else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        if previous != entries && !entries.isEmpty {
            try JSONEncoder().encode(entries).write(to: own, options: .atomic)
        }
        var result = records
        result.clockIns = entries.compactMapValues(\.day)
        let versions = entries.mapValues(\.version).filter { $0.value > 0 }
        result.clockVersions = versions.isEmpty ? nil : versions
        return result
    }
}
