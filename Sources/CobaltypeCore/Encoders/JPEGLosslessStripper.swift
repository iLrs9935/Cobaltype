import Foundation
import ImageIO

/// Losslessly strips non-essential metadata (EXIF thumbnails, GPS, XMP, comments, Photoshop IRB, MPF)
/// from JPEG files WITHOUT decoding or re-encoding DCT coefficients (zero generation loss).
/// Always preserves JFIF (`APP0`), ICC color profile (`APP2/ICC_PROFILE`), Adobe color transform (`APP14`),
/// and optionally writes a minimal 48-byte EXIF `APP1` segment when `orientation != 1` so upright display is preserved.
public enum JPEGLosslessStripper {
    public static func stripMetadata(from data: Data, orientation: UInt32) -> Data? {
        let bytes = [UInt8](data)
        let n = bytes.count
        guard n >= 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else {
            return nil
        }

        var output = Data()
        output.reserveCapacity(n)
        // SOI
        output.append(contentsOf: [0xFF, 0xD8])

        var orientationInjected = false
        var pos = 2

        while pos < n {
            // Skip fill bytes (0xFF) before marker
            if bytes[pos] != 0xFF {
                return nil
            }
            while pos < n && bytes[pos] == 0xFF {
                pos += 1
            }
            guard pos < n else { break }

            let marker = bytes[pos]
            pos += 1

            // Standalone markers without length
            if marker == 0xD9 { // EOI
                output.append(contentsOf: [0xFF, 0xD9])
                break
            }
            if marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7) {
                output.append(contentsOf: [0xFF, marker])
                continue
            }

            // SOS (Start of Scan): copy remainder verbatim up to end (handles progressive multi-scan JPEGs too!)
            if marker == 0xDA {
                if orientation != 1 && !orientationInjected {
                    output.append(makeMinimalOrientationAPP1(orientation: UInt16(orientation)))
                    orientationInjected = true
                }
                output.append(contentsOf: [0xFF, 0xDA])
                output.append(contentsOf: bytes[pos..<n])
                break
            }

            // Variable-length segment
            guard pos + 1 < n else { return nil }
            let segLen = (Int(bytes[pos]) << 8) | Int(bytes[pos + 1])
            guard segLen >= 2, pos + segLen <= n else { return nil }

            let payloadStart = pos + 2
            let payloadEnd = pos + segLen
            let keepSegment: Bool

            switch marker {
            case 0xE0: // APP0 (JFIF) — keep if small standard header, or strip JFIF thumbnail
                if payloadEnd - payloadStart >= 5,
                   bytes[payloadStart] == 0x4A, // J
                   bytes[payloadStart + 1] == 0x46, // F
                   bytes[payloadStart + 2] == 0x49, // I
                   bytes[payloadStart + 3] == 0x46, // F
                   bytes[payloadStart + 4] == 0x00,
                   segLen <= 18 {
                    keepSegment = true
                } else {
                    keepSegment = false
                }

            case 0xE2: // APP2 — ONLY keep ICC_PROFILE\0 (strip MPF, HDR gain map wrappers only if non-ICC)
                let iccHeader: [UInt8] = Array("ICC_PROFILE\0".utf8)
                if payloadEnd - payloadStart >= iccHeader.count,
                   Array(bytes[payloadStart..<(payloadStart + iccHeader.count)]) == iccHeader {
                    keepSegment = true
                } else {
                    keepSegment = false
                }

            case 0xEE: // APP14 (Adobe color transform — CRITICAL for CMYK/RGB JPEG decoding!)
                keepSegment = true

            case 0xE1: // APP1 (EXIF / XMP) — strip; inject minimal orientation tag if needed
                keepSegment = false

            case 0xE3...0xED, 0xEF, 0xFE: // Other APPn & COM comments — strip
                keepSegment = false

            default:
                // Quantization tables (DQT), Huffman tables (DHT), SOFn, DRI, DAC, etc. — MUST KEEP
                keepSegment = true
            }

            if keepSegment {
                output.append(contentsOf: [0xFF, marker])
                output.append(contentsOf: bytes[pos..<payloadEnd])
            }

            pos = payloadEnd
        }

        // Only return if genuinely smaller AND ImageIO verifies the resulting JPEG is valid
        guard output.count < data.count,
              let verifySrc = CGImageSourceCreateWithData(output as CFData, nil),
              CGImageSourceGetCount(verifySrc) > 0 else {
            return nil
        }

        return output
    }

    /// Constructs a valid 44-byte big-endian EXIF APP1 segment containing only Tag 0x0112 (Orientation).
    private static func makeMinimalOrientationAPP1(orientation: UInt16) -> Data {
        var payload = Data()
        // "Exif\0\0"
        payload.append(contentsOf: [0x45, 0x78, 0x69, 0x66, 0x00, 0x00])
        // TIFF header: Big-endian ("MM"), magic 0x002A, offset to IFD0 = 8
        payload.append(contentsOf: [0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08])
        // IFD0 entry count = 1
        payload.append(contentsOf: [0x00, 0x01])
        // Entry: Tag 0x0112 (Orientation), Type 3 (SHORT), Count 1, Value (orientation << 16 in BE)
        payload.append(contentsOf: [
            0x01, 0x12,
            0x00, 0x03,
            0x00, 0x00, 0x00, 0x01,
            UInt8((orientation >> 8) & 0xFF), UInt8(orientation & 0xFF), 0x00, 0x00
        ])
        // Next IFD offset = 0
        payload.append(contentsOf: [0x00, 0x00, 0x00, 0x00])

        let totalLen = UInt16(payload.count + 2)
        var seg = Data()
        seg.append(contentsOf: [0xFF, 0xE1, UInt8(totalLen >> 8), UInt8(totalLen & 0xFF)])
        seg.append(payload)
        return seg
    }
}
