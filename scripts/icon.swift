// Draws Holdfast's icon, our own white hand on blue: four pictures for Brave and one .icns for the app.
// Run it only to change the icon: swift scripts/icon.swift <folder>
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

let folder = URL(filePath: CommandLine.arguments[1]), space = CGColorSpace(name: CGColorSpace.sRGB)!

/// A hand on a grid of 20, with y downwards. Small pictures get wider gaps between the fingers, or they run together.
func hand(gap: Double) -> CGPath {
    let hand = CGMutablePath(), width = 3.4 - gap
    for (x, y, height) in [(5.0, 2.6, 9.0), (8.4, 1, 10), (11.8, 1.6, 10), (15.2, 3.8, 9)] {
        hand.addRoundedRect(in: CGRect(x: x + (gap - 0.4) / 2, y: y, width: width, height: height), cornerWidth: width / 2, cornerHeight: width / 2)
    }
    let palm = CGMutablePath()
    palm.move(to: CGPoint(x: 5, y: 9.5)); palm.addLine(to: CGPoint(x: 18.2, y: 9.5)); palm.addLine(to: CGPoint(x: 18.2, y: 13))
    palm.addCurve(to: CGPoint(x: 12.2, y: 19.4), control1: CGPoint(x: 18.2, y: 17.6), control2: CGPoint(x: 15.6, y: 19.4))
    palm.addCurve(to: CGPoint(x: 5.6, y: 15.2), control1: CGPoint(x: 8.8, y: 19.4), control2: CGPoint(x: 7.2, y: 18))
    palm.addLine(to: CGPoint(x: 2.2, y: 10.8))
    palm.addCurve(to: CGPoint(x: 4.1, y: 9.5), control1: CGPoint(x: 1.4, y: 9.6), control2: CGPoint(x: 3, y: 8.4))
    palm.addLine(to: CGPoint(x: 5, y: 10.4)); palm.closeSubpath()
    return hand.union(palm)
}

/// `tile` is the blue shape's share of the picture: all of it for Brave, and macOS's own share, 824 of 1024, for the app.
func picture(_ size: Int, tile: Double) -> Data {
    let full = Double(size), side = full * tile
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: full); context.scaleBy(x: 1, y: -1)
    context.setFillColor(CGColor(colorSpace: space, components: [10 / 255, 99 / 255, 209 / 255, 1])!)
    let square = CGRect(x: (full - side) / 2, y: (full - side) / 2, width: side, height: side)
    context.addPath(RoundedRectangle(cornerRadius: side * 0.225, style: .continuous).path(in: square).cgPath); context.fillPath()
    // The hand's middle on the tile's middle. The hand reaches from 2 to 18.2 across, and from 1 to 19.4 down.
    var scale = side * (side < 40 ? 0.8 : 0.59) / 20, gap = side < 40 ? 1 : 0.4, left = full / 2 - 10.1 * scale
    // At 16 pixels each finger and each gap is exactly one pixel wide.
    if size == 16 { scale = 2 / 3.4; gap = 1.7; left = 5 - (5 + 0.65) * scale }
    context.translateBy(x: left, y: full / 2 - 10.2 * scale); context.scaleBy(x: scale, y: scale)
    context.setFillColor(CGColor(colorSpace: space, components: [1, 1, 1, 1])!); context.addPath(hand(gap: gap)); context.fillPath()
    let made = NSMutableData(), file = CGImageDestinationCreateWithData(made, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(file, context.makeImage()!, nil); precondition(CGImageDestinationFinalize(file))
    // macOS adds a block of camera data. Only the parts that make up the picture are kept.
    let png = made as Data; var clean = png.prefix(8), at = 8
    while at < png.count {
        let end = at + 12 + png[at..<at + 4].reduce(0) { $0 << 8 + Int($1) }
        if ["IHDR", "sRGB", "IDAT", "IEND"].contains(String(decoding: png[at + 4..<at + 8], as: UTF8.self)) { clean += png[at..<end] }
        at = end
    }
    return clean
}

for size in [16, 32, 48, 128] { try picture(size, tile: 1).write(to: folder.appending(path: "icon-\(size).png")) }
// An .icns is a list of pictures, each with Apple's four letters for its size, and its length. iconutil would add data of its own.
// The two oldest sizes, 16 and 32 for old screens, are left out: some readers misread them, and macOS makes them from the next ones.
func part(_ letters: String, _ data: Data) -> Data { Data(letters.utf8) + withUnsafeBytes(of: UInt32(data.count + 8).bigEndian) { Data($0) } + data }
let parts = [("ic11", 32), ("ic12", 64), ("ic07", 128), ("ic13", 256), ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024)]
try part("icns", parts.reduce(Data()) { $0 + part($1.0, picture($1.1, tile: 824 / 1024)) }).write(to: folder.appending(path: "Holdfast.icns"))
