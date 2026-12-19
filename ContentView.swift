
import SwiftUI

struct ContentView: View {
    @State private var cuePoint: CGPoint?
    @State private var objectPoint: CGPoint?
    @State private var selectingCue = true
    @State private var showContactGuide = true
    @State private var bankShot = false

    private var angle: String {
        guard let cuePoint, let objectPoint else { return "--" }
        let radians = atan2(
            objectPoint.y - cuePoint.y,
            objectPoint.x - cuePoint.x
        )
        return String(format: "%.1f°", radians * 180 / .pi)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text(selectingCue
                     ? "Tap to place cue ball"
                     : "Tap to place target ball")
                    .font(.headline)

                GeometryReader { geometry in
                    ZStack {
                        RoundedRectangle(cornerRadius: 20)
                            .fill(Color.green.opacity(0.65))

                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.brown, lineWidth: 12)

                        Canvas { context, size in
                            drawTable(
                                context: &context,
                                size: size
                            )
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onEnded { value in
                                let point = CGPoint(
                                    x: min(max(value.location.x, 18),
                                           geometry.size.width - 18),
                                    y: min(max(value.location.y, 18),
                                           geometry.size.height - 18)
                                )

                                if selectingCue {
                                    cuePoint = point
                                    objectPoint = nil
                                    selectingCue = false
                                } else {
                                    objectPoint = point
                                    selectingCue = true
                                }
                            }
                    )
                }
                .frame(height: 330)

                HStack {
                    VStack(alignment: .leading) {
                        Text("Aim angle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(angle)
                            .font(.title.bold())
                    }

                    Spacer()

                    Button("Reset") {
                        cuePoint = nil
                        objectPoint = nil
                        selectingCue = true
                    }
                    .buttonStyle(.bordered)
                }

                Toggle("Show contact guide",
                       isOn: $showContactGuide)

                Toggle("Bank shot guide",
                       isOn: $bankShot)

                Text("Place the cue ball first, then the target ball. Pito draws a practice guideline.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding()
            .navigationTitle("Pito Aiming Tool")
        }
    }

    private func drawTable(
        context: inout GraphicsContext,
        size: CGSize
    ) {
        guard let cuePoint else { return }

        let radius: CGFloat = 10

        if let objectPoint {
            let dx = objectPoint.x - cuePoint.x
            let dy = objectPoint.y - cuePoint.y
            let distance = max(1, hypot(dx, dy))

            let ux = dx / distance
            let uy = dy / distance

            let ghost = CGPoint(
                x: objectPoint.x - ux * radius * 2,
                y: objectPoint.y - uy * radius * 2
            )

            var cueLine = Path()
            cueLine.move(to: cuePoint)
            cueLine.addLine(to: ghost)

            context.stroke(
                cueLine,
                with: .color(.cyan),
                style: StrokeStyle(
                    lineWidth: 3,
                    lineCap: .round,
                    dash: [8, 5]
                )
            )

            if showContactGuide {
                let ghostCircle = CGRect(
                    x: ghost.x - radius,
                    y: ghost.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )

                context.stroke(
                    Path(ellipseIn: ghostCircle),
                    with: .color(.yellow),
                    lineWidth: 2
                )
            }

            var targetLine = Path()
            targetLine.move(to: objectPoint)

            if bankShot {
                let edgeX = ux >= 0 ? size.width - 15 : 15
                let edgeY = uy >= 0 ? size.height - 15 : 15

                let tx = ux == 0 ? .infinity :
                    (edgeX - objectPoint.x) / ux
                let ty = uy == 0 ? .infinity :
                    (edgeY - objectPoint.y) / uy

                let t = [tx, ty]
                    .filter { $0 > 0 }
                    .min() ?? 0

                let edge = CGPoint(
                    x: objectPoint.x + ux * t,
                    y: objectPoint.y + uy * t
                )

                targetLine.addLine(to: edge)
            } else {
                targetLine.addLine(
                    to: CGPoint(
                        x: objectPoint.x + ux * 70,
                        y: objectPoint.y + uy * 70
                    )
                )
            }

            context.stroke(
                targetLine,
                with: .color(.orange),
                lineWidth: 3
            )

            drawBall(
                context: &context,
                point: objectPoint,
                radius: radius,
                color: .yellow
            )
        }

        drawBall(
            context: &context,
            point: cuePoint,
            radius: radius,
            color: .white
        )
    }

    private func drawBall(
        context: inout GraphicsContext,
        point: CGPoint,
        radius: CGFloat,
        color: Color
    ) {
        let rect = CGRect(
            x: point.x - radius,
            y: point.y - radius,
            width: radius * 2,
            height: radius * 2
        )

        context.fill(
            Path(ellipseIn: rect),
            with: .color(color)
        )

        context.stroke(
            Path(ellipseIn: rect),
            with: .color(.black),
            lineWidth: 1
        )
    }
}
