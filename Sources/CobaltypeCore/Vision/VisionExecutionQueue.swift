import CoreGraphics
import Dispatch
import Foundation
import Vision

/// Executes blocking C / Objective-C image & Vision workloads (ImageIO, AV1EncoderSW,
/// Vision ML requests, C2PA FFI) off Swift Concurrency's fixed-width cooperative thread pool
/// so cooperative threads are NEVER starved under high concurrency.
public enum CobaltypeBlockingExecutor {
    private static let queue = DispatchQueue(
        label: "com.cobaltype.blocking.executor",
        qos: .userInitiated,
        attributes: .concurrent
    )

    public static func run<T: Sendable>(
        _ operation: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let result = try operation()
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public static func runNonThrowing<T: Sendable>(
        _ operation: @escaping @Sendable () -> T
    ) async -> T {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: operation())
            }
        }
    }
}

/// Serializes Apple Vision ML inference (`VNImageRequestHandler.perform`) on a dedicated
/// non-cooperative serial GCD queue to prevent CoreML/Espresso GPU/ANE contention, peak memory
/// spikes, and `VNControlledCapacityTasksQueue` deadlocks under concurrent batch processing.
public enum VisionExecutionQueue {
    private static let serialQueue = DispatchQueue(
        label: "com.cobaltype.vision.serial",
        qos: .userInitiated
    )

    public static func perform(
        _ requests: [VNRequest],
        on cgImage: CGImage,
        options: [VNImageOption: Any] = [:]
    ) throws -> VNImageRequestHandler {
        try serialQueue.sync {
            let handler = VNImageRequestHandler(cgImage: cgImage, options: options)
            // Perform one Vision request at a time to avoid internal VNControlledCapacityTasksQueue
            // multi-request dispatch_group contention on macOS.
            for request in requests {
                try handler.perform([request])
            }
            return handler
        }
    }

    public static func withLockedHandler<T>(
        cgImage: CGImage,
        options: [VNImageOption: Any] = [:],
        _ body: (VNImageRequestHandler) throws -> T
    ) throws -> T {
        try serialQueue.sync {
            let handler = VNImageRequestHandler(cgImage: cgImage, options: options)
            return try body(handler)
        }
    }
}
