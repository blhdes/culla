#if DEBUG
import Foundation
import Darwin

/// Debug builds only: everything the app prints also goes to
/// `Library/Caches/device-test.log` on the iPhone, and still to Xcode's
/// console. `scripts/device-test/device-test.sh collect` copies that file to
/// the Mac and pulls out the lines the fresh-install test pass asks for
/// (`[storage]`, `[dupes]`, `[quality]`, `[cleanup]`, `[import]`, `[video]`,
/// `[shared]`, `[suggest]`), so nobody copies them by hand.
///
/// Each launch appends under a `── launch … ──` line. A launch with
/// `-DeviceTestFreshLog YES` (the UI tests' first launch) starts a new file,
/// and the file never grows past 20 MB.
nonisolated enum DeviceTestLog {
    static let fileName = "device-test.log"
    private static let maximumBytes = 20_000_000

    /// Kept alive for the whole run: the pipe's reader copies every chunk.
    nonisolated(unsafe) private static var pipe: Pipe?

    static func start() {
        guard pipe == nil else { return }
        let files = FileManager.default
        guard let caches = files.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            print("[device-test] no Caches folder, the log stays in Xcode only")
            return
        }
        let url = caches.appendingPathComponent(fileName)
        let size = (try? files.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if UserDefaults.standard.bool(forKey: "DeviceTestFreshLog") || size > maximumBytes {
            try? files.removeItem(at: url)
        }
        if !files.fileExists(atPath: url.path) {
            files.createFile(atPath: url.path, contents: nil)
        }
        guard let file = try? FileHandle(forWritingTo: url) else {
            print("[device-test] couldn't open \(url.path), the log stays in Xcode only")
            return
        }
        file.seekToEndOfFile()

        // Swap stdout for a pipe and copy what comes through to both the old
        // stdout (Xcode's console) and the file. Line buffering makes each
        // print reach the file as soon as it ends.
        let console = dup(STDOUT_FILENO)
        let newPipe = Pipe()
        setvbuf(stdout, nil, _IOLBF, 0)
        dup2(newPipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
        newPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            data.withUnsafeBytes { bytes in
                _ = write(console, bytes.baseAddress, bytes.count)
            }
            file.write(data)
        }
        pipe = newPipe
        print("── launch \(Date().formatted(.iso8601)) ──")
    }
}
#endif

import SwiftUI

extension View {
    /// Lets the device test tap a view that isn't an accessibility element
    /// of its own (a grid photo). Debug builds make it a button for the test;
    /// Release keeps VoiceOver exactly as it was and only adds the
    /// identifier, which VoiceOver never reads.
    func deviceTestElement(_ identifier: String) -> some View {
        #if DEBUG
        accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
        #else
        accessibilityIdentifier(identifier)
        #endif
    }
}
