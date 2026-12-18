import Foundation
import Security
import os

/// Cryptographically secure randomness utilities backed by Apple's Security.framework (`SecRandomCopyBytes`).
public enum CSPRNG {
    private static let fallbackLock = OSAllocatedUnfairLock(initialState: false)
    public static var didFallbackToSystemRNG: Bool { fallbackLock.withLock { $0 } }
    private static func markFallback() {
        fallbackLock.withLock { $0 = true }
        Logger(subsystem: "NiuMaCore", category: "CSPRNG").warning("SecRandomCopyBytes failed; falling back to SystemRandomNumberGenerator")
    }
    public enum CSPRNGError: Error, Sendable { case systemRandomFailure(OSStatus) }
    /// Generates a cryptographically secure random UInt64 from the OS CSPRNG.
    public static func randomUInt64() -> UInt64 {
        var value: UInt64 = 0
        let status = SecRandomCopyBytes(kSecRandomDefault, MemoryLayout<UInt64>.size, &value)
        if status == errSecSuccess {
            return value
        }
        markFallback()
        // Fallback to SystemRandomNumberGenerator (also backed by arc4random_buf on Darwin)
        var sys = SystemRandomNumberGenerator()
        return sys.next()
    }

    /// Generates cryptographically secure random bytes.
    public static func randomBytes(count: Int) -> [UInt8] {
        guard count > 0 else { return [] }
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status != errSecSuccess {
            markFallback()
            var sys = SystemRandomNumberGenerator()
            for i in 0..<count {
                bytes[i] = UInt8.random(in: 0...255, using: &sys)
            }
        }
        return bytes
    }

    public static func randomUInt64Strict() throws -> UInt64 {
        var value: UInt64 = 0
        let status = SecRandomCopyBytes(kSecRandomDefault, MemoryLayout<UInt64>.size, &value)
        guard status == errSecSuccess else { throw CSPRNGError.systemRandomFailure(status) }
        return value
    }
}

/// Deterministic PRNG (Xoshiro256** seeded via SplitMix64) initialized from a CSPRNG UInt64 seed.
/// Why: Each redaction region receives a fresh CSPRNG seed at creation time (zero correlation with image),
/// keeping live canvas previews rock-steady AND allowing reproducible bit-for-bit proof tests.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: (UInt64, UInt64, UInt64, UInt64)

    public init(seed: UInt64) {
        var s = seed
        func splitMix64() -> UInt64 {
            s &+= 0x9E3779B97F4A7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        let s0 = splitMix64()
        let s1 = splitMix64()
        let s2 = splitMix64()
        let s3 = splitMix64()
        self.state = (s0, s1, s2, s3 == 0 ? 1 : s3)
    }

    @inline(__always)
    private static func rotl(_ x: UInt64, _ k: UInt64) -> UInt64 {
        (x << k) | (x >> (64 - k))
    }

    public mutating func next() -> UInt64 {
        let result = Self.rotl(state.1 &* 5, 7) &* 9
        let t = state.1 << 17

        state.2 ^= state.0
        state.3 ^= state.1
        state.1 ^= state.2
        state.0 ^= state.3
        state.2 ^= t
        state.3 = Self.rotl(state.3, 45)

        return result
    }

    public mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &self)
    }

    public mutating func nextDouble() -> Double {
        Double(next() >> 11) * (1.0 / Double(1 << 53))
    }
}
