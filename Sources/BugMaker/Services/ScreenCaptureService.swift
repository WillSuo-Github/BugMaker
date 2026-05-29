import Foundation

struct ScreenCaptureService {
    func captureInteractiveScreenshot() async throws -> URL {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("BugMaker-\(UUID().uuidString)")
            .appendingPathExtension("png")

        try await runScreencapture(arguments: ["-i", "-x", outputURL.path], outputURL: outputURL)
        return outputURL
    }

    func recordInteractiveVideo() async throws -> URL {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("BugMaker-\(UUID().uuidString)")
            .appendingPathExtension("mov")

        try await runScreencapture(arguments: ["-i", "-J", "video", "-v", "-x", outputURL.path], outputURL: outputURL)
        return outputURL
    }

    private func runScreencapture(arguments: [String], outputURL: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                process.arguments = arguments

                do {
                    try process.run()
                    process.waitUntilExit()

                    guard process.terminationStatus == 0 else {
                        continuation.resume(throwing: CaptureError.cancelledOrFailed)
                        return
                    }

                    guard FileManager.default.fileExists(atPath: outputURL.path) else {
                        continuation.resume(throwing: CaptureError.noOutput)
                        return
                    }

                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

enum CaptureError: LocalizedError {
    case cancelledOrFailed
    case noOutput

    var errorDescription: String? {
        switch self {
        case .cancelledOrFailed:
            "截图或录屏已取消"
        case .noOutput:
            "没有生成截图或录屏文件"
        }
    }
}
