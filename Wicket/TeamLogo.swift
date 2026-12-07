import AppKit
import SwiftUI

/// Downloads team images from Cricbuzz once and keeps them on disk.
/// Cricbuzz serves a plain-text placeholder for teams without artwork;
/// those are detected and replaced with an initials badge.
@MainActor
@Observable
final class LogoCache {
    static let shared = LogoCache()

    /// `nil` value = no usable logo (placeholder or failed); missing key = not loaded yet.
    private(set) var images: [Int: NSImage?] = [:]
    @ObservationIgnored private var inFlight: Set<Int> = []

    @ObservationIgnored private let dir: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("Wicket/logos", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func image(for imageId: Int) -> NSImage?? {
        if let cached = images[imageId] { return .some(cached) }
        load(imageId)
        return nil
    }

    private func load(_ imageId: Int) {
        guard !inFlight.contains(imageId) else { return }
        inFlight.insert(imageId)
        let file = dir.appendingPathComponent("\(imageId).png")
        let marker = dir.appendingPathComponent("\(imageId).none")

        Task {
            defer { inFlight.remove(imageId) }
            if FileManager.default.fileExists(atPath: marker.path) {
                images[imageId] = .some(nil)
                return
            }
            if let img = NSImage(contentsOf: file) {
                images[imageId] = img
                return
            }
            let url = URL(string: "https://static.cricbuzz.com/a/img/v1/72x72/i1/c\(imageId)/i.jpg")!
            guard let (data, resp) = try? await URLSession.shared.data(from: url),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let img = NSImage(data: data)
            else {
                images[imageId] = .some(nil)   // try again next launch
                return
            }
            if Self.isPlaceholder(img) {
                FileManager.default.createFile(atPath: marker.path, contents: nil)
                images[imageId] = .some(nil)
            } else {
                try? data.write(to: file)
                images[imageId] = img
            }
        }
    }

    /// Placeholders are mostly white with a little text; real flags and logos are not.
    nonisolated static func isPlaceholder(_ img: NSImage) -> Bool {
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return false }
        var white = 0, total = 0
        for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
            for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                total += 1
                if c.redComponent > 0.92, c.greenComponent > 0.92, c.blueComponent > 0.92 { white += 1 }
            }
        }
        return total > 0 && Double(white) / Double(total) >= 0.72
    }
}

/// A team's flag or logo in a circle, or an initials badge when there isn't one.
struct TeamLogo: View {
    let imageId: Int?
    let shortName: String
    var size: CGFloat = 18

    var body: some View {
        let cache = LogoCache.shared
        let loaded: NSImage?? = imageId.flatMap { cache.image(for: $0) }

        Group {
            if case .some(.some(let img)) = loaded {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                monogram
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.black.opacity(0.1), lineWidth: 0.5))
    }

    private var monogram: some View {
        let letters = String(shortName.filter(\.isLetter).prefix(size >= 22 ? 3 : 2)).uppercased()
        return ZStack {
            Circle().fill(Self.color(for: shortName).gradient)
            Text(letters)
                .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.5)
        }
    }

    /// Stable colour per team so the same badge always looks the same.
    private static func color(for name: String) -> Color {
        let palette: [Color] = [.blue, .indigo, .teal, .green, .orange, .pink, .purple, .red, .brown, .cyan]
        let hash = name.unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
        return palette[abs(hash) % palette.count]
    }
}
