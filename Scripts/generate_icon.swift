#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates a crisp macOS squircle AppIcon.iconset (16px..1024px) using CoreGraphics.
guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(size px: Int) -> CGImage {
    let s = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: px * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS Big Sur / Sonoma / Tahoe icon inset (~10% margin for standard visual optical weight)
    let inset = s * 0.095
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.225

    // Soft drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.025), blur: s * 0.045, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
    let bgPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.addPath(bgPath)
    ctx.setFillColor(red: 0.08, green: 0.36, blue: 0.92, alpha: 1.0)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle rounded rect and draw rich studio cobalt gradient
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let gradColors = [
        CGColor(red: 0.13, green: 0.48, blue: 1, alpha: 1.0), // Top-left vibrant sky blue
        CGColor(red: 0.04, green: 0.24, blue: 0.94, alpha: 1.0), // Mid sapphire blue
        CGColor(red: 0.02, green: 0.08, blue: 0.55, alpha: 1.0)  // Bottom-right deep indigo
    ] as CFArray
    let gradient = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0.0, 0.52, 1.0])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
        end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
        options: []
    )

    // Subtle top specular glow
    let glowColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.30),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 1.0])!
    ctx.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: cardRect.midX - cardRect.width * 0.18, y: cardRect.maxY - cardRect.height * 0.12),
        startRadius: 0,
        endCenter: CGPoint(x: cardRect.midX, y: cardRect.maxY - cardRect.height * 0.15),
        endRadius: cardRect.width * 0.7,
        options: []
    )

    // A white letterpress C with an offset ice-blue impression and square registration mark.
    let center = CGPoint(x: cardRect.midX - 0.015 * s, y: cardRect.midY + 0.005 * s)
    ctx.setLineCap(.butt)
    ctx.setLineWidth(s * 0.105)
    for offset in [0.032 * s, 0.0] {
        ctx.beginPath()
        ctx.addArc(center: CGPoint(x: center.x + offset, y: center.y - offset),
                   radius: s * 0.217, startAngle: .pi / 4, endAngle: .pi * 1.75, clockwise: false)
        ctx.setStrokeColor(red: offset > 0 ? 0.26 : 1, green: offset > 0 ? 0.78 : 1, blue: 1, alpha: 1)
        ctx.strokePath()
    }
    let mark = s * 0.104
    ctx.setFillColor(red: 0.69, green: 0.94, blue: 1, alpha: 1)
    ctx.fill(CGRect(x: center.x + s * 0.16, y: center.y - mark / 2, width: mark, height: mark))

    // Subtle inner highlight border on squircle
    ctx.addPath(bgPath)
    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.22)
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()

    ctx.restoreGState()
    return ctx.makeImage()!
}

let sizes: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for item in sizes {
    let img = renderIcon(size: item.px)
    let rep = NSBitmapImageRep(cgImage: img)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode \(item.name)\n", stderr)
        exit(1)
    }
    try png.write(to: iconsetURL.appendingPathComponent(item.name))
}

print("Generated iconset at \(iconsetURL.path)")
