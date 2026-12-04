// Builds the Keycord app icon and writes Resources/AppIcon.icns.
// Run: swift scripts/make-icon.swift   (from the project root)
// Uses the Grok-generated artwork in design/icon/grok-keycap.jpg when present, masked to
// Apple's macOS icon grid (1024 canvas, 824 body, continuous corners). Without it, or with
// --vector, the keycap is drawn as vector art instead.
import SwiftUI
import AppKit

func rgb(_ v: UInt32) -> Color {
    Color(.sRGB, red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

struct KeycordIcon: View {
    var art: NSImage?

    var body: some View {
        ZStack {
            if let art { artBody(art) } else { vectorBody; keycap.offset(y: 28) }
        }
        .frame(width: 1024, height: 1024)
    }

    /// Full-bleed artwork, enlarged a little so the generator's corner watermark falls outside
    /// the continuous corner, then given the same rim light and drop shadow as system icons.
    func artBody(_ art: NSImage) -> some View {
        Image(nsImage: art)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .scaleEffect(1.12)
            .frame(width: 824, height: 824)
            .clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 185, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 3)
            )
            .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
    }

    var vectorBody: some View {
        ZStack {
            // Body
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [rgb(0x3f8eec), rgb(0x2a78d6), rgb(0x16469f)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(
                    // Soft light from above
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .fill(RadialGradient(colors: [.white.opacity(0.13), .clear],
                                             center: UnitPoint(x: 0.5, y: 0.0), startRadius: 0, endRadius: 620))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 3)
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
        }
    }

    var keycap: some View {
        ZStack {
            // Contact shadow on the body
            RoundedRectangle(cornerRadius: 130, style: .continuous)
                .fill(.black.opacity(0.38))
                .frame(width: 540, height: 500)
                .blur(radius: 34)
                .offset(y: 44)

            // Skirt: the sloped sides, lit from above
            RoundedRectangle(cornerRadius: 124, style: .continuous)
                .fill(LinearGradient(colors: [rgb(0xfbfcfe), rgb(0xdfe5ee), rgb(0xb4bfd0)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 568, height: 548)

            // Top face, set back and up like a sculpted cap
            RoundedRectangle(cornerRadius: 92, style: .continuous)
                .fill(LinearGradient(colors: [rgb(0xffffff), rgb(0xeef2f8)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    // Concave dish: slightly darker toward the top edge
                    RoundedRectangle(cornerRadius: 92, style: .continuous)
                        .fill(LinearGradient(colors: [rgb(0x9aa8bd).opacity(0.22), .clear],
                                             startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45)))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 92, style: .continuous)
                        .strokeBorder(rgb(0xc3ccda).opacity(0.7), lineWidth: 2)
                )
                .frame(width: 430, height: 400)
                .offset(y: -50)

            // Legend: a rising bar chart
            HStack(alignment: .bottom, spacing: 30) {
                bar(height: 96, color: rgb(0x2a78d6).opacity(0.55))
                bar(height: 160, color: rgb(0x2a78d6))
                bar(height: 232, color: rgb(0xeb6834))
            }
            .offset(y: -42)
        }
    }

    func bar(height: CGFloat, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(color)
            .frame(width: 66, height: height)
            .frame(height: 232, alignment: .bottom)
    }
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let args = CommandLine.arguments.dropFirst()
let artURL = root.appendingPathComponent("design/icon/grok-keycap.jpg")
let art = args.contains("--vector") ? nil : NSImage(contentsOf: artURL)
print(art == nil ? "vector keycap" : "artwork: design/icon/grok-keycap.jpg")
let iconset = URL(fileURLWithPath: args.first(where: { !$0.hasPrefix("--") }) ?? NSTemporaryDirectory()).appendingPathComponent("Keycord.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func png(size: CGFloat) -> Data {
    MainActor.assumeIsolated {
        let r = ImageRenderer(content: KeycordIcon(art: art))
        r.scale = size / 1024
        let cg = r.cgImage!
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
    }
}

// Each size is drawn from the vectors, not downsampled.
for (pt, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for s in scales {
        let name = s == 1 ? "icon_\(pt)x\(pt).png" : "icon_\(pt)x\(pt)@2x.png"
        try png(size: CGFloat(pt * s)).write(to: iconset.appendingPathComponent(name))
    }
}
let design = root.appendingPathComponent("design/icon")
try FileManager.default.createDirectory(at: design, withIntermediateDirectories: true)
try png(size: 1024).write(to: design.appendingPathComponent("AppIcon-1024.png"))

let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try p.run()
p.waitUntilExit()
print(p.terminationStatus == 0 ? "Resources/AppIcon.icns" : "iconutil failed")
