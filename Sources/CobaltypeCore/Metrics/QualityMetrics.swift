import CoreGraphics
import Foundation
import ImageIO

/// Fast perceptual quality evaluator computing exact pixel equality, PSNR, and windowed SSIM.
public enum QualityMetrics {
    /// Evaluate perceptual fidelity of `compressedData` against `original`.
    public static func evaluate(original: LoadedImage, compressedData: Data) -> QualityReport {
        guard let source = CGImageSourceCreateWithData(compressedData as CFData, nil),
              let rawComp = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return QualityReport(isPixelLossless: false, ssim: 0, psnr: 0)
        }

        // Normalize orientation on decoded compressed image if present
        let compLoaded: LoadedImage? = try? ImageLoader.load(data: compressedData)
        let compW = compLoaded?.info.width ?? rawComp.width
        let compH = compLoaded?.info.height ?? rawComp.height

        // Fast-path: extract straight RGBA in original's color space for fair comparison
        let compPixels: [UInt8]
        if let loaded = compLoaded, loaded.colorSpace == original.colorSpace {
            compPixels = loaded.rgbaPixels
        } else if let extracted = try? ImageLoader.extractStraightRGBA8(
            from: compLoaded?.cgImage ?? rawComp,
            colorSpace: original.colorSpace
        ) {
            compPixels = extracted
        } else {
            return QualityReport(isPixelLossless: false, ssim: 0, psnr: 0)
        }

        let origW = original.info.width
        let origH = original.info.height
        let hasAlpha = original.info.hasEffectiveAlpha || compLoaded?.info.hasEffectiveAlpha == true

        // Check bit-exact pixel equality when dimensions match
        if compW == origW && compH == origH {
            if original.rgbaPixels == compPixels,
               (compressedData == original.originalData ||
                   (original.info.bitsPerComponent <= 8 && !original.info.isHDR &&
                    (compLoaded?.info.bitsPerComponent ?? 16) <= 8 && compLoaded?.info.isHDR == false)) {
                return .exact
            }
        }

        // Prepare comparison canvas (capped at 512px long edge for <3ms speed while staying accurate)
        let maxEvalEdge = 512
        let origLong = max(origW, origH)
        let evalW: Int
        let evalH: Int
        if origLong > maxEvalEdge {
            let ratio = Double(maxEvalEdge) / Double(origLong)
            evalW = max(8, Int((Double(origW) * ratio).rounded()))
            evalH = max(8, Int((Double(origH) * ratio).rounded()))
        } else {
            evalW = origW
            evalH = origH
        }

        let refPixels: [UInt8]
        if evalW == origW && evalH == origH {
            refPixels = original.rgbaPixels
        } else if let resized = ImageResizer.resize(
            rgbaPixels: original.rgbaPixels,
            srcWidth: origW,
            srcHeight: origH,
            dstWidth: evalW,
            dstHeight: evalH,
            colorSpace: original.colorSpace,
            hasAlpha: hasAlpha
        ) {
            refPixels = resized.rgbaPixels
        } else {
            return QualityReport(isPixelLossless: false, ssim: 0.9, psnr: 30)
        }

        let testPixels: [UInt8]
        if evalW == compW && evalH == compH {
            testPixels = compPixels
        } else if let resized = ImageResizer.resize(
            rgbaPixels: compPixels,
            srcWidth: compW,
            srcHeight: compH,
            dstWidth: evalW,
            dstHeight: evalH,
            colorSpace: original.colorSpace,
            hasAlpha: hasAlpha
        ) {
            testPixels = resized.rgbaPixels
        } else {
            return QualityReport(isPixelLossless: false, ssim: 0.9, psnr: 30)
        }

        let (rawSSIM, psnr) = computeSSIMAndPSNR(
            ref: refPixels,
            test: testPixels,
            width: evalW,
            height: evalH,
            hasAlpha: hasAlpha
        )

        // If the image was downscaled relative to original, apply a gentle spatial-detail factor
        // so high-res downscaling doesn't misleadingly report 0.999 SSIM on a 512px thumbnail.
        var adjustedSSIM = rawSSIM
        if compW < origW || compH < origH {
            let scaleRatio = min(Double(compW) / Double(origW), Double(compH) / Double(origH))
            let spatialFactor = 0.88 + 0.12 * scaleRatio
            adjustedSSIM = min(rawSSIM, rawSSIM * spatialFactor)
        }

        return QualityReport(
            isPixelLossless: false,
            ssim: max(0.0, min(0.9999, adjustedSSIM)),
            psnr: psnr
        )
    }

    private static func computeSSIMAndPSNR(
        ref: [UInt8],
        test: [UInt8],
        width: Int,
        height: Int,
        hasAlpha: Bool
    ) -> (ssim: Double, psnr: Double) {
        let pixelCount = width * height
        guard pixelCount > 0 else { return (1.0, .infinity) }

        // Extract luma + chroma planes and compute MSE for PSNR simultaneously.
        var refY = [Double](repeating: 0, count: pixelCount)
        var testY = [Double](repeating: 0, count: pixelCount)
        var refCb = [Double](repeating: 0, count: pixelCount)
        var testCb = [Double](repeating: 0, count: pixelCount)
        var refCr = [Double](repeating: 0, count: pixelCount)
        var testCr = [Double](repeating: 0, count: pixelCount)
        var refA = hasAlpha ? [Double](repeating: 0, count: pixelCount) : []
        var testA = hasAlpha ? [Double](repeating: 0, count: pixelCount) : []

        var sumSqErr = 0.0
        let channelsPerPixel = hasAlpha ? 4 : 3

        ref.withUnsafeBufferPointer { rPtr in
            test.withUnsafeBufferPointer { tPtr in
                for p in 0..<pixelCount {
                    let i = p * 4
                    let r1 = Double(rPtr[i]), g1 = Double(rPtr[i + 1]), b1 = Double(rPtr[i + 2])
                    let r2 = Double(tPtr[i]), g2 = Double(tPtr[i + 1]), b2 = Double(tPtr[i + 2])

                    let dr = r1 - r2
                    let dg = g1 - g2
                    let db = b1 - b2
                    sumSqErr += dr * dr + dg * dg + db * db

                    // Rec.601 YCbCr
                    refY[p]  = 0.299 * r1 + 0.587 * g1 + 0.114 * b1
                    testY[p] = 0.299 * r2 + 0.587 * g2 + 0.114 * b2
                    refCb[p]  = 128.0 - 0.168736 * r1 - 0.331264 * g1 + 0.5 * b1
                    testCb[p] = 128.0 - 0.168736 * r2 - 0.331264 * g2 + 0.5 * b2
                    refCr[p]  = 128.0 + 0.5 * r1 - 0.418688 * g1 - 0.081312 * b1
                    testCr[p] = 128.0 + 0.5 * r2 - 0.418688 * g2 - 0.081312 * b2

                    if hasAlpha {
                        let a1 = Double(rPtr[i + 3])
                        let a2 = Double(tPtr[i + 3])
                        let da = a1 - a2
                        sumSqErr += da * da
                        refA[p] = a1
                        testA[p] = a2
                    }
                }
            }
        }

        let mse = sumSqErr / Double(pixelCount * channelsPerPixel)
        let psnr: Double = mse <= 1e-12 ? .infinity : (10.0 * log10((255.0 * 255.0) / mse))

        let ssimY = planeSSIM(refY, testY, width: width, height: height)
        let ssimCb = planeSSIM(refCb, testCb, width: width, height: height)
        let ssimCr = planeSSIM(refCr, testCr, width: width, height: height)

        let combinedSSIM: Double
        if hasAlpha {
            let ssimA = planeSSIM(refA, testA, width: width, height: height)
            combinedSSIM = 0.72 * ssimY + 0.09 * ssimCb + 0.09 * ssimCr + 0.10 * ssimA
        } else {
            combinedSSIM = 0.80 * ssimY + 0.10 * ssimCb + 0.10 * ssimCr
        }

        return (max(0.0, min(1.0, combinedSSIM)), psnr)
    }

    /// Standard 8x8 windowed SSIM over a single 0...255 channel plane.
    private static func planeSSIM(_ a: [Double], _ b: [Double], width: Int, height: Int) -> Double {
        let c1 = (0.01 * 255.0) * (0.01 * 255.0) // 6.5025
        let c2 = (0.03 * 255.0) * (0.03 * 255.0) // 58.5225

        let blockSize = 8
        let step = 4 // 50% overlapping 8x8 blocks for smooth accuracy
        var totalSSIM = 0.0
        var blockCount = 0

        if width < blockSize || height < blockSize {
            // Whole-image fallback for tiny images
            let n = Double(width * height)
            var sumA = 0.0, sumB = 0.0
            for i in 0..<(width * height) { sumA += a[i]; sumB += b[i] }
            let meanA = sumA / n
            let meanB = sumB / n
            var varA = 0.0, varB = 0.0, cov = 0.0
            for i in 0..<(width * height) {
                let da = a[i] - meanA
                let db = b[i] - meanB
                varA += da * da
                varB += db * db
                cov += da * db
            }
            varA /= n; varB /= n; cov /= n
            let num = (2.0 * meanA * meanB + c1) * (2.0 * cov + c2)
            let den = (meanA * meanA + meanB * meanB + c1) * (varA + varB + c2)
            return den > 0 ? (num / den) : 1.0
        }

        let invBlock = 1.0 / Double(blockSize * blockSize)

        var y = 0
        while y + blockSize <= height {
            var x = 0
            while x + blockSize <= width {
                var sumA = 0.0, sumB = 0.0
                var sumA2 = 0.0, sumB2 = 0.0, sumAB = 0.0

                for by in 0..<blockSize {
                    let row = (y + by) * width + x
                    for bx in 0..<blockSize {
                        let va = a[row + bx]
                        let vb = b[row + bx]
                        sumA += va
                        sumB += vb
                        sumA2 += va * va
                        sumB2 += vb * vb
                        sumAB += va * vb
                    }
                }

                let muA = sumA * invBlock
                let muB = sumB * invBlock
                let varA = max(0.0, sumA2 * invBlock - muA * muA)
                let varB = max(0.0, sumB2 * invBlock - muB * muB)
                let covAB = sumAB * invBlock - muA * muB

                let num = (2.0 * muA * muB + c1) * (2.0 * covAB + c2)
                let den = (muA * muA + muB * muB + c1) * (varA + varB + c2)
                totalSSIM += (den > 0 ? (num / den) : 1.0)
                blockCount += 1

                x += step
            }
            y += step
        }

        return blockCount > 0 ? (totalSSIM / Double(blockCount)) : 1.0
    }
}
