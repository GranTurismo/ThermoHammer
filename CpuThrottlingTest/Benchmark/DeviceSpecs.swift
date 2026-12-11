import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// DEVICE SPECS — what this device is made of, as the app reads it: cores, threads, the core layout and the RAM. The
// fields of the server's `specs` object (ThermoHammer.Api Models/DeviceSpecs.cs) that Apple lets an app read. Apple
// publishes no clock speed and no memory speed, type or module count to apps, so those fields do not exist here and the
// JSON never carries them. Descriptive only: it rides in the upload next to appVersion / osBuild / socModel and is never
// part of a signed text.
// ─────────────────────────────────────────────────────────────────────────────

struct DeviceSpecs: Codable, Equatable {
    /// Physical cores, every kind together (hw.physicalcpu).
    var cpuCores: Int?
    /// Logical processors (hw.logicalcpu). Apple's chips run one thread per core, so it equals the cores.
    var cpuThreads: Int?
    /// Physical cores per core kind, fastest first, joined by "+": "4+6" (4 fast, 6 efficient); "6" for one kind.
    var cpuLayout: String?
    /// The RAM as sold, GB: 8, not the 7.0 GiB an iPhone reports (`soldRamGb`).
    var ramGb: Int?

    var isEmpty: Bool { cpuCores == nil && cpuThreads == nil && cpuLayout == nil && ramGb == nil }

    // MARK: reading

    /// This device's specs, read once and kept. nil when nothing could be read. It is a few sysctl reads, taken when a
    /// run is saved or My phone is opened, never inside a test.
    static let current: DeviceSpecs? = read()

    private static func read() -> DeviceSpecs? {
        let processors = ProcessInfo.processInfo.processorCount
        let logical = StressEngine.sysctlInt("hw.logicalcpu") ?? processors
        // one thread per core on every Apple chip, so the one count stands in for the other when a read fails
        let physical = StressEngine.sysctlInt("hw.physicalcpu") ?? logical
        // the same hw.perflevelN.physicalcpu read the stress test uses; its single "CPU" cluster means the levels were unreadable
        let topology = StressEngine.readTopology(coreCount: physical)
        let counts = topology.names.contains("CPU") ? nil : topology.clusters.map(\.count)
        return make(physicalCores: physical, logicalCores: logical, coreCounts: counts,
                    memoryBytes: ProcessInfo.processInfo.physicalMemory)
    }

    // MARK: the pure parts

    /// The server's limits (DeviceSpecs.Clean): a value outside them would only be dropped there.
    static func make(physicalCores: Int?, logicalCores: Int?, coreCounts: [Int]?, memoryBytes: UInt64?) -> DeviceSpecs? {
        var s = DeviceSpecs()
        s.cpuCores = physicalCores.flatMap { (1...512).contains($0) ? $0 : nil }
        s.cpuThreads = logicalCores.flatMap { (1...1024).contains($0) ? $0 : nil }
        if let c = s.cpuCores, let t = s.cpuThreads, t < c { s.cpuThreads = nil }   // fewer threads than cores is no reading
        s.cpuLayout = layout(coreCounts: coreCounts, cores: s.cpuCores)
        s.ramGb = memoryBytes.flatMap { soldRamGb(bytes: $0) }
        return s.isEmpty ? nil : s
    }

    /// "4+6" from the cores of each performance level, fastest first (sysctl's level 0 is the fastest): "6" for one kind.
    /// nil unless the parts add up to the physical core count (the server drops a layout that does not) and fit its
    /// pattern: one to four parts of 1 to 999 cores.
    static func layout(coreCounts: [Int]?, cores: Int?) -> String? {
        guard let counts = coreCounts, let cores, !counts.contains(where: { $0 < 0 }) else { return nil }
        let parts = counts.filter { $0 > 0 }
        guard (1...4).contains(parts.count), parts.allSatisfy({ $0 <= 999 }), parts.reduce(0, +) == cores else { return nil }
        return parts.map(String.init).joined(separator: "+")
    }

    /// The sizes RAM is sold in, GB: the iPhones and iPads (2 to 16) and the Macs (8 to 512).
    static let soldRamSizes = [2, 3, 4, 6, 8, 12, 16, 18, 24, 32, 36, 48, 64, 96, 128, 192, 256, 384, 512]
    /// A reading may sit this far ABOVE a size and still be it (rounding).
    static let ramOvershoot = 0.02
    /// An iPhone or iPad reports less than it is sold with (the system keeps a share): up to this far BELOW its size.
    static let ramShortfallIos = 0.20
    /// A Mac reports its memory whole (16 GB = 17,179,869,184 bytes), so a larger size allows only this much below.
    static let ramShortfallMac = 0.05

    /// RAM as sold, GB, from the bytes the system reports (ProcessInfo.physicalMemory = hw.memsize): the smallest standard
    /// size the reading fits under (at most `ramOvershoot` over it) and not further below than the shortfall allows (20 % up
    /// to 16 GB, 5 % above, where only Macs are). nil when it fits none, or is out of range: unsure beats a wrong number.
    /// A GB here is a GiB (2^30 bytes), which is how RAM is sized.
    static func soldRamGb(bytes: UInt64) -> Int? {
        let gib = Double(bytes) / 1_073_741_824
        guard gib > 0, let size = soldRamSizes.first(where: { gib <= Double($0) * (1 + ramOvershoot) }) else { return nil }
        let shortfall = size <= 16 ? ramShortfallIos : ramShortfallMac
        return gib >= Double(size) * (1 - shortfall) ? size : nil
    }

    // MARK: in words

    /// The rows as the server words them (DeviceSpecs.Rows()): "10 cores (4 + 6)", "8 GB". Cores and RAM only:
    /// there is no clock to show.
    var rows: [BenchmarkDetail.Row] {
        var out: [BenchmarkDetail.Row] = []
        if cpuCores != nil || cpuThreads != nil {
            var parts: [String] = []
            if let c = cpuCores {
                let kinds = cpuLayout.flatMap { $0.contains("+") ? " (\($0.replacingOccurrences(of: "+", with: " + ")))" : nil } ?? ""
                parts.append("\(c) \(c == 1 ? "core" : "cores")\(kinds)")
            }
            // one thread per core on every Apple chip: saying so adds nothing (the server words it the same way)
            if let t = cpuThreads, t != cpuCores { parts.append("\(t) \(t == 1 ? "thread" : "threads")") }
            out.append(BenchmarkDetail.Row(label: "Cores", value: parts.joined(separator: " · "),
                                           number: (cpuCores ?? cpuThreads).map(Double.init), better: nil))
        }
        if let g = ramGb { out.append(BenchmarkDetail.Row(label: "RAM", value: "\(g) GB", number: Double(g), better: nil)) }
        return out
    }
}
