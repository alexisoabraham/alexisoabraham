import Foundation

/// A physical disk device reported by `diskutil`.
struct DiskDevice: Identifiable, Hashable {
    let id: String          // e.g. "disk4"
    let bsdName: String     // e.g. "/dev/disk4"
    let mediaName: String   // e.g. "Samsung T7 Shield"
    let size: Int64         // bytes
    let isExternal: Bool
    let isNVMe: Bool
    let protocolName: String

    var displayName: String {
        mediaName.isEmpty ? bsdName : mediaName
    }

    var sizeString: String {
        let fmt = ByteCountFormatter()
        fmt.countStyle = .file
        return fmt.string(fromByteCount: size)
    }
}

/// Parsed NVMe SMART data from `smartctl -a -j`.
struct NVMeHealth: Equatable {
    var modelName: String
    var serialNumber: String
    var firmware: String
    var capacityBytes: Int64
    var passedSelfAssessment: Bool
    var temperatureC: Int
    var availableSparePercent: Int
    var availableSpareThresholdPercent: Int
    var percentageUsed: Int                 // endurance: 0 = new, 100 = end-of-life
    var dataUnitsReadBytes: Int64
    var dataUnitsWrittenBytes: Int64
    var powerCycles: Int
    var powerOnHours: Int
    var unsafeShutdowns: Int
    var mediaErrors: Int
    var errorLogEntries: Int
    var warningTemperatureTimeMinutes: Int
    var criticalTemperatureTimeMinutes: Int
    var criticalWarning: Int                // bitfield, 0 = no warning

    /// Human-readable decoding of the critical warning bitfield.
    var criticalWarnings: [String] {
        var out: [String] = []
        if criticalWarning & 0x01 != 0 { out.append("Available spare below threshold") }
        if criticalWarning & 0x02 != 0 { out.append("Temperature above/below threshold") }
        if criticalWarning & 0x04 != 0 { out.append("NVM subsystem reliability degraded") }
        if criticalWarning & 0x08 != 0 { out.append("Media placed in read-only mode") }
        if criticalWarning & 0x10 != 0 { out.append("Volatile memory backup device failed") }
        if criticalWarning & 0x20 != 0 { out.append("Persistent memory region read-only") }
        return out
    }

    enum Status {
        case healthy, warning, critical
    }

    /// Simple roll-up of the most important fields.
    var status: Status {
        if !passedSelfAssessment || criticalWarning != 0 || mediaErrors > 0 {
            return .critical
        }
        if temperatureC >= 70 || percentageUsed >= 80 || availableSparePercent <= availableSpareThresholdPercent {
            return .warning
        }
        return .healthy
    }

    var powerOnString: String {
        let days = powerOnHours / 24
        let hours = powerOnHours % 24
        if days > 0 { return "\(days)d \(hours)h" }
        return "\(hours)h"
    }
}

/// The full snapshot shown for a drive in the UI.
struct DriveReport: Identifiable, Equatable {
    let id: String          // matches DiskDevice.id
    let device: DiskDevice
    let health: NVMeHealth?
    let error: String?
    let fetchedAt: Date
}
