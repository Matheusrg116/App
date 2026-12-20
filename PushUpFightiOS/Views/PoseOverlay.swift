import SwiftUI

/// Suaviza os pontos do corpo entre um quadro e outro (o esqueleto não treme).
final class PoseSmoother {
    private var last: [Int: CGPoint] = [:]
    var headSize: CGFloat = 0

    func smooth(_ i: Int, _ p: CGPoint?) -> CGPoint? {
        guard let p = p else { last[i] = nil; return nil }
        if let old = last[i], hypot(old.x - p.x, old.y - p.y) < 160 {
            let n = CGPoint(x: old.x + (p.x - old.x) * 0.55, y: old.y + (p.y - old.y) * 0.55)
            last[i] = n
            return n
        }
        last[i] = p
        return p
    }
    func reset() { last.removeAll(); headSize = 0 }
}

/// Desenha o esqueleto do corpo todo sobre a câmera (equivale ao PoseOverlayView do Android):
/// cabeça, pescoço, coluna, braços e pernas, com a decoração da campanha na cabeça.
struct PoseOverlay: View {
    let frame: PoseFrame?
    let color: Color
    var decoration: Int = 0
    @State private var smoother = PoseSmoother()

    private static let bones: [(Int, Int)] = [
        (PushUpAnalyzer.LS, PushUpAnalyzer.RS), (PushUpAnalyzer.LS, PushUpAnalyzer.LE),
        (PushUpAnalyzer.LE, PushUpAnalyzer.LW), (PushUpAnalyzer.RS, PushUpAnalyzer.RE),
        (PushUpAnalyzer.RE, PushUpAnalyzer.RW), (PushUpAnalyzer.LS, PushUpAnalyzer.LH),
        (PushUpAnalyzer.RS, PushUpAnalyzer.RH), (PushUpAnalyzer.LH, PushUpAnalyzer.RH),
        (PushUpAnalyzer.LH, PushUpAnalyzer.LK), (PushUpAnalyzer.LK, PushUpAnalyzer.LA),
        (PushUpAnalyzer.RH, PushUpAnalyzer.RK), (PushUpAnalyzer.RK, PushUpAnalyzer.RA)
    ]

    var body: some View {
        Canvas { context, size in
            guard let f = frame, f.width > 0, f.height > 0 else { smoother.reset(); return }
            // a câmera usa "aspect fill": a imagem cobre a tela toda e corta o que sobra
            let scale = max(size.width / f.width, size.height / f.height)
            let ox = (size.width - f.width * scale) / 2
            let oy = (size.height - f.height * scale) / 2
            func pt(_ i: Int) -> CGPoint? {
                var raw: CGPoint?
                if let p = f.points[i], p.conf >= 0.4 {
                    raw = CGPoint(x: p.x * scale + ox, y: p.y * scale + oy)
                }
                return smoother.smooth(i, raw)
            }
            var pts: [Int: CGPoint] = [:]
            for i in 0..<PushUpAnalyzer.COUNT { if let p = pt(i) { pts[i] = p } }

            func mid(_ a: CGPoint?, _ b: CGPoint?) -> CGPoint? {
                guard let a = a, let b = b else { return nil }
                return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            }
            func line(_ p1: CGPoint?, _ p2: CGPoint?) {
                guard let p1 = p1, let p2 = p2 else { return }
                var path = Path()
                path.move(to: p1); path.addLine(to: p2)
                context.stroke(path, with: .color(.black.opacity(0.5)),
                               style: StrokeStyle(lineWidth: 7, lineCap: .round))
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }

            let neck = mid(pts[PushUpAnalyzer.LS], pts[PushUpAnalyzer.RS])
            let pelvis = mid(pts[PushUpAnalyzer.LH], pts[PushUpAnalyzer.RH])
            line(neck, pelvis)                                   // coluna
            for (a, b) in Self.bones { line(pts[a], pts[b]) }

            // cabeça: círculo ligado ao pescoço, com a decoração em volta
            if let nose = pts[PushUpAnalyzer.NOSE] {
                var target: CGFloat = 36
                if let n = neck, let p = pelvis { target = hypot(n.x - p.x, n.y - p.y) * 0.42 }
                else if let l = pts[PushUpAnalyzer.LS], let r = pts[PushUpAnalyzer.RS] { target = hypot(l.x - r.x, l.y - r.y) * 0.75 }
                target = max(26, min(90, target))
                smoother.headSize = smoother.headSize == 0 ? target : smoother.headSize + (target - smoother.headSize) * 0.3
                let d = smoother.headSize
                var c = nose
                if let n = neck {
                    let dx = nose.x - n.x, dy = nose.y - n.y
                    let len = hypot(dx, dy)
                    if len > 1 {
                        c.x += dx / len * d * 0.12; c.y += dy / len * d * 0.12
                        let dx2 = c.x - n.x, dy2 = c.y - n.y
                        let len2 = hypot(dx2, dy2)
                        if len2 > d / 2 {
                            let k = (len2 - d / 2) / len2
                            line(n, CGPoint(x: n.x + dx2 * k, y: n.y + dy2 * k))
                        }
                    }
                }
                let head = Path(ellipseIn: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d))
                context.stroke(head, with: .color(.black.opacity(0.5)), lineWidth: 7)
                context.stroke(head, with: .color(color), lineWidth: 4)
                HeadDecoration.draw(&context, frame: decoration, center: c, diameter: d)
            }

            // articulações
            let light = Color.white.opacity(0.55)
            var joints = (0..<PushUpAnalyzer.NOSE).compactMap { pts[$0] }
            if let n = neck { joints.append(n) }
            for p in joints {
                let r: CGFloat = 5
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                             with: .color(color))
                context.fill(Path(ellipseIn: CGRect(x: p.x - r / 2, y: p.y - r / 2, width: r, height: r)),
                             with: .color(light))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Decorações da campanha desenhadas em volta da cabeça do esqueleto.
enum HeadDecoration {
    static let gold = Color(hex: 0xFFD02E)
    static let goldDark = Color(hex: 0xE0A100)

    static func draw(_ ctx: inout GraphicsContext, frame: Int, center c: CGPoint, diameter d: CGFloat) {
        switch frame {
        case Frames.halo:
            let rect = CGRect(x: c.x - d * 0.42, y: c.y - d * 0.5 - d * 0.3, width: d * 0.84, height: d * 0.24)
            let ring = Path(ellipseIn: rect)
            ctx.stroke(ring, with: .color(gold.opacity(0.3)), lineWidth: d * 0.14)
            ctx.stroke(ring, with: .color(goldDark), lineWidth: d * 0.08)
            ctx.stroke(ring, with: .color(gold), lineWidth: d * 0.055)
        case Frames.ring:
            let ring = Path(ellipseIn: CGRect(x: c.x - d * 0.8, y: c.y - d * 0.8, width: d * 1.6, height: d * 1.6))
            ctx.stroke(ring, with: .color(gold.opacity(0.35)), lineWidth: d * 0.2)
            ctx.stroke(ring, with: .color(goldDark), lineWidth: d * 0.11)
            ctx.stroke(ring, with: .color(gold), lineWidth: d * 0.07)
        case Frames.laurel:
            let leafLen = d * 0.3
            for side in [0, 1] {
                for i in 0..<8 {
                    let t = CGFloat(i) / 7
                    var phi: CGFloat = (0.6 + 0.85 * t) * CGFloat.pi      // da parte de baixo até o alto (lado esquerdo)
                    if side == 1 { phi = CGFloat.pi - phi }                 // lado direito: espelhado
                    let r = d * 0.68
                    let x = c.x + cos(phi) * r
                    let y = c.y + sin(phi) * r
                    let rot: CGFloat = phi + CGFloat.pi / 2
                    let leaf = Path(ellipseIn: CGRect(x: -leafLen / 2, y: -leafLen * 0.18, width: leafLen, height: leafLen * 0.36))
                        .applying(CGAffineTransform(rotationAngle: rot).concatenating(CGAffineTransform(translationX: x, y: y)))
                    ctx.fill(leaf, with: .color(i % 2 == 0 ? Color(hex: 0x7CB342) : Color(hex: 0x4E8A2E)))
                }
            }
        case Frames.crown:
            let w = d * 0.95, h = d * 0.5
            let baseY = c.y - d * 0.42, left = c.x - w / 2
            var p = Path()
            p.move(to: CGPoint(x: left, y: baseY))
            p.addLine(to: CGPoint(x: left - w * 0.04, y: baseY - h))
            p.addLine(to: CGPoint(x: left + w * 0.27, y: baseY - h * 0.55))
            p.addLine(to: CGPoint(x: c.x, y: baseY - h * 1.12))
            p.addLine(to: CGPoint(x: left + w * 0.73, y: baseY - h * 0.55))
            p.addLine(to: CGPoint(x: left + w * 1.04, y: baseY - h))
            p.addLine(to: CGPoint(x: left + w, y: baseY))
            p.closeSubpath()
            ctx.fill(p, with: .color(gold))
            ctx.stroke(p, with: .color(goldDark), lineWidth: max(2, d * 0.05))
            for gx in [0.2, 0.5, 0.8] {
                let r = d * 0.05
                ctx.fill(Path(ellipseIn: CGRect(x: left + w * gx - r, y: baseY - h * 0.22 - r, width: r * 2, height: r * 2)),
                         with: .color(Color(hex: 0xE53935)))
            }
        default:
            break
        }
    }
}
