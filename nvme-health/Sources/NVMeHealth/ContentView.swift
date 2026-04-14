import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = DriveListViewModel()

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 240, ideal: 280)
        } detail: {
            detail
        }
        .frame(minWidth: 780, minHeight: 480)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await viewModel.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isLoading)
            }
            ToolbarItem(placement: .automatic) {
                Toggle(isOn: $viewModel.showInternal) {
                    Text("Show internal")
                }
                .onChange(of: viewModel.showInternal) { _, _ in
                    Task { await viewModel.refresh() }
                }
            }
        }
    }

    // MARK: - Sidebar

    @State private var selection: String?

    private var sidebar: some View {
        List(selection: $selection) {
            if let error = viewModel.generalError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.callout)
            }
            Section("Drives") {
                ForEach(viewModel.reports) { report in
                    DriveRow(report: report).tag(report.id)
                }
                if viewModel.reports.isEmpty && !viewModel.isLoading {
                    Text("No drives detected").foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.sidebar)
        .onChange(of: viewModel.reports) { _, reports in
            if selection == nil { selection = reports.first?.id }
        }
    }

    // MARK: - Detail

    private var detail: some View {
        Group {
            if let selection,
               let report = viewModel.reports.first(where: { $0.id == selection }) {
                DriveDetailView(report: report)
            } else {
                ContentUnavailableView(
                    "Select a drive",
                    systemImage: "externaldrive",
                    description: Text("Connect an external NVMe SSD and click Refresh.")
                )
            }
        }
    }
}

// MARK: - Sidebar row

private struct DriveRow: View {
    let report: DriveReport

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: report.device.isExternal ? "externaldrive.fill" : "internaldrive.fill")
                .foregroundStyle(statusColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(report.device.displayName)
                    .font(.body)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let h = report.health {
                        Text("\(h.temperatureC)°C")
                        Text("•")
                        Text(report.device.sizeString)
                    } else {
                        Text(report.device.sizeString)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var statusColor: Color {
        guard let status = report.health?.status else { return .secondary }
        switch status {
        case .healthy:  return .green
        case .warning:  return .yellow
        case .critical: return .red
        }
    }
}

// MARK: - Detail view

private struct DriveDetailView: View {
    let report: DriveReport

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if let health = report.health {
                    StatCardRow(health: health)
                    DetailsGrid(device: report.device, health: health)
                    if !health.criticalWarnings.isEmpty {
                        WarningsCard(warnings: health.criticalWarnings)
                    }
                } else if let error = report.error {
                    ErrorCard(error: error)
                }
                footer
            }
            .padding(24)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            Image(systemName: report.device.isExternal ? "externaldrive.fill" : "internaldrive.fill")
                .font(.system(size: 40))
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(report.health?.modelName ?? report.device.displayName)
                    .font(.title2).bold()
                Text("\(report.device.bsdName) • \(report.device.protocolName) • \(report.device.sizeString)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let status = report.health?.status {
                StatusBadge(status: status)
            }
        }
    }

    private var footer: some View {
        HStack {
            Image(systemName: "clock")
            Text("Last updated \(report.fetchedAt.formatted(date: .omitted, time: .standard))")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

// MARK: - Cards

private struct StatusBadge: View {
    let status: NVMeHealth.Status

    var body: some View {
        let (text, color, icon): (String, Color, String) = {
            switch status {
            case .healthy:  return ("Healthy",  .green,  "checkmark.seal.fill")
            case .warning:  return ("Warning",  .yellow, "exclamationmark.triangle.fill")
            case .critical: return ("Critical", .red,    "xmark.octagon.fill")
            }
        }()
        return Label(text, systemImage: icon)
            .font(.headline)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }
}

private struct StatCardRow: View {
    let health: NVMeHealth

    var body: some View {
        HStack(spacing: 16) {
            StatCard(
                title: "Temperature",
                value: "\(health.temperatureC)°C",
                icon: "thermometer.medium",
                tint: temperatureTint
            )
            StatCard(
                title: "Endurance used",
                value: "\(health.percentageUsed)%",
                icon: "gauge.with.needle",
                tint: enduranceTint
            )
            StatCard(
                title: "Available spare",
                value: "\(health.availableSparePercent)%",
                icon: "battery.75percent",
                tint: spareTint
            )
            StatCard(
                title: "Power-on time",
                value: health.powerOnString,
                icon: "clock.fill",
                tint: .blue
            )
        }
    }

    private var temperatureTint: Color {
        switch health.temperatureC {
        case ..<55:  return .green
        case 55..<70: return .yellow
        default:     return .red
        }
    }

    private var enduranceTint: Color {
        switch health.percentageUsed {
        case ..<60:  return .green
        case 60..<85: return .yellow
        default:     return .red
        }
    }

    private var spareTint: Color {
        if health.availableSparePercent <= health.availableSpareThresholdPercent { return .red }
        if health.availableSparePercent < 20 { return .yellow }
        return .green
    }
}

private struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(tint.opacity(0.25))
        )
    }
}

private struct DetailsGrid: View {
    let device: DiskDevice
    let health: NVMeHealth

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Details").font(.headline)
            LazyVGrid(
                columns: [GridItem(.flexible(), alignment: .leading),
                          GridItem(.flexible(), alignment: .leading)],
                alignment: .leading,
                spacing: 8
            ) {
                row("Model",          health.modelName)
                row("Serial",         health.serialNumber)
                row("Firmware",       health.firmware)
                row("Bus",            device.protocolName)
                row("Power cycles",   "\(health.powerCycles)")
                row("Unsafe shutdowns", "\(health.unsafeShutdowns)")
                row("Data written",   ByteCountFormatter.string(fromByteCount: health.dataUnitsWrittenBytes, countStyle: .file))
                row("Data read",      ByteCountFormatter.string(fromByteCount: health.dataUnitsReadBytes, countStyle: .file))
                row("Media errors",   "\(health.mediaErrors)")
                row("Error log entries", "\(health.errorLogEntries)")
                row("Warning temp time", "\(health.warningTemperatureTimeMinutes) min")
                row("Critical temp time", "\(health.criticalTemperatureTimeMinutes) min")
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value.isEmpty ? "—" : value)
                .textSelection(.enabled)
                .multilineTextAlignment(.trailing)
        }
        .font(.callout)
    }
}

private struct WarningsCard: View {
    let warnings: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Critical warnings", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.headline)
            ForEach(warnings, id: \.self) { w in
                Text("• \(w)").font(.callout)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ErrorCard: View {
    let error: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Could not read SMART data", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.headline)
            Text(error)
                .font(.callout)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
    }
}
