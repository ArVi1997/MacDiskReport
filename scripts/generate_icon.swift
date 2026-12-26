#!/usr/bin/env swift
import AppKit
import Foundation

// Génère directement un fichier AppIcon.icns haute résolution (chunks PNG natifs Apple).
let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: args[1])

func renderIconPNG(pixelSize: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        return nil
    }

    rep.size = NSSize(width: pixelSize, height: pixelSize)
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext

    let s = CGFloat(pixelSize)
    let pad = s * 0.08
    let rect = CGRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let cornerRadius = rect.width * 0.225

    // Fond squircle sombre avec dégradé
    let bgPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.13, green: 0.17, blue: 0.26, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.16, alpha: 1.0).cgColor
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Bordure subtile
    ctx.addPath(bgPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()

    // Anneau camembert coloré au centre
    let center = CGPoint(x: s / 2.0, y: s / 2.0)
    let outerR = s * 0.32
    let innerR = s * 0.16

    let slices: [(CGFloat, CGFloat, NSColor)] = [
        (0.0, 130.0, NSColor(calibratedRed: 0.16, green: 0.50, blue: 0.96, alpha: 1.0)),
        (134.0, 225.0, NSColor(calibratedRed: 0.95, green: 0.36, blue: 0.30, alpha: 1.0)),
        (229.0, 295.0, NSColor(calibratedRed: 0.18, green: 0.76, blue: 0.49, alpha: 1.0)),
        (299.0, 356.0, NSColor(calibratedRed: 0.98, green: 0.65, blue: 0.15, alpha: 1.0))
    ]

    for (startDeg, endDeg, color) in slices {
        let startRad = startDeg * .pi / 180.0
        let endRad = endDeg * .pi / 180.0
        let p = CGMutablePath()
        p.addArc(center: center, radius: outerR, startAngle: startRad, endAngle: endRad, clockwise: false)
        p.addArc(center: center, radius: innerR, startAngle: endRad, endAngle: startRad, clockwise: true)
        p.closeSubpath()

        ctx.addPath(p)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
    }

    // Disque intérieur subtil
    let innerCircle = CGRect(x: center.x - innerR * 0.72, y: center.y - innerR * 0.72, width: innerR * 1.44, height: innerR * 1.44)
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.10).cgColor)
    ctx.fillEllipse(in: innerCircle)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

// Chunks PNG officiels du format Apple ICNS (16px à 1024px @2x).
let chunksSpec: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var pngCache: [Int: Data] = [:]
var body = Data()

for (ostype, px) in chunksSpec {
    let png: Data
    if let cached = pngCache[px] {
        png = cached
    } else if let rendered = renderIconPNG(pixelSize: px) {
        pngCache[px] = rendered
        png = rendered
    } else {
        fputs("Erreur rendu \(px)px\n", stderr)
        exit(1)
    }

    body.append(contentsOf: ostype.utf8)
    appendUInt32BE(&body, UInt32(8 + png.count))
    body.append(png)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
appendUInt32BE(&icns, UInt32(8 + body.count))
icns.append(body)

try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try icns.write(to: outputURL)
