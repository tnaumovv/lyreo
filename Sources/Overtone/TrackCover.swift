import AppKit
import ImageIO

struct TrackCover {
    let image: CGImage
    let colors: GlowColors?

    private static let byteLimit = 12_000_000

    static func read(_ artwork: TrackArtwork) async -> TrackCover? {
        switch artwork {
        case .remote(let url):
            let request = URLRequest(url: url, timeoutInterval: 8)
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let response = response as? HTTPURLResponse, 200..<300 ~= response.statusCode,
                  !Task.isCancelled else { return nil }
            return decode(data)
        case .music(let persistentID):
            return await Task.detached(priority: .utility) {
                readMusicArtwork(persistentID)
            }.value
        }
    }

    private static func readMusicArtwork(_ persistentID: String) -> TrackCover? {
        guard let script = Bundle.main.url(forResource: "MusicArtwork", withExtension: "applescript") else {
            return nil
        }
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("lyreo-artwork-" + UUID().uuidString)
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: false,
                                      attributes: [.posixPermissions: 0o700])
            defer { try? files.removeItem(at: folder) }

            let output = folder.appendingPathComponent("cover")
            let reader = Process()
            reader.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            reader.arguments = [script.path, persistentID, output.path]
            reader.standardOutput = FileHandle.nullDevice
            reader.standardError = FileHandle.nullDevice
            try reader.run()
            reader.waitUntilExit()

            guard reader.terminationStatus == 0,
                  let size = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size <= byteLimit else { return nil }
            return decode(try Data(contentsOf: output))
        } catch {
            return nil
        }
    }

    private static func decode(_ data: Data) -> TrackCover? {
        guard !data.isEmpty, data.count <= byteLimit,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1024
              ] as CFDictionary) else { return nil }
        return TrackCover(image: image, colors: sampleColors(image))
    }

    private struct ColorSample {
        var rgb = SIMD3<Double>.zero
        var weight = 0.0

        var mean: SIMD3<Double> { rgb / weight }

        mutating func include(_ color: SIMD3<Double>, weight: Double) {
            self.rgb += color * weight
            self.weight += weight
        }
    }

    private static func sampleColors(_ image: CGImage) -> GlowColors? {
        let side = 28
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let pixelFormat = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: colorSpace, bitmapInfo: pixelFormat),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

        var buckets = Array(repeating: ColorSample(), count: 125)
        for offset in stride(from: 0, to: side * side * 4, by: 4) {
            guard pixels[offset + 3] > 200 else { continue }
            let r = Double(pixels[offset]) / 255
            let g = Double(pixels[offset + 1]) / 255
            let b = Double(pixels[offset + 2]) / 255
            let brightness = max(r, g, b)
            let chroma = brightness - min(r, g, b)
            guard brightness > 0.085 else { continue }
            let index = Int(r * 4.99) * 25 + Int(g * 4.99) * 5 + Int(b * 4.99)
            buckets[index].include(SIMD3(r, g, b), weight: (0.28 + chroma) * (0.55 + brightness))
        }

        let ranked = buckets.filter { $0.weight > 0 }.sorted { $0.weight > $1.weight }
        guard let primary = ranked.first else { return nil }
        let alternate = ranked.dropFirst().first { sample in
            let difference = sample.mean - primary.mean
            let distance = difference.x * difference.x + difference.y * difference.y + difference.z * difference.z
            return sample.weight >= primary.weight * 0.12 && distance > 0.11
        }
        return GlowColors(base: edgeColor(primary.mean, minimumBrightness: 0.68),
                          highlight: edgeColor((alternate ?? primary).mean, minimumBrightness: 0.91))
    }

    private static func edgeColor(_ rgb: SIMD3<Double>, minimumBrightness: Double) -> NSColor {
        let brightness = max(rgb.x, rgb.y, rgb.z)
        let lift = max(1, minimumBrightness / brightness)
        return NSColor(srgbRed: rgb.x * lift, green: rgb.y * lift, blue: rgb.z * lift, alpha: 1)
    }
}
