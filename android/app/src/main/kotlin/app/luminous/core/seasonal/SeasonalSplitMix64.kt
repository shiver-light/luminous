package app.luminous.core.seasonal

/**
 * Cross-platform deterministic SplitMix64 PRNG matching iOS SeasonalSplitMix64.
 */
class SeasonalSplitMix64(seed: Long) {
    private var state: ULong = seed.toULong()

    fun nextULong(): ULong {
        state += 0x9E3779B97F4A7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }

    /** Returns a double uniformly distributed in [0.0, 1.0) with 53-bit precision. */
    fun nextDouble(): Double {
        val bits = (nextULong() shr 11).toDouble()
        return bits / 9007199254740992.0 // 2^53
    }

    fun nextInRange(min: Double, max: Double): Double =
        min + (max - min) * nextDouble()

    companion object {
        /** FNV-1a 64-bit hash over UTF-8 bytes so day seeds are identical across platforms. */
        fun deterministicSeedFromString(input: String): Long {
            var hash = 0xCBF29CE484222325uL
            val prime = 0x100000001B3uL
            for (byte in input.encodeToByteArray()) {
                hash = hash xor (byte.toUByte().toULong())
                hash *= prime
            }
            return hash.toLong()
        }
    }
}
