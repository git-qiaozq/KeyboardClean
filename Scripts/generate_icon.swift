#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let fileManager = FileManager.default
let projectRoot = URL(fileURLWithPath: fileManager.currentDirectoryPath)
let resourcesDir = projectRoot.appendingPathComponent("Resources", isDirectory: true)
let iconsetDir = resourcesDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icnsOutput = resourcesDir.appendingPathComponent("AppIcon.icns")

try? fileManager.removeItem(at: iconsetDir)
try fileManager.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data? {
    let size = CGFloat(pixelSize)
    guard let bitmap = NSBitmapImageRep(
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
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
    NSGraphicsContext.current = context
    let cg = context.cgContext

    // Transparent canvas
    cg.clear(CGRect(x: 0, y: 0, width: size, height: size))

    // macOS Squircle background (Deep PROLED Obsidian gradient)
    let inset = size * 0.08
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = rect.width * 0.225
    let bgPath = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

    bgPath.addClip()
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.04, green: 0.06, blue: 0.11, alpha: 1.0),
        CGColor(red: 0.01, green: 0.01, blue: 0.02, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(
            gradient,
            start: CGPoint(x: size * 0.5, y: size - inset),
            end: CGPoint(x: size * 0.5, y: inset),
            options: []
        )
    }

    // Subtle cyan/blue border glow
    NSColor(calibratedRed: 0.22, green: 0.65, blue: 0.98, alpha: 0.45).setStroke()
    bgPath.lineWidth = max(2.0, size * 0.022)
    bgPath.stroke()

    // Draw stylized keyboard body
    let kbWidth = rect.width * 0.68
    let kbHeight = rect.height * 0.36
    let kbRect = CGRect(
        x: (size - kbWidth) / 2.0,
        y: size * 0.24,
        width: kbWidth,
        height: kbHeight
    )
    let kbPath = NSBezierPath(roundedRect: kbRect, xRadius: size * 0.045, yRadius: size * 0.045)
    NSColor(calibratedRed: 0.11, green: 0.14, blue: 0.20, alpha: 0.95).setFill()
    kbPath.fill()
    NSColor(calibratedRed: 0.35, green: 0.72, blue: 1.0, alpha: 0.75).setStroke()
    kbPath.lineWidth = max(1.5, size * 0.018)
    kbPath.stroke()

    // Keycaps rows
    NSColor(calibratedRed: 0.72, green: 0.88, blue: 1.0, alpha: 0.9).setFill()
    let cols = 5
    let padX = kbWidth * 0.10
    let gapX = kbWidth * 0.045
    let keyW = (kbWidth - padX * 2 - gapX * CGFloat(cols - 1)) / CGFloat(cols)
    let keyH = kbHeight * 0.19

    for row in 0..<2 {
        let y = kbRect.maxY - kbHeight * (0.31 + CGFloat(row) * 0.27)
        for col in 0..<cols {
            let x = kbRect.minX + padX + CGFloat(col) * (keyW + gapX)
            let kPath = NSBezierPath(
                roundedRect: CGRect(x: x, y: y, width: keyW, height: keyH),
                xRadius: size * 0.012,
                yRadius: size * 0.012
            )
            kPath.fill()
        }
    }
    // Spacebar
    let spaceW = kbWidth * 0.48
    let spaceRect = CGRect(
        x: (size - spaceW) / 2.0,
        y: kbRect.minY + kbHeight * 0.13,
        width: spaceW,
        height: keyH
    )
    NSBezierPath(roundedRect: spaceRect, xRadius: size * 0.012, yRadius: size * 0.012).fill()

    // Draw Lock emblem above keyboard
    let lockBodyW = size * 0.19
    let lockBodyH = size * 0.145
    let lockBodyRect = CGRect(
        x: (size - lockBodyW) / 2.0,
        y: size * 0.64,
        width: lockBodyW,
        height: lockBodyH
    )
    let shackleW = lockBodyW * 0.58
    let shackleH = lockBodyH * 0.68
    let shacklePath = NSBezierPath()
    let centerX = size / 2.0
    let shackleBottomY = lockBodyRect.maxY - size * 0.01
    shacklePath.move(to: CGPoint(x: centerX - shackleW / 2.0, y: shackleBottomY))
    shacklePath.line(to: CGPoint(x: centerX - shackleW / 2.0, y: shackleBottomY + shackleH * 0.45))
    shacklePath.appendArc(
        withCenter: CGPoint(x: centerX, y: shackleBottomY + shackleH * 0.45),
        radius: shackleW / 2.0,
        startAngle: 180,
        endAngle: 0,
        clockwise: true
    )
    shacklePath.line(to: CGPoint(x: centerX + shackleW / 2.0, y: shackleBottomY))
    NSColor(calibratedRed: 0.25, green: 0.78, blue: 1.0, alpha: 1.0).setStroke()
    shacklePath.lineWidth = max(2.0, size * 0.028)
    shacklePath.lineCapStyle = .round
    shacklePath.stroke()

    let lockBodyPath = NSBezierPath(
        roundedRect: lockBodyRect,
        xRadius: size * 0.032,
        yRadius: size * 0.032
    )
    NSColor(calibratedRed: 0.15, green: 0.65, blue: 0.98, alpha: 1.0).setFill()
    lockBodyPath.fill()

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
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

for (filename, px) in specs {
    guard let data = renderIcon(pixelSize: px) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    try data.write(to: iconsetDir.appendingPathComponent(filename))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsOutput.path]
try proc.run()
proc.waitUntilExit()

try? fileManager.removeItem(at: iconsetDir)
if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
print("Generated \(icnsOutput.path)")
