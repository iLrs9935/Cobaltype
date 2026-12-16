import CobaltypeCore
import SwiftUI

/// Precision size bar inspired by dinggao.design's minimal monochrome track + sky-blue target reticle.
struct SizeComparisonBar: View {
    let originalBytes: Int
    let compressedBytes: Int
    let targetBytes: Int?
    let reachedTarget: Bool

    var body: some View {
        let maxRef = max(originalBytes, compressedBytes, targetBytes ?? 0, 1)
        let compressedFraction = min(1.0, max(0.025, Double(compressedBytes) / Double(maxRef)))
        let targetFraction = targetBytes.map { min(1.0, max(0.025, Double($0) / Double(maxRef))) }

        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(CobaltypeTheme.controlTray)
                        .frame(height: 5)

                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(reachedTarget ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.signalOrange)
                        .frame(width: width * compressedFraction, height: 5)
                        .animation(CobaltypeTheme.snapSpring, value: compressedFraction)

                    if let tf = targetFraction {
                        Rectangle()
                            .fill(CobaltypeTheme.inkPrimary.opacity(0.45))
                            .frame(width: 1.5, height: 11)
                            .offset(x: max(0, min(width - 1.5, width * tf - 0.75)))
                            .help(L("目标大小参考线"))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(height: 12)

            HStack {
                Text(L("原图 {0}", FormatHelpers.formatBytes(originalBytes)))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
                Spacer()
                if let tb = targetBytes {
                    Text(L("目标 {0}", FormatHelpers.formatBytes(tb)))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                }
            }
            .font(.system(size: 11, design: .monospaced))
            .monospacedDigit()
        }
    }
}
