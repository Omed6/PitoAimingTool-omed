
import SwiftUI

struct ContentView: View {
    @State private var cue: CGPoint?
    @State private var target: CGPoint?
    @State private var choosingCue = true
    @State private var showContact = true
    @State private var bankShot = false

    private let radius: CGFloat = 9
    private let rail: CGFloat = 18

    private var angle: String {
        guard let cue, let target else { return "--" }
        let a = atan2(target.y - cue.y,
                      target.x - cue.x) * 180 / .pi
        return String(format: "%.1f°", a)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text(choosingCue
                     ? "Tap cue ball position"
                     : "Tap object ball position")
                    .font(.headline)

                GeometryReader { geo in
                    ZStack {
                        RoundedRectangle(cornerRadius: 18)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.12, green: 0.57, blue: 0.62),
                                        Color(red: 0.02, green: 0.30, blue: 0.39)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )

                        RoundedRectangle(cornerRadius: 18)
                            .stroke(.brown, lineWidth: 13)

                        ForEach(0..<6, id: \.self) { i in
                            Circle()
                                .fill(.black)
                                .frame(width: 18, height: 18)
                                .position(pocket(i, geo.size))
                        }

                        Canvas { context, size in
                            drawGuides(context: &context, size: size)
                        }
                        .allowsHitTesting(false)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onEnded { value in
                                let p = CGPoint(
                                    x: min(max(value.location.x, rail + radius),
                                           geo.size.width - rail - radius),
                                    y: min(max(value.location.y, rail + radius),
                                           geo.size.height - rail - radius)
                                )

                                if choosingCue {
                                    cue = p
                                    target = nil
                                    choosingCue = false
                                } else {
                                    target = p
                                    choosingCue = true
                                }
                            }
                    )
                }
                .frame(height: 300)

                HStack {
                    VStack(alignment: .leading) {
                        Text("AIM ANGLE")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(angle)
                            .font(.title.bold())
                    }

                    Spacer()

                    Button("Reset") {
                        cue = nil
                        target = nil
                        choosingCue = true
                    }
                    .buttonStyle(.bordered)
                }

                Toggle("Contact point", isOn: $showContact)
                Toggle("Bank shot guideline", isOn: $bankShot)

                Text("White: cue-ball path")
                Text("Orange: object-ball path")
                Text("Blue: cushion reflection")
                
                Spacer()
            }
            .padding()
            .navigationTitle("Pito Aiming Tool")
        }
    }

    private func pocket(_ i: Int, _ size: CGSize) -> CGPoint {
        let x = i % 3 == 0 ? rail :
                i % 3 == 1 ? size.width / 2 : size.width - rail
        let y = i < 3 ? rail : size.height - rail
        return CGPoint(x: x, y: y)
    }

    private func drawGuides(
        context: inout GraphicsContext,
        size: CGSize
    ) {
        guard let cue else { return }

        if let target {
            let dx = target.x - cue.x
            let dy = target.y - cue.y
            let d = max(1, hypot(dx, dy))
            let ux = dx / d
            let uy = dy / d

            let ghost = CGPoint(
                x: target.x - ux * radius * 2,
                y: target.y - uy * radius * 2
            )

            var white = Path()
            white.move(to: cue)
            white.addLine(to: ghost)

            context.stroke(
                white,
                with: .color(.white),
                style: StrokeStyle(lineWidth: 3, lineCap: .round)
            )

            if showContact {
                let rect = CGRect(
                    x: ghost.x - radius,
                    y: ghost.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(.white),
                    lineWidth: 2
                )
            }

            var orange = Path()
            orange.move(to: target)

            if bankShot {
                let minX = rail + radius
                let maxX = size.width - rail - radius
                let minY = rail + radius
                let maxY = size.height - rail - radius

                let tx = ux > 0 ? (maxX - target.x) / ux :
                         ux < 0 ? (minX - target.x) / ux : .infinity

                let ty = uy > 0 ? (maxY - target.y) / uy :
                         uy < 0 ? (minY - target.y) / uy : .infinity

                let t = min(tx > 0 ? tx : .infinity,
                            ty > 0 ? ty : .infinity)

                let hit = CGPoint(
                    x: target.x + ux * t,
                    y: target.y + uy * t
                )

                let reflected = tx < ty
                    ? CGPoint(x: -ux, y: uy)
                    : CGPoint(x: ux, y: -uy)

                let t2x = reflected.x > 0
                    ? (maxX - hit.x) / reflected.x
                    : reflected.x < 0
                    ? (minX - hit.x) / reflected.x : .infinity

                let t2y = reflected.y > 0
                    ? (maxY - hit.y) / reflected.y
                    : reflected.y < 0
                    ? (minY - hit.y) / reflected.y : .infinity

                let t2 = min(t2x > 0 ? t2x : .infinity,
                             t2y > 0 ? t2y : .infinity)

                orange.addLine(to: hit)
                orange.addLine(to: CGPoint(
                    x: hit.x + reflected.x * t2,
                    y: hit.y + reflected.y * t2
                ))

                var blue = Path()
                blue.addEllipse(in: CGRect(
                    x: hit.x - 4, y: hit.y - 4,
                    width: 8, height: 8
                ))
                context.fill(blue, with: .color(.blue))
            } else {
                orange.addLine(to: CGPoint(
                    x: target.x + ux * 80,
                    y: target.y + uy * 80
                ))
            }

            context.stroke(
                orange,
                with: .color(.orange),
                lineWidth: 3
            )

            drawBall(&context, target, .yellow)
        }

        drawBall(&context, cue, .white)
    }

    private func drawBall(
        _ context: inout GraphicsContext,
        _ point: CGPoint,
        _ color: Color
    ) {
        let rect = CGRect(
            x: point.x - radius,
            y: point.y - radius,
            width: radius * 2,
            height: radius * 2
        )

        context.fill(Path(ellipseIn: rect), with: .color(color))
        context.stroke(
            Path(ellipseIn: rect),
            with: .color(.black),
            lineWidth: 1
        )
    }
}
