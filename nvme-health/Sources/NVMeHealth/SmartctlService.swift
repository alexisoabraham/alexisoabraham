import Foundation

/// Wraps `smartctl -a --json=c <device>` and maps the output into `NVMeHealth`.
///
/// smartmontools is required and must be installed separately:
///
///     brew install smartmontools
///
/// For many USB-NVMe enclosures the SAT/USB bridge needs an explicit `-d` hint,
/// commonly `-d sntjmicron`, `-d sntasmedia`, `-d sntrealtek`, or `-d nvme`.
/// This service tries a sequence of device-type hints until one succeeds.
enum SmartctlService {
    /// Device-type hints to try, in order. First one that returns NVMe SMART data wins.
    static let deviceTypeHints: [String?] = [
        nil,                // auto-detect
        "nvme",
        "sntjmicron",
        "sntasmedia",
        "sntrealtek",
        "sat"
    ]

    struct LookupResult {
        let health: NVMeHealth
        let usedDeviceHint: String?
    }

    static func smartctlPath() -> String? {
        Shell.locate("smartctl")
    }

    static func fetchHealth(for device: DiskDevice) throws -> LookupResult {
        guard let smartctl = smartctlPath() else {
            throw ShellError.notFound("smartctl")
        }

        var lastError: Error?
        for hint in deviceTypeHints {
            var args = ["-a", "--json=c"]
            if let hint { args.append(contentsOf: ["-d", hint]) }
            args.append(device.bsdName)

            do {
                let output = try Shell.run(smartctl, args)
                if let health = try parse(json: output) {
                    return LookupResult(health: health, usedDeviceHint: hint)
                }
            } catch {
                lastError = error
            }
        }

        throw lastError ?? NSError(
            domain: "SmartctlService",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey:
                "smartctl could not read NVMe SMART data for \(device.bsdName). " +
                "Try running `sudo smartctl -a -d sntjmicron \(device.bsdName)` in Terminal " +
                "to find the right `-d` flag for your enclosure."]
        )
    }

    // MARK: - JSON decoding

    private static func parse(json: String) throws -> NVMeHealth? {
        guard let data = json.data(using: .utf8) else { return nil }
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]

        // Only trust this parser when NVMe SMART data is present.
        guard let nvmeLog = root["nvme_smart_health_information_log"] as? [String: Any] else {
            return nil
        }

        let model = (root["model_name"] as? String)
            ?? (root["model_family"] as? String)
            ?? "Unknown NVMe SSD"
        let serial = root["serial_number"] as? String ?? ""
        let firmware = root["firmware_version"] as? String ?? ""

        var capacity: Int64 = 0
        if let userCap = root["user_capacity"] as? [String: Any],
           let bytes = (userCap["bytes"] as? NSNumber)?.int64Value {
            capacity = bytes
        }

        let passed: Bool = {
            if let status = root["smart_status"] as? [String: Any],
               let p = status["passed"] as? Bool {
                return p
            }
            return true
        }()

        // Temperature is reported both inside the NVMe log and at the top level.
        var temperatureC = 0
        if let t = (nvmeLog["temperature"] as? NSNumber)?.intValue {
            temperatureC = t
        } else if let tempBlock = root["temperature"] as? [String: Any],
                  let t = (tempBlock["current"] as? NSNumber)?.intValue {
            temperatureC = t
        }

        func intField(_ key: String) -> Int {
            (nvmeLog[key] as? NSNumber)?.intValue ?? 0
        }
        func int64Field(_ key: String) -> Int64 {
            (nvmeLog[key] as? NSNumber)?.int64Value ?? 0
        }

        // NVMe data units are expressed in 512-byte * 1000 units per the NVMe spec.
        let unitBytes: Int64 = 512 * 1000
        let dataRead = int64Field("data_units_read") * unitBytes
        let dataWritten = int64Field("data_units_written") * unitBytes

        return NVMeHealth(
            modelName: model,
            serialNumber: serial,
            firmware: firmware,
            capacityBytes: capacity,
            passedSelfAssessment: passed,
            temperatureC: temperatureC,
            availableSparePercent: intField("available_spare"),
            availableSpareThresholdPercent: intField("available_spare_threshold"),
            percentageUsed: intField("percentage_used"),
            dataUnitsReadBytes: dataRead,
            dataUnitsWrittenBytes: dataWritten,
            powerCycles: intField("power_cycles"),
            powerOnHours: intField("power_on_hours"),
            unsafeShutdowns: intField("unsafe_shutdowns"),
            mediaErrors: intField("media_errors"),
            errorLogEntries: intField("num_err_log_entries"),
            warningTemperatureTimeMinutes: intField("warning_temp_time"),
            criticalTemperatureTimeMinutes: intField("critical_comp_time"),
            criticalWarning: intField("critical_warning")
        )
    }
}
