import SwiftUI
import simd

/// Fits a set of rooms into a drawing area, squared up to the longest wall.
struct PlanLayout {
    private let angle: Double
    private let low: SIMD2<Double>
    private let scale: Double
    private let offsetX: Double
    private let offsetY: Double

    init?(rooms: [RoomRecord], size: CGSize, padding: Double) {
        let angle = PlanGeometry.dominantAngle(of: rooms)
        guard let box = PlanGeometry.bounds(of: rooms, angle: angle) else { return nil }

        let width = max(box.max.x - box.min.x, 0.1)
        let depth = max(box.max.y - box.min.y, 0.1)
        let availableWidth = max(Double(size.width) - padding * 2, 1)
        let availableHeight = max(Double(size.height) - padding * 2, 1)
        let scale = min(availableWidth / width, availableHeight / depth)

        self.angle = angle
        self.low = box.min
        self.scale = scale
        self.offsetX = (Double(size.width) - width * scale) / 2
        self.offsetY = (Double(size.height) - depth * scale) / 2
    }

    /// Plan metres to screen points. Looking down from above: x runs right, z runs down the screen.
    func point(_ vector: SIMD2<Double>) -> CGPoint {
        let rotated = PlanGeometry.rotate(vector, by: -angle)
        return CGPoint(
            x: offsetX + (rotated.x - low.x) * scale,
            y: offsetY + (rotated.y - low.y) * scale
        )
    }
}

/// Top-down drawing of scanned rooms.
/// Walls take the room's colour, doorways are purple, windows white, objects small squares.
struct PlanCanvas: View {
    let rooms: [RoomRecord]
    /// Room still being scanned, drawn in white.
    var liveRoom: RoomRecord? = nil
    /// Small version for the scanning screen: thinner lines, no text.
    var compact: Bool = false
    /// Draw each wall's and doorway's number, to match the measurement list.
    var showSurfaceLabels: Bool = false
    /// Shifts the palette, so a single room keeps the colour it has on the whole-house plan.
    var colorOffset: Int = 0

    static let background = Color(red: 0.06, green: 0.09, blue: 0.11)
    static let passageColor = Color(red: 0.77, green: 0.65, blue: 1.0)
    static let palette: [Color] = [
        Color(red: 0.37, green: 0.66, blue: 1.00),
        Color(red: 1.00, green: 0.62, blue: 0.30),
        Color(red: 0.49, green: 0.88, blue: 0.71),
        Color(red: 1.00, green: 0.82, blue: 0.40),
        Color(red: 1.00, green: 0.55, blue: 0.72),
        Color(red: 0.55, green: 0.85, blue: 0.95)
    ]

    static func color(for index: Int) -> Color {
        palette[index % palette.count]
    }

    var body: some View {
        Canvas { context, size in
            var all = rooms
            if let liveRoom {
                all.append(liveRoom)
            }
            guard let layout = PlanLayout(rooms: all, size: size, padding: compact ? 8 : 24) else { return }

            for (index, room) in rooms.enumerated() {
                draw(room, color: PlanCanvas.color(for: index + colorOffset), layout: layout, context: &context)
            }
            if let liveRoom {
                draw(liveRoom, color: .white, layout: layout, context: &context)
            }
        }
        .background(PlanCanvas.background)
        .clipShape(RoundedRectangle(cornerRadius: compact ? 6 : 12))
    }

    private func draw(_ room: RoomRecord, color: Color, layout: PlanLayout, context: inout GraphicsContext) {
        let wallWidth: CGFloat = compact ? 2 : 3

        for surface in room.surfaces where surface.kind == .wall {
            context.stroke(line(surface, layout), with: .color(color), lineWidth: wallWidth)
        }
        for surface in room.surfaces where surface.kind == .window {
            context.stroke(line(surface, layout), with: .color(.white), lineWidth: max(wallWidth - 1.5, 1))
        }
        for surface in room.surfaces where surface.kind == .door || surface.kind == .opening {
            context.stroke(
                line(surface, layout),
                with: .color(PlanCanvas.passageColor),
                style: StrokeStyle(lineWidth: wallWidth + 2, lineCap: .round)
            )
        }

        guard !compact else { return }

        for object in room.objects {
            let center = layout.point(object.center.vector)
            let square = CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)
            context.fill(Path(square), with: .color(color.opacity(0.7)))
        }

        let center = centroid(of: room, layout: layout)

        if showSurfaceLabels {
            for surface in room.surfaces where surface.kind != .window {
                // Nudge each label from its wall toward the middle of the room.
                let middle = layout.point(surface.midpoint)
                let dx = center.x - middle.x
                let dy = center.y - middle.y
                let distance = max(sqrt(dx * dx + dy * dy), 1)
                let position = CGPoint(x: middle.x + dx / distance * 13, y: middle.y + dy / distance * 13)
                let labelColor = surface.kind == .wall ? Color.white : PlanCanvas.passageColor
                context.draw(
                    Text(surface.shortLabel).font(.caption2.weight(.semibold)).foregroundColor(labelColor),
                    at: position
                )
            }
        } else if !room.name.isEmpty {
            context.draw(
                Text(room.name).font(.caption.weight(.semibold)).foregroundColor(.white),
                at: center
            )
        }
    }

    private func line(_ surface: SurfaceRecord, _ layout: PlanLayout) -> Path {
        var path = Path()
        path.move(to: layout.point(surface.start.vector))
        path.addLine(to: layout.point(surface.end.vector))
        return path
    }

    /// Middle of the room on screen: the average of its wall midpoints.
    private func centroid(of room: RoomRecord, layout: PlanLayout) -> CGPoint {
        let walls = room.surfaces.filter { $0.kind == .wall }
        guard !walls.isEmpty else { return .zero }
        var sum = SIMD2<Double>(0, 0)
        for wall in walls {
            sum += wall.midpoint
        }
        return layout.point(sum / Double(walls.count))
    }
}
