import SwiftUI
import PhotosUI
import Vision

enum MarkMode: String, CaseIterable, Identifiable {
    case cue = "Cue ball"
    case object = "Object ball"
    var id: String { rawValue }
}

enum Cushion: String, CaseIterable, Identifiable {
    case none = "Direct"
    case top = "Top"
    case bottom = "Bottom"
    case left = "Left"
    case right = "Right"
    var id: String { rawValue }
}

struct ContentView: View {
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var cuePoint: CGPoint?
    @State private var objectPoint: CGPoint?
    @State private var markMode: MarkMode = .cue
    @State private var cushion: Cushion = .none
    @State private var lineExtension: Double = 1.0
    @State private var showGhostBall = true
    @State private var showCuePath = true
    @State private var showObjectPath = true
    @State private var status = "Import a game screenshot, then tap the cue ball and object ball."
    @State private var imageRect: CGRect = .zero
    @State private var detectedBallCenters: [CGPoint] = []
    @State private var isScanning = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                header
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label("Import game screenshot", systemImage: "photo")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.blue, in: RoundedRectangle(cornerRadius: 12))
                }
                if image != nil {
                    Button { Task { await scanForBallCandidates() } } label: {
                        Label(isScanning ? "Scanning table…" : "Auto-scan ball candidates", systemImage: "viewfinder")
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Color.green.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
                    }.disabled(isScanning)
                }
                .onChange(of: selectedPhoto) { item in
                    Task { await loadImage(item) }
                }

                if let image {
                    GeometryReader { geo in
                        let fitted = aspectFitRect(imageSize: image.size, in: geo.size)
                        ZStack {
                            Color.black
                            Image(uiImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: geo.size.width, height: geo.size.height)
                            AimOverlay(
                                cue: cuePoint,
                                object: objectPoint,
                                cushion: cushion,
                                extensionFactor: lineExtension,
                                showGhost: showGhostBall,
                                showCuePath: showCuePath,
                                showObjectPath: showObjectPath,
                                detectedCenters: detectedBallCenters,
                                bounds: fitted
                            )
                            .contentShape(Rectangle())
                            .onTapGesture { location in
                                let p = CGPoint(x: location.x, y: location.y)
                                guard fitted.contains(p) else { return }
                                if markMode == .cue {
                                    cuePoint = p
                                    objectPoint = nil
                                    markMode = .object
                                    status = "Now tap the center of the object ball."
                                } else {
                                    objectPoint = p
                                    markMode = .cue
                                    status = "Points set. Adjust the options below or tap again to reset."
                                }
                            }
                        }
                        .onAppear { imageRect = fitted }
                        .onChange(of: geo.size) { _ in imageRect = fitted }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .frame(maxHeight: .infinity)
                    .frame(minHeight: 260)
                    controls
                } else {
                    Spacer()
                    Image(systemName: "viewfinder")
                        .font(.system(size: 54))
                        .foregroundStyle(.secondary)
                    Text("Your screenshot preview will appear here.")
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
            .navigationTitle("Pito Aiming Tool")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") {
                        cuePoint = nil
                        objectPoint = nil
                        detectedBallCenters = []
                        markMode = .cue
                        cushion = .none
                        status = "Tap the cue ball, then the object ball."
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Label("Screenshot mode", systemImage: "target")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text(markMode == .cue ? "1 · Select cue" : "2 · Select object")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.12), in: Capsule())
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Bank shot")
                Spacer()
                Picker("Bank", selection: $cushion) {
                    ForEach(Cushion.allCases) { c in
                        Text(c.rawValue).tag(c)
                    }
                }
                .pickerStyle(.menu)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Line extension")
                    Spacer()
                    Text("\(Int(lineExtension * 100))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $lineExtension, in: 0.3...2.5, step: 0.1)
            }
            Toggle("Cue-ball direction", isOn: $showCuePath)
            Toggle("Object-ball direction", isOn: $showObjectPath)
            Toggle("Ghost-ball contact guide", isOn: $showGhostBall)
            Text("Tip: mark the center of each ball. Use a clear screenshot with the full table visible.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
    }

    @MainActor
    private func loadImage(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            if let data = try await item.loadTransferable(type: Data.self),
               let uiImage = UIImage(data: data) {
                image = uiImage
                cuePoint = nil
                objectPoint = nil
                detectedBallCenters = []
                markMode = .cue
                cushion = .none
                status = "Screenshot loaded. Tap the center of the cue ball."
            }
        } catch {
            status = "Could not load that image. Please choose another screenshot."
        }
    }

    /// Experimental contour-based ball candidate finder; it does not identify ball colors.
    @MainActor
    private func scanForBallCandidates() async {
        guard let image, let cgImage = image.cgImage else { status = "Please import a screenshot first."; return }
        isScanning = true
        defer { isScanning = false }
        do {
            let request = VNDetectContoursRequest()
            request.contrastAdjustment = 1.5
            request.detectsDarkOnLight = true
            request.maximumImageDimension = 1200
            try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
            let contours = request.results?.flatMap { $0.topLevelContours } ?? []
            let points: [CGPoint] = contours.compactMap { contour in
                let b = contour.normalizedPath.boundingBoxOfPath
                guard b.width > 0.006, b.height > 0.006, b.width < 0.12, b.height < 0.12,
                      (0.68...1.32).contains(b.width / b.height), b.width * b.height > 0.00004 else { return nil }
                return CGPoint(x: imageRect.minX + b.midX * imageRect.width,
                               y: imageRect.minY + (1 - b.midY) * imageRect.height)
            }
            var unique: [CGPoint] = []
            let spacing = max(5, min(imageRect.width, imageRect.height) * 0.012)
            for p in points where !unique.contains(where: { hypot($0.x-p.x, $0.y-p.y) < spacing }) { unique.append(p) }
            detectedBallCenters = unique
            status = unique.isEmpty ? "No clear candidates found. Please select balls manually." : "Found \(unique.count) possible round shapes. Confirm the cue ball and object ball manually."
        } catch { status = "Scan failed. You can still select both balls manually." }
    }

    private func aspectFitRect(imageSize: CGSize, in size: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(size.width / imageSize.width, size.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }
}

struct AimOverlay: View {
    let cue: CGPoint?
    let object: CGPoint?
    let cushion: Cushion
    let extensionFactor: Double
    let showGhost: Bool
    let showCuePath: Bool
    let showObjectPath: Bool
    let detectedCenters: [CGPoint]
    let bounds: CGRect

    var body: some View {
        Canvas { context, _ in
            for (index, center) in detectedCenters.enumerated() {
                let r: CGFloat = 7
                let rect = CGRect(x: center.x-r, y: center.y-r, width: r*2, height: r*2)
                context.stroke(Path(ellipseIn: rect), with: .color(.orange), lineWidth: 2)
                context.draw(Text("\(index + 1)").font(.system(size: 8, weight: .bold)).foregroundColor(.orange),
                             at: CGPoint(x: center.x, y: center.y - 12))
            }
            guard let cue, let object else {
                if let cue {
                    drawMarker(context: &context, point: cue, color: .cyan, label: "CUE")
                }
                return
            }

            let dx = object.x - cue.x
            let dy = object.y - cue.y
            let distance = max(1, hypot(dx, dy))
            let ux = dx / distance
            let uy = dy / distance

            // Approximate equal-ball-size ghost contact point, behind the object ball.
            let ballRadius = max(7, min(bounds.width, bounds.height) * 0.012)
            let ghost = CGPoint(x: object.x - ux * ballRadius * 2,
                                y: object.y - uy * ballRadius * 2)

            if showCuePath {
                var path = Path()
                path.move(to: cue)
                path.addLine(to: ghost)
                context.stroke(path, with: .color(.cyan), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [8, 5]))
            }

            if showGhost {
                let circle = CGRect(x: ghost.x - ballRadius, y: ghost.y - ballRadius,
                                    width: ballRadius * 2, height: ballRadius * 2)
                context.stroke(Path(ellipseIn: circle), with: .color(.yellow), lineWidth: 2)
            }

            if showObjectPath {
                let target = bankTarget(from: object, direction: CGPoint(x: ux, y: uy), bounds: bounds, cushion: cushion)
                var path = Path()
                path.move(to: object)
                path.addLine(to: target)
                context.stroke(path, with: .color(.green), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                if cushion != .none {
                    let bank = firstCushionIntersection(from: object, to: target, bounds: bounds)
                    if let bank {
                        let dot = CGRect(x: bank.x - 5, y: bank.y - 5, width: 10, height: 10)
                        context.fill(Path(ellipseIn: dot), with: .color(.orange))
                    }
                }
            }

            drawMarker(context: &context, point: cue, color: .cyan, label: "CUE")
            drawMarker(context: &context, point: object, color: .green, label: "OBJECT")
        }
        .allowsHitTesting(true)
    }

    private func bankTarget(from point: CGPoint, direction: CGPoint, bounds: CGRect, cushion: Cushion) -> CGPoint {
        guard cushion != .none else {
            let length = hypot(bounds.width, bounds.height) * extensionFactor
            return CGPoint(x: point.x + direction.x * length, y: point.y + direction.y * length)
        }
        // Mirror a virtual target across the selected cushion; the straight segment
        // from the object ball to that virtual target indicates the bank path.
        switch cushion {
        case .top:
            return CGPoint(x: point.x + direction.x * bounds.width * extensionFactor,
                           y: bounds.minY - abs(direction.y) * bounds.height * extensionFactor)
        case .bottom:
            return CGPoint(x: point.x + direction.x * bounds.width * extensionFactor,
                           y: bounds.maxY + abs(direction.y) * bounds.height * extensionFactor)
        case .left:
            return CGPoint(x: bounds.minX - abs(direction.x) * bounds.width * extensionFactor,
                           y: point.y + direction.y * bounds.height * extensionFactor)
        case .right:
            return CGPoint(x: bounds.maxX + abs(direction.x) * bounds.width * extensionFactor,
                           y: point.y + direction.y * bounds.height * extensionFactor)
        case .none:
            return point
        }
    }

    private func firstCushionIntersection(from a: CGPoint, to b: CGPoint, bounds: CGRect) -> CGPoint? {
        let dx = b.x - a.x
        let dy = b.y - a.y
        var candidates: [(CGFloat, CGPoint)] = []
        if dx != 0 {
            let t1 = (bounds.minX - a.x) / dx
            let y1 = a.y + t1 * dy
            if t1 > 0 && t1 < 1 && y1 >= bounds.minY && y1 <= bounds.maxY { candidates.append((t1, CGPoint(x: bounds.minX, y: y1))) }
            let t2 = (bounds.maxX - a.x) / dx
            let y2 = a.y + t2 * dy
            if t2 > 0 && t2 < 1 && y2 >= bounds.minY && y2 <= bounds.maxY { candidates.append((t2, CGPoint(x: bounds.maxX, y: y2))) }
        }
        if dy != 0 {
            let t3 = (bounds.minY - a.y) / dy
            let x3 = a.x + t3 * dx
            if t3 > 0 && t3 < 1 && x3 >= bounds.minX && x3 <= bounds.maxX { candidates.append((t3, CGPoint(x: x3, y: bounds.minY))) }
            let t4 = (bounds.maxY - a.y) / dy
            let x4 = a.x + t4 * dx
            if t4 > 0 && t4 < 1 && x4 >= bounds.minX && x4 <= bounds.maxX { candidates.append((t4, CGPoint(x: x4, y: bounds.maxY))) }
        }
        return candidates.min(by: { $0.0 < $1.0 })?.1
    }

    private func drawMarker(context: inout GraphicsContext, point: CGPoint, color: Color, label: String) {
        let r: CGFloat = 9
        let rect = CGRect(x: point.x-r, y: point.y-r, width: r*2, height: r*2)
        context.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: 3)
        context.fill(Path(ellipseIn: CGRect(x: point.x-2, y: point.y-2, width: 4, height: 4)), with: .color(color))
        context.draw(Text(label).font(.system(size: 10, weight: .bold)).foregroundColor(color),
                     at: CGPoint(x: point.x, y: point.y - 19))
    }
}
