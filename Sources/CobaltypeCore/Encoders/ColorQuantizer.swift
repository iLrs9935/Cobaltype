import Foundation

/// High-quality, fast RGBA Median-Cut + weighted K-Means color quantizer with clamped Floyd-Steinberg dithering.
/// Enables near-lossless indexed PNG compression (with full 8-bit alpha via `tRNS`) without external binaries.
public enum ColorQuantizer {
    public struct QuantizedResult: Sendable {
        public let palette: [RGBA8]
        public let indices: [UInt8]
    }

    private struct HistBucket {
        var sumR: Double = 0
        var sumG: Double = 0
        var sumB: Double = 0
        var sumA: Double = 0
        var count: Int = 0
        var meanR: Double = 0
        var meanG: Double = 0
        var meanB: Double = 0
        var meanA: Double = 0

        mutating func finalizeMean() {
            guard count > 0 else { return }
            let inv = 1.0 / Double(count)
            meanR = sumR * inv
            meanG = sumG * inv
            meanB = sumB * inv
            meanA = sumA * inv
        }
    }

    /// Quantize straight RGBA8 pixels to at most `maxColors` (2...256) colors.
    /// - Parameters:
    ///   - rgbaPixels: Straight RGBA8 pixel array (`width * height * 4`).
    ///   - width: Image width.
    ///   - height: Image height.
    ///   - maxColors: Maximum palette size (`2...256`).
    ///   - hasAlpha: Whether the image contains any non-opaque pixels.
    ///   - ditherStrength: Floyd-Steinberg error diffusion factor (`0.0` = no dithering, `0.65` = smooth clamped dithering).
    public static func quantize(
        rgbaPixels: [UInt8],
        width: Int,
        height: Int,
        maxColors: Int,
        hasAlpha: Bool,
        ditherStrength: Double = 0.6
    ) -> QuantizedResult {
        let targetColors = max(2, min(256, maxColors))
        let pixelCount = width * height
        guard pixelCount > 0 else {
            return QuantizedResult(palette: [RGBA8(r: 0, g: 0, b: 0, a: 255)], indices: [])
        }

        // Step 1: Build compact 5-bit RGB (32,768 buckets) or 4-bit RGBA (65,536 buckets) histogram.
        var nonEmptyBuckets: [HistBucket] = []
        var hasFullyTransparent = false

        if !hasAlpha {
            var table = [HistBucket](repeating: HistBucket(), count: 32_768)
            rgbaPixels.withUnsafeBufferPointer { ptr in
                for p in 0..<pixelCount {
                    let base = p * 4
                    let r = ptr[base]
                    let g = ptr[base + 1]
                    let b = ptr[base + 2]
                    let key = (Int(r >> 3) << 10) | (Int(g >> 3) << 5) | Int(b >> 3)
                    table[key].sumR += Double(r)
                    table[key].sumG += Double(g)
                    table[key].sumB += Double(b)
                    table[key].sumA += 255.0
                    table[key].count += 1
                }
            }
            nonEmptyBuckets.reserveCapacity(4096)
            for i in 0..<table.count where table[i].count > 0 {
                var b = table[i]
                b.finalizeMean()
                nonEmptyBuckets.append(b)
            }
        } else {
            var table = [HistBucket](repeating: HistBucket(), count: 65_536)
            rgbaPixels.withUnsafeBufferPointer { ptr in
                for p in 0..<pixelCount {
                    let base = p * 4
                    let a = ptr[base + 3]
                    if a == 0 {
                        hasFullyTransparent = true
                        continue
                    }
                    let r = ptr[base]
                    let g = ptr[base + 1]
                    let b = ptr[base + 2]
                    let key = (Int(r >> 4) << 12) | (Int(g >> 4) << 8) | (Int(b >> 4) << 4) | Int(a >> 4)
                    table[key].sumR += Double(r)
                    table[key].sumG += Double(g)
                    table[key].sumB += Double(b)
                    table[key].sumA += Double(a)
                    table[key].count += 1
                }
            }
            nonEmptyBuckets.reserveCapacity(4096)
            for i in 0..<table.count where table[i].count > 0 {
                var b = table[i]
                b.finalizeMean()
                nonEmptyBuckets.append(b)
            }
        }

        // Reserve 1 slot for fully transparent (0, 0, 0, 0) if present.
        let opaqueSlots = hasFullyTransparent ? max(1, targetColors - 1) : targetColors

        // Step 2: Median-Cut splitting on non-empty histogram buckets.
        var palette: [RGBA8]
        if nonEmptyBuckets.isEmpty {
            palette = [RGBA8(r: 0, g: 0, b: 0, a: 0)]
        } else if nonEmptyBuckets.count <= opaqueSlots {
            palette = nonEmptyBuckets.map { bucketToRGBA($0, hasAlpha: hasAlpha) }
            if hasFullyTransparent {
                palette.insert(RGBA8(r: 0, g: 0, b: 0, a: 0), at: 0)
            }
        } else {
            var centroids = medianCut(buckets: &nonEmptyBuckets, targetCount: opaqueSlots, hasAlpha: hasAlpha)
            // Step 3: 3 passes of weighted K-Means refinement on histogram buckets (fast & removes banding!).
            refineCentroids(&centroids, buckets: nonEmptyBuckets, hasAlpha: hasAlpha, iterations: 3)
            palette = centroids.map { c in
                RGBA8(
                    r: clampByte(c.r),
                    g: clampByte(c.g),
                    b: clampByte(c.b),
                    a: hasAlpha ? clampByte(c.a) : 255
                )
            }
            if hasFullyTransparent {
                palette.insert(RGBA8(r: 0, g: 0, b: 0, a: 0), at: 0)
            }
        }

        // Deduplicate & sort transparent colors first so PNG tRNS chunk stays minimal.
        var seen = Set<UInt32>()
        var uniquePalette: [RGBA8] = []
        uniquePalette.reserveCapacity(palette.count)
        for c in palette {
            if seen.insert(c.packed).inserted {
                uniquePalette.append(c)
            }
        }
        uniquePalette.sort { lhs, rhs in
            if lhs.a != rhs.a { return lhs.a < rhs.a }
            return lhs.packed < rhs.packed
        }

        // Step 4: Map pixels to palette indices (with optional clamped Floyd-Steinberg dithering).
        let indices = mapPixels(
            rgbaPixels: rgbaPixels,
            width: width,
            height: height,
            palette: uniquePalette,
            hasAlpha: hasAlpha,
            ditherStrength: ditherStrength
        )

        return QuantizedResult(palette: uniquePalette, indices: indices)
    }

    // MARK: - Median-Cut & K-Means

    private struct Centroid {
        var r: Double
        var g: Double
        var b: Double
        var a: Double
    }

    private struct ColorBox {
        var start: Int
        var end: Int // exclusive
        var totalCount: Int
        var minR: Double; var maxR: Double
        var minG: Double; var maxG: Double
        var minB: Double; var maxB: Double
        var minA: Double; var maxA: Double
        var priority: Double
        var longestAxis: Int // 0=R, 1=G, 2=B, 3=A

        static func make(from buckets: [HistBucket], start: Int, end: Int, hasAlpha: Bool) -> ColorBox {
            var minR = 255.0, maxR = 0.0
            var minG = 255.0, maxG = 0.0
            var minB = 255.0, maxB = 0.0
            var minA = 255.0, maxA = 0.0
            var count = 0

            for i in start..<end {
                let b = buckets[i]
                count += b.count
                if b.meanR < minR { minR = b.meanR }
                if b.meanR > maxR { maxR = b.meanR }
                if b.meanG < minG { minG = b.meanG }
                if b.meanG > maxG { maxG = b.meanG }
                if b.meanB < minB { minB = b.meanB }
                if b.meanB > maxB { maxB = b.meanB }
                if hasAlpha {
                    if b.meanA < minA { minA = b.meanA }
                    if b.meanA > maxA { maxA = b.meanA }
                }
            }

            // Perceptual channel weights (Rec.709-inspired: Green most sensitive, then Red, Blue, Alpha)
            let rangeR = (maxR - minR) * 0.85
            let rangeG = (maxG - minG) * 1.15
            let rangeB = (maxB - minB) * 0.70
            let rangeA = hasAlpha ? (maxA - minA) * 1.25 : 0.0

            var axis = 0
            var maxRange = rangeR
            if rangeG > maxRange { maxRange = rangeG; axis = 1 }
            if rangeB > maxRange { maxRange = rangeB; axis = 2 }
            if rangeA > maxRange { maxRange = rangeA; axis = 3 }

            let canSplit = (end - start) > 1 && maxRange > 0.5
            // Hybrid population + color-span priority prevents huge uniform backgrounds from starving details
            let priority = canSplit ? (maxRange * maxRange * sqrt(Double(count))) : -1.0

            return ColorBox(
                start: start,
                end: end,
                totalCount: count,
                minR: minR, maxR: maxR,
                minG: minG, maxG: maxG,
                minB: minB, maxB: maxB,
                minA: minA, maxA: maxA,
                priority: priority,
                longestAxis: axis
            )
        }
    }

    private static func medianCut(buckets: inout [HistBucket], targetCount: Int, hasAlpha: Bool) -> [Centroid] {
        var boxes: [ColorBox] = [ColorBox.make(from: buckets, start: 0, end: buckets.count, hasAlpha: hasAlpha)]
        boxes.reserveCapacity(targetCount)

        while boxes.count < targetCount {
            var bestIdx = -1
            var bestPriority = 0.0
            for i in 0..<boxes.count {
                if boxes[i].priority > bestPriority {
                    bestPriority = boxes[i].priority
                    bestIdx = i
                }
            }
            guard bestIdx >= 0 else { break }

            let box = boxes.remove(at: bestIdx)
            let axis = box.longestAxis
            buckets[box.start..<box.end].sort { lhs, rhs in
                switch axis {
                case 0: return lhs.meanR < rhs.meanR
                case 1: return lhs.meanG < rhs.meanG
                case 2: return lhs.meanB < rhs.meanB
                default: return lhs.meanA < rhs.meanA
                }
            }

            // Split at population median along the chosen axis.
            let halfCount = box.totalCount / 2
            var acc = 0
            var split = box.start + 1
            for i in box.start..<(box.end - 1) {
                acc += buckets[i].count
                if acc >= halfCount {
                    split = i + 1
                    break
                }
            }
            split = max(box.start + 1, min(box.end - 1, split))

            boxes.append(ColorBox.make(from: buckets, start: box.start, end: split, hasAlpha: hasAlpha))
            boxes.append(ColorBox.make(from: buckets, start: split, end: box.end, hasAlpha: hasAlpha))
        }

        return boxes.map { box in
            var sR = 0.0, sG = 0.0, sB = 0.0, sA = 0.0
            var total = 0
            for i in box.start..<box.end {
                let b = buckets[i]
                sR += b.sumR
                sG += b.sumG
                sB += b.sumB
                sA += b.sumA
                total += b.count
            }
            let inv = total > 0 ? 1.0 / Double(total) : 0.0
            return Centroid(r: sR * inv, g: sG * inv, b: sB * inv, a: hasAlpha ? sA * inv : 255.0)
        }
    }

    private static func refineCentroids(
        _ centroids: inout [Centroid],
        buckets: [HistBucket],
        hasAlpha: Bool,
        iterations: Int
    ) {
        let k = centroids.count
        guard k > 1 else { return }

        var sumR = [Double](repeating: 0, count: k)
        var sumG = [Double](repeating: 0, count: k)
        var sumB = [Double](repeating: 0, count: k)
        var sumA = [Double](repeating: 0, count: k)
        var weights = [Double](repeating: 0, count: k)

        for _ in 0..<iterations {
            for j in 0..<k {
                sumR[j] = 0; sumG[j] = 0; sumB[j] = 0; sumA[j] = 0; weights[j] = 0
            }

            for b in buckets {
                var bestJ = 0
                var bestDist = Double.greatestFiniteMagnitude
                for j in 0..<k {
                    let c = centroids[j]
                    let dr = b.meanR - c.r
                    let dg = b.meanG - c.g
                    let db = b.meanB - c.b
                    var d = 2.0 * dr * dr + 4.0 * dg * dg + 1.5 * db * db
                    if hasAlpha {
                        let da = b.meanA - c.a
                        d += 3.0 * da * da
                    }
                    if d < bestDist {
                        bestDist = d
                        bestJ = j
                    }
                }
                let w = Double(b.count)
                sumR[bestJ] += b.sumR
                sumG[bestJ] += b.sumG
                sumB[bestJ] += b.sumB
                sumA[bestJ] += b.sumA
                weights[bestJ] += w
            }

            for j in 0..<k where weights[j] > 0 {
                let inv = 1.0 / weights[j]
                centroids[j] = Centroid(
                    r: sumR[j] * inv,
                    g: sumG[j] * inv,
                    b: sumB[j] * inv,
                    a: hasAlpha ? sumA[j] * inv : 255.0
                )
            }
        }
    }

    // MARK: - Pixel Mapping & Dithering

    private static func mapPixels(
        rgbaPixels: [UInt8],
        width: Int,
        height: Int,
        palette: [RGBA8],
        hasAlpha: Bool,
        ditherStrength: Double
    ) -> [UInt8] {
        let pixelCount = width * height
        var indices = [UInt8](repeating: 0, count: pixelCount)
        let k = palette.count

        // Pre-unpack palette to flat Int arrays for tight inner-loop speed
        let palR = palette.map { Int($0.r) }
        let palG = palette.map { Int($0.g) }
        let palB = palette.map { Int($0.b) }
        let palA = palette.map { Int($0.a) }

        let transparentIdx: UInt8? = palette.firstIndex(where: { $0.a == 0 }).map { UInt8($0) }

        @inline(__always)
        func nearestIndex(r: Int, g: Int, b: Int, a: Int) -> UInt8 {
            if a == 0, let tIdx = transparentIdx {
                return tIdx
            }
            var bestIdx = 0
            var bestDist = Int.max
            for j in 0..<k {
                let dr = r - palR[j]
                let dg = g - palG[j]
                let db = b - palB[j]
                // Perceptually weighted Euclidean distance in sRGB space
                var dist = (dr * dr * 3) + (dg * dg * 6) + (db * db * 2)
                if hasAlpha {
                    let da = a - palA[j]
                    dist += da * da * 5
                }
                if dist < bestDist {
                    bestDist = dist
                    bestIdx = j
                    if dist == 0 { break }
                }
            }
            return UInt8(bestIdx)
        }

        if ditherStrength <= 0.001 {
            // Fast cached mapping (5-bit RGB cache for opaque; dictionary cache for RGBA)
            if !hasAlpha {
                // Exact 18-bit (6-bit/ch) cache? Use 5-bit coarse check? No, exact hash cache on packed RGB is super fast!
                var cache = [UInt32: UInt8](minimumCapacity: 4096)
                rgbaPixels.withUnsafeBufferPointer { src in
                    indices.withUnsafeMutableBufferPointer { dst in
                        for p in 0..<pixelCount {
                            let base = p * 4
                            let r = src[base]
                            let g = src[base + 1]
                            let b = src[base + 2]
                            let key = (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b)
                            if let cached = cache[key] {
                                dst[p] = cached
                            } else {
                                let idx = nearestIndex(r: Int(r), g: Int(g), b: Int(b), a: 255)
                                if cache.count < 65_536 { cache[key] = idx }
                                dst[p] = idx
                            }
                        }
                    }
                }
            } else {
                var cache = [UInt32: UInt8](minimumCapacity: 4096)
                rgbaPixels.withUnsafeBufferPointer { src in
                    indices.withUnsafeMutableBufferPointer { dst in
                        for p in 0..<pixelCount {
                            let base = p * 4
                            let a = src[base + 3]
                            if a == 0, let tIdx = transparentIdx {
                                dst[p] = tIdx
                                continue
                            }
                            let r = src[base]
                            let g = src[base + 1]
                            let b = src[base + 2]
                            let key = (UInt32(r) << 24) | (UInt32(g) << 16) | (UInt32(b) << 8) | UInt32(a)
                            if let cached = cache[key] {
                                dst[p] = cached
                            } else {
                                let idx = nearestIndex(r: Int(r), g: Int(g), b: Int(b), a: Int(a))
                                if cache.count < 65_536 { cache[key] = idx }
                                dst[p] = idx
                            }
                        }
                    }
                }
            }
            return indices
        }

        // Clamped Floyd-Steinberg error diffusion (2-row rolling buffer, serpentine scanline order reduces diagonal worms!)
        let rowStride = (width + 2) * 4
        var curErr = [Float](repeating: 0, count: rowStride)
        var nxtErr = [Float](repeating: 0, count: rowStride)
        let strength = Float(min(1.0, max(0.0, ditherStrength)))
        let maxErr: Float = 24.0 // Clamp error to prevent speckle/bleeding artifacts on sharp edges

        // Fast exact cache to accelerate flat areas during dithering
        var cache = [UInt32: UInt8](minimumCapacity: 4096)

        rgbaPixels.withUnsafeBufferPointer { src in
            indices.withUnsafeMutableBufferPointer { dst in
                for y in 0..<height {
                    let leftToRight = (y & 1) == 0
                    let xStart = leftToRight ? 0 : (width - 1)
                    let xEnd = leftToRight ? width : -1
                    let xStep = leftToRight ? 1 : -1

                    var x = xStart
                    while x != xEnd {
                        let p = y * width + x
                        let base = p * 4
                        let origA = Int(src[base + 3])

                        if origA == 0, let tIdx = transparentIdx {
                            dst[p] = tIdx
                            x += xStep
                            continue
                        }

                        let eIdx = (x + 1) * 4
                        let targetR = clampInt(Int(src[base]) + Int(curErr[eIdx].rounded()), 0, 255)
                        let targetG = clampInt(Int(src[base + 1]) + Int(curErr[eIdx + 1].rounded()), 0, 255)
                        let targetB = clampInt(Int(src[base + 2]) + Int(curErr[eIdx + 2].rounded()), 0, 255)
                        let targetA = hasAlpha
                            ? clampInt(origA + Int(curErr[eIdx + 3].rounded()), 0, 255)
                            : 255

                        let key = (UInt32(targetR) << 24) | (UInt32(targetG) << 16) | (UInt32(targetB) << 8) | UInt32(targetA)
                        let chosenIdx: UInt8
                        if let cached = cache[key] {
                            chosenIdx = cached
                        } else {
                            let idx = nearestIndex(r: targetR, g: targetG, b: targetB, a: targetA)
                            if cache.count < 65_536 { cache[key] = idx }
                            chosenIdx = idx
                        }
                        dst[p] = chosenIdx

                        let ci = Int(chosenIdx)
                        let errR = clampFloat(Float(targetR - palR[ci]) * strength, -maxErr, maxErr)
                        let errG = clampFloat(Float(targetG - palG[ci]) * strength, -maxErr, maxErr)
                        let errB = clampFloat(Float(targetB - palB[ci]) * strength, -maxErr, maxErr)
                        let errA = hasAlpha ? clampFloat(Float(targetA - palA[ci]) * strength, -maxErr, maxErr) : 0

                        // Diffuse error: 7/16 forward, 3/16 down-back, 5/16 down, 1/16 down-forward
                        let fwdE = (x + xStep + 1) * 4
                        curErr[fwdE]     += errR * (7.0 / 16.0)
                        curErr[fwdE + 1] += errG * (7.0 / 16.0)
                        curErr[fwdE + 2] += errB * (7.0 / 16.0)
                        curErr[fwdE + 3] += errA * (7.0 / 16.0)

                        let dnBackE = (x - xStep + 1) * 4
                        nxtErr[dnBackE]     += errR * (3.0 / 16.0)
                        nxtErr[dnBackE + 1] += errG * (3.0 / 16.0)
                        nxtErr[dnBackE + 2] += errB * (3.0 / 16.0)
                        nxtErr[dnBackE + 3] += errA * (3.0 / 16.0)

                        nxtErr[eIdx]     += errR * (5.0 / 16.0)
                        nxtErr[eIdx + 1] += errG * (5.0 / 16.0)
                        nxtErr[eIdx + 2] += errB * (5.0 / 16.0)
                        nxtErr[eIdx + 3] += errA * (5.0 / 16.0)

                        nxtErr[fwdE]     += errR * (1.0 / 16.0)
                        nxtErr[fwdE + 1] += errG * (1.0 / 16.0)
                        nxtErr[fwdE + 2] += errB * (1.0 / 16.0)
                        nxtErr[fwdE + 3] += errA * (1.0 / 16.0)

                        x += xStep
                    }

                    swap(&curErr, &nxtErr)
                    nxtErr.withUnsafeMutableBufferPointer { buf in
                        buf.initialize(repeating: 0)
                    }
                }
            }
        }

        return indices
    }

    @inline(__always)
    private static func bucketToRGBA(_ b: HistBucket, hasAlpha: Bool) -> RGBA8 {
        RGBA8(
            r: clampByte(b.meanR),
            g: clampByte(b.meanG),
            b: clampByte(b.meanB),
            a: hasAlpha ? clampByte(b.meanA) : 255
        )
    }

    @inline(__always)
    private static func clampByte(_ v: Double) -> UInt8 {
        UInt8(max(0, min(255, Int(v.rounded()))))
    }

    @inline(__always)
    private static func clampInt(_ v: Int, _ lo: Int, _ hi: Int) -> Int {
        min(hi, max(lo, v))
    }

    @inline(__always)
    private static func clampFloat(_ v: Float, _ lo: Float, _ hi: Float) -> Float {
        min(hi, max(lo, v))
    }
}
