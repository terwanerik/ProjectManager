// Renders Release/dmg-background.tiff (640x400 @1x + @2x) in the design style.
// Run from the repository root: swift scripts/release/render-dmg-background.swift
import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

struct Arrow: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.move(to: CGPoint(x: rect.maxX - 12, y: rect.midY - 12))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX - 12, y: rect.midY + 12))
        return p
    }
}

struct Background: View {
    func well(centerX: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(Color(hex: 0xF0F0F3))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color(hex: 0xDCDCE1), lineWidth: 1)
            )
            .frame(width: 184, height: 212)
            .position(x: centerX, y: 214)
    }

    var body: some View {
        ZStack {
            Color(hex: 0xF4F4F6)
            well(centerX: 170)
            well(centerX: 470)
            Arrow()
                .stroke(
                    Color(hex: 0x4350C4),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 60, height: 24)
                .position(x: 320, y: 200)
            Text("Drag Project Manager to Applications")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color(hex: 0x1D1D1F))
                .position(x: 320, y: 42)
            Text("Updates install automatically.")
                .font(.system(size: 13))
                .foregroundStyle(Color(hex: 0x5C5C63))
                .position(x: 320, y: 66)
        }
        .frame(width: 640, height: 400)
    }
}

@MainActor
func render(scale: CGFloat, to url: URL) throws {
    let renderer = ImageRenderer(content: Background())
    renderer.scale = scale
    guard let cg = renderer.cgImage else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: cg)
    // 72 dpi at 1x, 144 at 2x: Finder picks the right one via the TIFF.
    rep.size = NSSize(width: 640, height: 400)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("png failed")
    }
    try png.write(to: url)
}

@MainActor
func main() throws {
    let tmp = FileManager.default.temporaryDirectory
        .appendingPathComponent("dmg-bg-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let one = tmp.appendingPathComponent("a.png")
    let two = tmp.appendingPathComponent("a@2x.png")
    try render(scale: 1, to: one)
    try render(scale: 2, to: two)
    try FileManager.default.createDirectory(atPath: "Release", withIntermediateDirectories: true)
    let preview = URL(fileURLWithPath: "Release/dmg-background@2x.png")
    try? FileManager.default.removeItem(at: preview)
    try FileManager.default.copyItem(at: two, to: preview)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
    p.arguments = ["-cathidpicheck", one.path, two.path, "-out", "Release/dmg-background.tiff"]
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { fatalError("tiffutil failed") }
}

MainActor.assumeIsolated { try! main() }
