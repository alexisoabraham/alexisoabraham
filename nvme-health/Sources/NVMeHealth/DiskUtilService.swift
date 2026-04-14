import Foundation

/// Enumerates physical disks by calling `diskutil list -plist` and
/// `diskutil info -plist <disk>` and parsing the resulting plists.
enum DiskUtilService {
    static func listPhysicalDisks() throws -> [DiskDevice] {
        let diskutil = "/usr/sbin/diskutil"
        let listOutput = try Shell.run(diskutil, ["list", "-plist", "physical"])

        guard let listData = listOutput.data(using: .utf8),
              let listPlist = try PropertyListSerialization.propertyList(
                from: listData, options: [], format: nil) as? [String: Any],
              let wholeDisks = listPlist["WholeDisks"] as? [String] else {
            return []
        }

        var devices: [DiskDevice] = []
        for disk in wholeDisks {
            if let info = try? fetchInfo(diskutil: diskutil, disk: disk) {
                devices.append(info)
            }
        }
        return devices
    }

    private static func fetchInfo(diskutil: String, disk: String) throws -> DiskDevice {
        let output = try Shell.run(diskutil, ["info", "-plist", disk])
        guard let data = output.data(using: .utf8),
              let plist = try PropertyListSerialization.propertyList(
                from: data, options: [], format: nil) as? [String: Any] else {
            throw NSError(
                domain: "DiskUtilService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not parse diskutil info for \(disk)"]
            )
        }

        let mediaName = plist["MediaName"] as? String ?? plist["IORegistryEntryName"] as? String ?? ""
        let size = (plist["TotalSize"] as? NSNumber)?.int64Value ?? 0
        let isInternal = plist["Internal"] as? Bool ?? false
        let proto = plist["BusProtocol"] as? String ?? plist["DeviceProtocol"] as? String ?? ""
        let bsd = plist["DeviceNode"] as? String ?? "/dev/\(disk)"

        return DiskDevice(
            id: disk,
            bsdName: bsd,
            mediaName: mediaName.trimmingCharacters(in: .whitespacesAndNewlines),
            size: size,
            isExternal: !isInternal,
            isNVMe: proto.uppercased().contains("PCI") || proto.uppercased().contains("NVME") || proto.uppercased().contains("USB"),
            protocolName: proto
        )
    }
}
