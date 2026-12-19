import SwiftUI

/// Overlay de contrôles tactiles : deux sticks virtuels, croix de boutons
/// (glyphes adaptés au constructeur de manette détecté) et gâchettes.
struct TouchControlsView: View {
    @EnvironmentObject private var input: GameInput
    @EnvironmentObject private var controllers: ControllerManager

    private var family: PadFamily {
        controllers.primaryPad?.family ?? .xbox
    }

    var body: some View {
        let g = family.glyphs
        ZStack {
            // Sticks
            VirtualStick(side: .left)
                .padding(.leading, 22)
                .padding(.bottom, 26)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

            VirtualStick(side: .right)
                .padding(.trailing, 22)
                .padding(.bottom, 26)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

            // Croix de boutons au-dessus du stick droit
            FaceCluster(glyphs: g)
                .padding(.trailing, 26)
                .padding(.bottom, 178)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

            // Gâchettes sur les bords
            HStack {
                VStack(spacing: 10) {
                    triggerButton(g.l1, .l1, width: 64)
                    triggerButton(g.l2, .l2, width: 64)
                }
                Spacer()
                VStack(spacing: 10) {
                    triggerButton(g.r1, .r1, width: 64)
                    triggerButton(g.r2, .r2, width: 64)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .allowsHitTesting(true)
    }

    private func triggerButton(_ glyph: String, _ button: PadButton, width: CGFloat) -> some View {
        TouchActionButton(glyph: glyph, button: button, width: width, height: 44, round: false)
    }
}

// MARK: - Sticks virtuels

struct VirtualStick: View {
    let side: GameInput.Side
    @EnvironmentObject private var input: GameInput
    @State private var knobOffset: CGSize = .zero
    @State private var active = false

    private var size: CGFloat { side == .left ? 148 : 124 }
    private var maxTravel: CGFloat { size * 0.30 }

    var body: some View {
        let base = ZStack {
            Circle()
                .fill(Color.black.opacity(0.30))
            Circle()
                .stroke(Color.white.opacity(active ? 0.55 : 0.25), lineWidth: 1.5)
            Circle()
                .fill(Color.white.opacity(0.05))
                .frame(width: size * 0.62, height: size * 0.62)
            Circle()
                .fill(LinearGradient(colors: [Color.white.opacity(0.75), Color.white.opacity(0.45)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.40, height: size * 0.40)
                .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.4), radius: 6, y: 2)
                .offset(knobOffset)
            Image(systemName: side == .left ? "figure.walk" : "eye")
                .font(.system(size: side == .left ? 17 : 15, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.45))
                .offset(knobOffset)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    active = true
                    let center = CGPoint(x: size / 2, y: size / 2)
                    var dx = value.location.x - center.x
                    var dy = value.location.y - center.y
                    let distance = sqrt(dx * dx + dy * dy)
                    if distance > maxTravel && distance > 0 {
                        let k = maxTravel / distance
                        dx *= k
                        dy *= k
                    }
                    knobOffset = CGSize(width: dx, height: dy)
                    let nx = Double(dx / maxTravel)
                    let ny = Double(-dy / maxTravel)
                    input.setTouchStick(CGPoint(x: nx, y: ny), side: side)
                }
                .onEnded { _ in
                    active = false
                    knobOffset = .zero
                    input.setTouchStick(.zero, side: side)
                }
        )
        .accessibilityLabel(side == .left ? "Stick gauche virtuel" : "Stick droit virtuel")
    }
}

// MARK: - Boutons tactiles

struct TouchActionButton: View {
    let glyph: String
    let button: PadButton
    var width: CGFloat = 58
    var height: CGFloat = 58
    var round: Bool = true
    var fontScale: CGFloat = 0.40

    @EnvironmentObject private var input: GameInput

    var body: some View {
        let down = input.pressed.contains(button) || input.touchPressed.contains(button)
        let shape = RoundedRectangle(cornerRadius: round ? height / 2 : 14, style: .continuous)
        ZStack {
            shape
                .fill(down ? Palette.neon.opacity(0.42) : Color.black.opacity(0.32))
            shape
                .stroke(down ? Palette.neon : Color.white.opacity(0.32),
                        lineWidth: down ? 2 : 1.4)
            Text(glyph)
                .font(.system(size: min(width, height) * fontScale,
                              weight: .heavy, design: .rounded))
                .foregroundStyle(down ? Color.white : Color.white.opacity(0.92))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(.horizontal, 4)
        }
        .frame(width: width, height: height)
        .scaleEffect(down ? 0.94 : 1.0)
        .animation(.easeOut(duration: 0.08), value: down)
        .contentShape(shape)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in input.setTouchButton(button, true) }
                .onEnded { _ in input.setTouchButton(button, false) }
        )
    }
}

/// Disposition en losange des 4 boutons d'action, glyphes selon le constructeur.
struct FaceCluster: View {
    let glyphs: PadGlyphs

    var body: some View {
        ZStack {
            TouchActionButton(glyph: glyphs.top, button: .y, width: 56, height: 56)
                .offset(y: -40)
            TouchActionButton(glyph: glyphs.left, button: .x, width: 56, height: 56)
                .offset(x: -42)
            TouchActionButton(glyph: glyphs.right, button: .b, width: 56, height: 56)
                .offset(x: 42)
            TouchActionButton(glyph: glyphs.bottom, button: .a, width: 56, height: 56)
                .offset(y: 40)
        }
        .frame(width: 140, height: 140)
    }
}
