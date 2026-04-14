import Foundation
import Combine

@MainActor
final class DriveListViewModel: ObservableObject {
    @Published private(set) var reports: [DriveReport] = []
    @Published private(set) var isLoading: Bool = false
    @Published var showInternal: Bool = false
    @Published var generalError: String?

    private var refreshTask: Task<Void, Never>?
    private let refreshInterval: TimeInterval = 30

    init() {
        Task { await refresh() }
        startAutoRefresh()
    }

    func startAutoRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(self.refreshInterval * 1_000_000_000))
                if Task.isCancelled { break }
                await self.refresh()
            }
        }
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }

        let includeInternal = showInternal
        let newReports: [DriveReport] = await Task.detached(priority: .userInitiated) {
            do {
                let disks = try DiskUtilService.listPhysicalDisks()
                let filtered = disks.filter { includeInternal || $0.isExternal }
                var results: [DriveReport] = []
                for disk in filtered {
                    do {
                        let result = try SmartctlService.fetchHealth(for: disk)
                        results.append(DriveReport(
                            id: disk.id,
                            device: disk,
                            health: result.health,
                            error: nil,
                            fetchedAt: Date()
                        ))
                    } catch {
                        results.append(DriveReport(
                            id: disk.id,
                            device: disk,
                            health: nil,
                            error: error.localizedDescription,
                            fetchedAt: Date()
                        ))
                    }
                }
                return results
            } catch {
                return []
            }
        }.value

        self.reports = newReports
        self.generalError = SmartctlService.smartctlPath() == nil
            ? "smartctl not found. Install smartmontools with `brew install smartmontools`."
            : nil
    }
}
