import Foundation
import ImageIO
import zlib

/// High-efficiency pure-Swift + zlib PNG encoder & lossless chunk stripper.
/// Supports Grayscale, Grayscale+Alpha, RGB, RGBA, and 1/2/4/8-bit Indexed Palette (PLTE + tRNS),
/// adaptive per-scanline PNG filtering (None/Sub/Up/Avg/Paeth), zlib level 9 compression, and ICC profile preservation.
public enum PNGEncoder {
    private static let pngSignature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]

    /// Losslessly strips ancillary metadata chunks (tEXt, zTXt, iTXt, tIME, eXIf, iDOT, etc.)
    /// from an existing PNG bitstream while preserving color profiles (iCCP, sRGB, gAMA, cHRM, cICP) and transparency.
    public static func stripAncillaryChunks(from data: Data) -> Data? {
        let bytes = [UInt8](data)
        let n = bytes.count
        guard n > 8, Array(bytes[0..<8]) == pngSignature else {
            return nil
        }

        let keepTypes: Set<String> = [
            "IHDR", "PLTE", "IDAT", "IEND",
            "tRNS", "iCCP", "sRGB", "gAMA", "cHRM", "cICP", "pHYs"
        ]

        var out = Data()
        out.reserveCapacity(n)
        out.append(contentsOf: pngSignature)

        var pos = 8
        var sawIEND = false

        while pos + 12 <= n {
            let len = Int(readUInt32BE(bytes, at: pos))
            let chunkTotal = 12 + len
            guard len >= 0, pos + chunkTotal <= n else { return nil }

            let typeBytes = bytes[(pos + 4)..<(pos + 8)]
            let typeStr = String(bytes: typeBytes, encoding: .ascii) ?? ""

            if keepTypes.contains(typeStr) {
                out.append(contentsOf: bytes[pos..<(pos + chunkTotal)])
            }
            pos += chunkTotal
            if typeStr == "IEND" {
                sawIEND = true
                break
            }
        }

        guard sawIEND, out.count < data.count,
              let verifySrc = CGImageSourceCreateWithData(out as CFData, nil),
              CGImageSourceGetCount(verifySrc) > 0 else {
            return nil
        }
        return out
    }

    /// Losslessly encode straight RGBA8 pixels choosing the most compact exact PNG representation:
    /// - Exact indexed palette (if `exactPalette` <= 256 colors)
    /// - Grayscale (if `isGrayscale && !hasEffectiveAlpha`)
    /// - Grayscale+Alpha (if `isGrayscale && hasEffectiveAlpha`)
    /// - RGB (if `!hasEffectiveAlpha`, dropping unused alpha channel)
    /// - RGBA (fallback)
    public static func encodeLossless(
        rgbaPixels: [UInt8],
        width: Int,
        height: Int,
        hasEffectiveAlpha: Bool,
        isGrayscale: Bool,
        exactPalette: [RGBA8]?,
        iccProfileData: Data?,
        isSRGB: Bool,
        preservedTextChunks: [PNGTextChunk] = []
    ) -> Data? {
        var candidates: [Data] = []

        // Candidate 1: Exact palette PNG if <= 256 unique colors
        if let palette = exactPalette, !palette.isEmpty, palette.count <= 256 {
            var colorMap = [UInt32: UInt8](minimumCapacity: palette.count)
            for (idx, c) in palette.enumerated() {
                colorMap[c.packed] = UInt8(idx)
            }
            let pixelCount = width * height
            var indices = [UInt8](repeating: 0, count: pixelCount)
            rgbaPixels.withUnsafeBufferPointer { src in
                for p in 0..<pixelCount {
                    let base = p * 4
                    let a = src[base + 3]
                    let packed: UInt32 = (a == 0)
                        ? 0
                        : ((UInt32(src[base]) << 24) | (UInt32(src[base + 1]) << 16) | (UInt32(src[base + 2]) << 8) | UInt32(a))
                    indices[p] = colorMap[packed] ?? 0
                }
            }
            if let indexedPNG = encodeIndexed(
                indices: indices,
                palette: palette,
                width: width,
                height: height,
                iccProfileData: iccProfileData,
                isSRGB: isSRGB,
                preservedTextChunks: preservedTextChunks
            ) {
                candidates.append(indexedPNG)
            }
        }

        // Candidate 2: Optimal direct color type (Gray / GrayA / RGB / RGBA)
        let directColorType: UInt8
        let bpp: Int
        if isGrayscale {
            directColorType = hasEffectiveAlpha ? 4 : 0
            bpp = hasEffectiveAlpha ? 2 : 1
        } else {
            directColorType = hasEffectiveAlpha ? 6 : 2
            bpp = hasEffectiveAlpha ? 4 : 3
        }

        let rowBytes = width * bpp
        var packed = [UInt8](repeating: 0, count: height * rowBytes)
        rgbaPixels.withUnsafeBufferPointer { src in
            packed.withUnsafeMutableBufferPointer { dst in
                let pixelCount = width * height
                switch directColorType {
                case 0: // Gray
                    for p in 0..<pixelCount {
                        dst[p] = src[p * 4]
                    }
                case 4: // Gray + Alpha
                    for p in 0..<pixelCount {
                        let a = src[p * 4 + 3]
                        dst[p * 2] = (a == 0) ? 0 : src[p * 4]
                        dst[p * 2 + 1] = a
                    }
                case 2: // RGB
                    for p in 0..<pixelCount {
                        let s = p * 4
                        let d = p * 3
                        dst[d] = src[s]
                        dst[d + 1] = src[s + 1]
                        dst[d + 2] = src[s + 2]
                    }
                default: // RGBA (zero out RGB on fully transparent pixels to boost deflate ratio!)
                    for p in 0..<pixelCount {
                        let s = p * 4
                        let a = src[s + 3]
                        if a == 0 {
                            dst[s] = 0
                            dst[s + 1] = 0
                            dst[s + 2] = 0
                            dst[s + 3] = 0
                        } else {
                            dst[s] = src[s]
                            dst[s + 1] = src[s + 1]
                            dst[s + 2] = src[s + 2]
                            dst[s + 3] = a
                        }
                    }
                }
            }
        }

        if let directPNG = encodeRaw(
            scanlines: packed,
            width: width,
            height: height,
            bitDepth: 8,
            colorType: directColorType,
            bytesPerPixel: bpp,
            palette: nil,
            iccProfileData: iccProfileData,
            isSRGB: isSRGB,
            tryNoneFilterAlternative: false,
            preservedTextChunks: preservedTextChunks
        ) {
            candidates.append(directPNG)
        }

        return candidates.min(by: { $0.count < $1.count })
    }

    /// Encode an indexed-color PNG (PLTE + optional trimmed tRNS) with automatic 1/2/4/8-bit packing.
    public static func encodeIndexed(
        indices: [UInt8],
        palette: [RGBA8],
        width: Int,
        height: Int,
        iccProfileData: Data?,
        isSRGB: Bool,
        preservedTextChunks: [PNGTextChunk] = []
    ) -> Data? {
        guard !palette.isEmpty, palette.count <= 256 else { return nil }

        let bitDepth: UInt8
        if palette.count <= 2 {
            bitDepth = 1
        } else if palette.count <= 4 {
            bitDepth = 2
        } else if palette.count <= 16 {
            bitDepth = 4
        } else {
            bitDepth = 8
        }

        let scanlines: [UInt8]
        if bitDepth == 8 {
            scanlines = indices
        } else {
            let pixelsPerByte = 8 / Int(bitDepth)
            let rowBytes = (width + pixelsPerByte - 1) / pixelsPerByte
            let shiftStep = Int(bitDepth)
            let mask = UInt8((1 << shiftStep) - 1)
            var packed = [UInt8](repeating: 0, count: height * rowBytes)
            indices.withUnsafeBufferPointer { src in
                packed.withUnsafeMutableBufferPointer { dst in
                    for y in 0..<height {
                        let srcRow = y * width
                        let dstRow = y * rowBytes
                        for x in 0..<width {
                            let val = src[srcRow + x] & mask
                            let byteIdx = dstRow + (x / pixelsPerByte)
                            let bitShift = 8 - shiftStep - (x % pixelsPerByte) * shiftStep
                            dst[byteIdx] |= (val << bitShift)
                        }
                    }
                }
            }
            scanlines = packed
        }

        return encodeRaw(
            scanlines: scanlines,
            width: width,
            height: height,
            bitDepth: bitDepth,
            colorType: 3,
            bytesPerPixel: 1,
            palette: palette,
            iccProfileData: iccProfileData,
            isSRGB: isSRGB,
            tryNoneFilterAlternative: true,
            preservedTextChunks: preservedTextChunks
        )
    }

    // MARK: - Core PNG Assembly

    private static func encodeRaw(
        scanlines: [UInt8],
        width: Int,
        height: Int,
        bitDepth: UInt8,
        colorType: UInt8,
        bytesPerPixel: Int,
        palette: [RGBA8]?,
        iccProfileData: Data?,
        isSRGB: Bool,
        tryNoneFilterAlternative: Bool,
        preservedTextChunks: [PNGTextChunk] = []
    ) -> Data? {
        let rowBytes = scanlines.count / max(height, 1)
        guard rowBytes * height == scanlines.count else { return nil }

        // Build filtered stream(s) and pick smallest zlib-compressed IDAT payload.
        let idatCompressed: Data
        if colorType == 3 {
            // For indexed PNGs, Filter-None is almost always best, but testing adaptive filters on 8-bit indexed can help gradients.
            let noneStream = buildNoneFiltered(scanlines: scanlines, height: height, rowBytes: rowBytes)
            guard var bestCompressed = zlibCompress(noneStream, strategy: Z_DEFAULT_STRATEGY) else { return nil }
            if bitDepth == 8 && tryNoneFilterAlternative {
                let adaptiveStream = buildAdaptiveFiltered(
                    scanlines: scanlines,
                    height: height,
                    rowBytes: rowBytes,
                    bpp: 1
                )
                if let alt = zlibCompress(adaptiveStream, strategy: Z_FILTERED), alt.count < bestCompressed.count {
                    bestCompressed = alt
                }
            }
            idatCompressed = bestCompressed
        } else {
            let adaptiveStream = buildAdaptiveFiltered(
                scanlines: scanlines,
                height: height,
                rowBytes: rowBytes,
                bpp: bytesPerPixel
            )
            guard let compDefault = zlibCompress(adaptiveStream, strategy: Z_DEFAULT_STRATEGY) else { return nil }
            if let compFiltered = zlibCompress(adaptiveStream, strategy: Z_FILTERED), compFiltered.count < compDefault.count {
                idatCompressed = compFiltered
            } else {
                idatCompressed = compDefault
            }
        }

        var png = Data()
        png.reserveCapacity(idatCompressed.count + 2048)
        png.append(contentsOf: pngSignature)

        // IHDR
        var ihdr = Data(capacity: 13)
        appendUInt32BE(UInt32(width), to: &ihdr)
        appendUInt32BE(UInt32(height), to: &ihdr)
        ihdr.append(bitDepth)
        ihdr.append(colorType)
        ihdr.append(0) // compression: deflate
        ihdr.append(0) // filter: adaptive
        ihdr.append(0) // interlace: none
        appendChunk(type: "IHDR", payload: ihdr, to: &png)

        // Color profile chunk: prefer tiny 1-byte sRGB chunk for standard sRGB; embed compressed iCCP for P3/AdobeRGB/etc.
        if isSRGB {
            appendChunk(type: "sRGB", payload: Data([0]), to: &png)
        } else if let icc = iccProfileData, !icc.isEmpty,
                  let compressedICC = zlibCompress([UInt8](icc), strategy: Z_DEFAULT_STRATEGY) {
            var iccp = Data()
            iccp.append(contentsOf: "ICC".utf8)
            iccp.append(0) // null separator
            iccp.append(0) // compression method 0 (zlib)
            iccp.append(compressedICC)
            appendChunk(type: "iCCP", payload: iccp, to: &png)
        }

        // PLTE & trimmed tRNS
        if let palette {
            var plte = Data(capacity: palette.count * 3)
            for c in palette {
                plte.append(c.r)
                plte.append(c.g)
                plte.append(c.b)
            }
            appendChunk(type: "PLTE", payload: plte, to: &png)

            // Find last non-opaque entry
            if let lastTranslucentIdx = palette.lastIndex(where: { $0.a < 255 }) {
                var trns = Data(capacity: lastTranslucentIdx + 1)
                for i in 0...lastTranslucentIdx {
                    trns.append(palette[i].a)
                }
                appendChunk(type: "tRNS", payload: trns, to: &png)
            }
        }

        // IDAT
        appendChunk(type: "IDAT", payload: idatCompressed, to: &png)

        // Optional provenance/copyright PNG text chunks (UTF-8 safe iTXt)
        for chunk in preservedTextChunks where !chunk.keyword.isEmpty {
            var payload = Data()
            payload.append(contentsOf: chunk.keyword.prefix(79).utf8)
            payload.append(0) // null terminator after keyword
            payload.append(0) // uncompressed UTF-8 iTXt
            payload.append(0) // compression method 0
            if let lang = chunk.languageTag {
                payload.append(contentsOf: lang.utf8)
            }
            payload.append(0) // null after language tag
            if let trans = chunk.translatedKeyword {
                payload.append(contentsOf: trans.utf8)
            }
            payload.append(0) // null after translated keyword
            payload.append(contentsOf: chunk.text.utf8)
            appendChunk(type: "iTXt", payload: payload, to: &png)
        }

        // IEND
        appendChunk(type: "IEND", payload: Data(), to: &png)

        return png
    }

    private static func buildNoneFiltered(scanlines: [UInt8], height: Int, rowBytes: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: height * (rowBytes + 1))
        scanlines.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for y in 0..<height {
                    let dstOffset = y * (rowBytes + 1)
                    dst[dstOffset] = 0
                    memcpy(dst.baseAddress!.advanced(by: dstOffset + 1), src.baseAddress!.advanced(by: y * rowBytes), rowBytes)
                }
            }
        }
        return out
    }

    /// Adaptive per-row PNG filtering selecting among None (0), Sub (1), Up (2), Average (3), Paeth (4)
    /// using minimum sum of absolute signed deltas (standard libpng/optipng heuristic).
    private static func buildAdaptiveFiltered(
        scanlines: [UInt8],
        height: Int,
        rowBytes: Int,
        bpp: Int
    ) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: height * (rowBytes + 1))
        var candSub = [UInt8](repeating: 0, count: rowBytes)
        var candUp = [UInt8](repeating: 0, count: rowBytes)
        var candAvg = [UInt8](repeating: 0, count: rowBytes)
        var candPaeth = [UInt8](repeating: 0, count: rowBytes)

        scanlines.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for y in 0..<height {
                    let rowBase = y * rowBytes
                    let prevBase = (y - 1) * rowBytes
                    let hasPrev = y > 0

                    var sadNone = 0
                    var sadSub = 0
                    var sadUp = 0
                    var sadAvg = 0
                    var sadPaeth = 0

                    for x in 0..<rowBytes {
                        let raw = src[rowBase + x]
                        let left: UInt8 = (x >= bpp) ? src[rowBase + x - bpp] : 0
                        let up: UInt8 = hasPrev ? src[prevBase + x] : 0
                        let upLeft: UInt8 = (hasPrev && x >= bpp) ? src[prevBase + x - bpp] : 0

                        // Filter 0: None
                        sadNone += absSignedByte(raw)

                        // Filter 1: Sub
                        let fSub = raw &- left
                        candSub[x] = fSub
                        sadSub += absSignedByte(fSub)

                        // Filter 2: Up
                        let fUp = raw &- up
                        candUp[x] = fUp
                        sadUp += absSignedByte(fUp)

                        // Filter 3: Average
                        let avg = UInt8((Int(left) + Int(up)) >> 1)
                        let fAvg = raw &- avg
                        candAvg[x] = fAvg
                        sadAvg += absSignedByte(fAvg)

                        // Filter 4: Paeth
                        let p = paethPredictor(Int(left), Int(up), Int(upLeft))
                        let fPaeth = raw &- p
                        candPaeth[x] = fPaeth
                        sadPaeth += absSignedByte(fPaeth)
                    }

                    let dstOffset = y * (rowBytes + 1)
                    var bestFilter: UInt8 = 0
                    var bestSAD = sadNone

                    if sadSub < bestSAD { bestSAD = sadSub; bestFilter = 1 }
                    if sadUp < bestSAD { bestSAD = sadUp; bestFilter = 2 }
                    if sadAvg < bestSAD { bestSAD = sadAvg; bestFilter = 3 }
                    if sadPaeth < bestSAD { bestFilter = 4 }

                    dst[dstOffset] = bestFilter
                    let dstRowPtr = dst.baseAddress!.advanced(by: dstOffset + 1)

                    switch bestFilter {
                    case 0:
                        memcpy(dstRowPtr, src.baseAddress!.advanced(by: rowBase), rowBytes)
                    case 1:
                        candSub.withUnsafeBufferPointer { _ = memcpy(dstRowPtr, $0.baseAddress!, rowBytes) }
                    case 2:
                        candUp.withUnsafeBufferPointer { _ = memcpy(dstRowPtr, $0.baseAddress!, rowBytes) }
                    case 3:
                        candAvg.withUnsafeBufferPointer { _ = memcpy(dstRowPtr, $0.baseAddress!, rowBytes) }
                    default:
                        candPaeth.withUnsafeBufferPointer { _ = memcpy(dstRowPtr, $0.baseAddress!, rowBytes) }
                    }
                }
            }
        }
        return out
    }

    @inline(__always)
    private static func absSignedByte(_ b: UInt8) -> Int {
        let s = Int(Int8(bitPattern: b))
        return s < 0 ? -s : s
    }

    @inline(__always)
    private static func paethPredictor(_ a: Int, _ b: Int, _ c: Int) -> UInt8 {
        let p = a + b - c
        let pa = abs(p - a)
        let pb = abs(p - b)
        let pc = abs(p - c)
        if pa <= pb && pa <= pc { return UInt8(a) }
        if pb <= pc { return UInt8(b) }
        return UInt8(c)
    }

    private static func zlibCompress(_ input: [UInt8], strategy: Int32) -> Data? {
        var stream = z_stream()
        let initStatus = deflateInit2_(
            &stream,
            Z_BEST_COMPRESSION,
            Z_DEFLATED,
            15, // standard zlib wrapper for PNG IDAT / iCCP
            9,  // max memory level for better compression ratio
            strategy,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else { return nil }
        defer { deflateEnd(&stream) }

        let bound = Int(deflateBound(&stream, uLong(input.count)))
        var output = Data(count: max(bound, 64))

        let finalSize: Int? = input.withUnsafeBytes { srcRaw in
            output.withUnsafeMutableBytes { dstRaw in
                guard let srcBase = srcRaw.bindMemory(to: Bytef.self).baseAddress,
                      let dstBase = dstRaw.bindMemory(to: Bytef.self).baseAddress else {
                    return nil
                }
                stream.next_in = UnsafeMutablePointer(mutating: srcBase)
                stream.avail_in = uInt(input.count)
                stream.next_out = dstBase
                stream.avail_out = uInt(dstRaw.count)

                let res = deflate(&stream, Z_FINISH)
                guard res == Z_STREAM_END else { return nil }
                return Int(stream.total_out)
            }
        }

        guard let size = finalSize else { return nil }
        output.count = size
        return output
    }

    private static func appendChunk(type: String, payload: Data, to data: inout Data) {
        let typeBytes = Array(type.utf8)
        precondition(typeBytes.count == 4)
        appendUInt32BE(UInt32(payload.count), to: &data)
        data.append(contentsOf: typeBytes)
        data.append(payload)

        var crc = crc32(0, nil, 0)
        crc = typeBytes.withUnsafeBufferPointer { ptr in
            crc32(crc, ptr.baseAddress, uInt(4))
        }
        if !payload.isEmpty {
            crc = payload.withUnsafeBytes { raw in
                crc32(crc, raw.bindMemory(to: Bytef.self).baseAddress, uInt(payload.count))
            }
        }
        appendUInt32BE(UInt32(crc & 0xFFFF_FFFF), to: &data)
    }

    @inline(__always)
    private static func appendUInt32BE(_ value: UInt32, to data: inout Data) {
        data.append(UInt8((value >> 24) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8(value & 0xFF))
    }

    @inline(__always)
    private static func readUInt32BE(_ bytes: [UInt8], at idx: Int) -> UInt32 {
        (UInt32(bytes[idx]) << 24)
            | (UInt32(bytes[idx + 1]) << 16)
            | (UInt32(bytes[idx + 2]) << 8)
            | UInt32(bytes[idx + 3])
    }
}
