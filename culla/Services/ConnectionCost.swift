import Network

/// Asks iOS what kind of connection the phone has. Nothing is sent.
nonisolated enum ConnectionCost {

    /// True on mobile data, on another phone's hotspot and in Low Data Mode:
    /// not the moment to download photos the user didn't ask for.
    static func shouldSaveData() async -> Bool {
        for await path in NWPathMonitor() {
            return path.isExpensive || path.isConstrained
        }
        return true // The monitor ended without an answer.
    }
}
