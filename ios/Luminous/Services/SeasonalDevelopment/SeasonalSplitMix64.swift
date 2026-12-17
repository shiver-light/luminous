import Foundation

/// Cross-platform deterministic SplitMix64 PRNG matching Android SeasonalSplitMix64.
struct SeasonalSplitMix64: Sendable {
    private var state: UInt64

    init(seed: Int64) {
        self.state = UInt64(bitPattern: seed)
    }

    init(uInt64Seed: UInt64) {
        self.state = uInt64Seed
    }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    /// Uniform double in [0.0, 1.0) with 53-bit precision.
    mutating func nextDouble() -> Double {
        let bits = Double(nextUInt64() >> 11)
        return bits / 9007199254740992.0 // 2^53
    }

    mutating func nextInRange(_ minVal: Double, _ maxVal: Double) -> Double {
        minVal + (maxVal - minVal) * nextDouble()
    }

    /// FNV-1a 64-bit hash over UTF-8 bytes so day seeds match Android.
    static func deterministicSeed(from input: String) -> Int64 {
        var hash: UInt64 = 0xCBF29CE484222325
        let prime: UInt64 = 0x100000001B3
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return Int64(bitPattern: hash)
    }
}
