import Foundation

/// Lê o corpo inteiro, confere se a pessoa está na posição de flexão e só então conta.
/// Porte direto do PushUpAnalyzer.java. Não depende de câmera nem de Vision.
final class PushUpAnalyzer {

    struct Pt {
        let x: Double
        let y: Double
        let z: Double
        let hasZ: Bool
        let conf: Double
        init(x: Double, y: Double, conf: Double) {
            self.x = x; self.y = y; self.z = 0; self.hasZ = false; self.conf = conf
        }
        init(x: Double, y: Double, z: Double, conf: Double) {
            self.x = x; self.y = y; self.z = z; self.hasZ = true; self.conf = conf
        }
    }

    static let LS = 0, RS = 1, LE = 2, RE = 3, LW = 4, RW = 5
    static let LH = 6, RH = 7, LK = 8, RK = 9, LA = 10, RA = 11, NOSE = 12
    static let COUNT = 13

    enum Warning: Int {
        case none = 0, body = 1, position = 2, knees = 3
    }

    private let COMPLETE_ON = 0.55
    private let COMPLETE_OFF = 0.35
    private let ENTER_SUPPORT = 0.35
    private let STAY_SUPPORT = 0.0
    private let ENTER_STANDING = 0.5
    private let STAY_STANDING = 0.85
    private let KNEES_ON = 0.38
    private let KNEES_OFF = 0.55
    private let FEET_SMOOTH_MS = 400.0
    private let WRIST_MOVE = 0.5
    private let PLANTED_MS: Int64 = 400
    private let STARTUP_GRACE_MS: Int64 = 1200
    private let GLITCH_MS: Int64 = 200
    private let BEND_RANGE = 60.0
    private let WRIST_DROP_RANGE = 0.35
    private let FLOOR_MIN_HORIZONTAL = 0.75
    private let BODY_GAIN = 2.5
    private let ARM_WEIGHT = 0.5

    private final class Debounce {
        var value = false
        var since: Int64 = -1
        @discardableResult
        func update(_ raw: Bool, _ now: Int64, _ onMs: Int64, _ offMs: Int64) -> Bool {
            if raw == value { since = -1; return value }
            if since < 0 { since = now }
            if now - since >= (raw ? onMs : offMs) {
                value = raw
                since = -1
            }
            return value
        }
    }

    private struct Cues {
        var support = 0.0
        var standing = 0.0
        var scale = 1.0
        var wristX = 0.0, wristY = 0.0
        var shoulderX = 0.0, shoulderY = 0.0
        var headOk = true
        var floorWeight = 0.0
        var floorNx = 0.0, floorNy = -1.0

        func height(_ x: Double, _ y: Double) -> Double {
            let vertical = wristY - y
            if floorWeight <= 0 { return vertical }
            let onFloor = (x - wristX) * floorNx + (y - wristY) * floorNy
            return floorWeight * onFloor + (1 - floorWeight) * vertical
        }
    }

    private final class SpikeFilter {
        private var a = Double.nan
        private var b = Double.nan
        private var lastMs: Int64 = 0
        func filter(_ value: Double, _ nowMs: Int64) -> Double {
            if nowMs - lastMs > 300 { a = .nan; b = .nan }
            lastMs = nowMs
            var result = value
            if !a.isNaN && !b.isNaN {
                result = max(min(a, b), min(max(a, b), value))
            }
            a = b
            b = value
            return result
        }
    }

    private let detector = RepDetector()
    private let completeDeb = Debounce()
    private let plankDeb = Debounce()
    private let kneesDeb = Debounce()
    private var feetScore = 0.5
    private var feetScoreValid = false
    private var lastFeetMs: Int64 = 0
    private var firstMs: Int64 = -1
    private var lastMs: Int64 = 0
    private var badSince: Int64 = -1
    private let depthFilter = SpikeFilter()
    private let bodyFilter = SpikeFilter()
    private var hasWrist = false
    private var wristRefX = 0.0, wristRefY = 0.0
    private var wristSince: Int64 = 0
    private var wristLastMs: Int64 = 0

    var isBodyVisible: Bool { completeDeb.value }
    var isInPlank: Bool { plankDeb.value }
    var isKneesDown: Bool { kneesDeb.value }

    var warning: Warning {
        if firstMs < 0 || lastMs - firstMs < STARTUP_GRACE_MS { return .none }
        if !completeDeb.value { return .body }
        if !plankDeb.value { return .position }
        if kneesDeb.value { return .knees }
        return .none
    }

    /// Retorna true quando uma nova flexão foi contada.
    func update(_ p: [Pt?], nowMs: Int64) -> Bool {
        if firstMs < 0 { firstMs = nowMs }
        lastMs = nowMs

        let completeRaw = isComplete(p, thr: completeDeb.value ? COMPLETE_OFF : COMPLETE_ON)
        completeDeb.update(completeRaw, nowMs, 300, 600)

        var cues: Cues? = nil
        var stayOk = false
        if completeRaw {
            let c = computeCues(p)
            cues = c
            let enterOk = c.support >= ENTER_SUPPORT && c.standing < ENTER_STANDING && c.headOk
            stayOk = c.support >= STAY_SUPPORT && c.standing < STAY_STANDING && c.headOk
            plankDeb.update(plankDeb.value ? stayOk : enterOk, nowMs, 500, 700)
        } else {
            plankDeb.update(plankDeb.value, nowMs, 500, 700)
        }

        var evaluating = false
        if completeRaw, let c = cues {
            evaluating = c.support >= STAY_SUPPORT && c.standing < ENTER_STANDING
        }
        if evaluating, let c = cues {
            let f = legScore(p, c)
            if !f.isNaN {
                if !feetScoreValid || nowMs - lastFeetMs > 500 {
                    feetScore = f
                } else {
                    let dt = Double(max(1, nowMs - lastFeetMs))
                    feetScore += (f - feetScore) * (1 - exp(-dt / FEET_SMOOTH_MS))
                }
                feetScoreValid = true
                lastFeetMs = nowMs
                let kneeRaw = feetScore < (kneesDeb.value ? KNEES_OFF : KNEES_ON)
                kneesDeb.update(kneeRaw, nowMs, 500, 500)
            } else {
                kneesDeb.update(kneesDeb.value, nowMs, 500, 500)
            }
        } else {
            kneesDeb.update(kneesDeb.value, nowMs, 500, 500)
        }

        if !completeDeb.value || !plankDeb.value || kneesDeb.value {
            detector.reset()
            hasWrist = false
            badSince = -1
            return false
        }
        if !completeRaw || !stayOk {
            if badSince < 0 { badSince = nowMs }
            if nowMs - badSince > GLITCH_MS {
                detector.reset()
                hasWrist = false
            }
            return false
        }
        badSince = -1

        guard let c = cues else { return false }
        if !wristsPlanted(c, nowMs) {
            detector.reset()
            return false
        }

        let arm = (armDepth(p[Self.LS]!, p[Self.LE]!, p[Self.LW]!)
                   + armDepth(p[Self.RS]!, p[Self.RE]!, p[Self.RW]!)) / 2.0
        if arm.isNaN { return false }

        let body = -BODY_GAIN * c.height(c.shoulderX, c.shoulderY) / c.scale
        let depth = ARM_WEIGHT * arm + (1 - ARM_WEIGHT) * body
        return detector.update(depth: depthFilter.filter(depth, nowMs),
                               body: bodyFilter.filter(body, nowMs),
                               nowMs: nowMs)
    }

    // MARK: - Auxiliares

    private func ok(_ q: Pt?, _ thr: Double) -> Bool {
        guard let q = q else { return false }
        return q.conf >= thr
    }

    private func isComplete(_ p: [Pt?], thr: Double) -> Bool {
        let required = [Self.LS, Self.RS, Self.LE, Self.RE, Self.LW, Self.RW, Self.LH, Self.RH]
        for i in required where !ok(p[i], thr) { return false }
        let knee = ok(p[Self.LK], thr) || ok(p[Self.RK], thr)
        let ankle = ok(p[Self.LA], thr) || ok(p[Self.RA], thr)
        return knee && ankle
    }

    private func dist(_ a: Pt, _ b: Pt) -> Double {
        let dx = a.x - b.x, dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    private func clamp01(_ v: Double) -> Double { max(0, min(1, v)) }

    private func computeCues(_ p: [Pt?]) -> Cues {
        let ls = p[Self.LS]!, rs = p[Self.RS]!, lh = p[Self.LH]!, rh = p[Self.RH]!
        let lw = p[Self.LW]!, rw = p[Self.RW]!
        var c = Cues()
        let smx = (ls.x + rs.x) / 2, smy = (ls.y + rs.y) / 2
        let hmx = (lh.x + rh.x) / 2, hmy = (lh.y + rh.y) / 2
        c.wristX = (lw.x + rw.x) / 2
        c.wristY = (lw.y + rw.y) / 2
        c.shoulderX = smx
        c.shoulderY = smy
        let sw = dist(ls, rs)
        let tx = smx - hmx, ty = smy - hmy
        let torso = (tx * tx + ty * ty).squareRoot()
        c.scale = max(1, max(sw, torso))

        findFloor(p, &c, smx, smy)

        if torso < 1 {
            c.support = -1
            c.standing = 1
            c.headOk = true
            return c
        }

        c.support = c.height(hmx, hmy) / c.scale

        var upright = abs(ty) / torso
        if c.floorWeight > 0 {
            let alongUp = abs(tx * c.floorNx + ty * c.floorNy) / torso
            upright = c.floorWeight * alongUp + (1 - c.floorWeight) * upright
        }
        let ratio = torso / max(sw, 1)
        c.standing = min(clamp01((upright - 0.7) / 0.25), clamp01((ratio - 0.9) / 0.3))

        c.headOk = true
        if let nose = p[Self.NOSE], nose.conf >= 0.3, upright < 0.7 {
            let nx = nose.x - smx, ny = nose.y - smy
            let nlen = (nx * nx + ny * ny).squareRoot()
            if nlen >= 0.3 * torso {
                let cosv = (tx * nx + ty * ny) / (torso * nlen)
                c.headOk = cosv >= -0.34
            }
        }
        return c
    }

    private func findFloor(_ p: [Pt?], _ c: inout Cues, _ smx: Double, _ smy: Double) {
        var ax = 0.0, ay = 0.0
        var n = 0.0
        if let a = p[Self.LA], a.conf >= 0.3 { ax += a.x; ay += a.y; n += 1 }
        if let a = p[Self.RA], a.conf >= 0.3 { ax += a.x; ay += a.y; n += 1 }
        if n == 0 { return }
        ax /= n; ay /= n
        let dx = ax - c.wristX, dy = ay - c.wristY
        let len = (dx * dx + dy * dy).squareRoot()
        if len < c.scale * 0.8 { return }
        let horizontal = abs(dx) / len
        let weight = clamp01((horizontal - FLOOR_MIN_HORIZONTAL) / 0.2)
        if weight <= 0 { return }
        var nx = -dy / len
        var ny = dx / len
        let side = (smx - c.wristX) * nx + (smy - c.wristY) * ny
        if side < 0 { nx = -nx; ny = -ny }
        c.floorWeight = weight
        c.floorNx = nx
        c.floorNy = ny
    }

    private func angleAt(_ vertex: Pt, _ a: Pt, _ b: Pt) -> Double {
        var ang = abs((atan2(a.y - vertex.y, a.x - vertex.x)
                       - atan2(b.y - vertex.y, b.x - vertex.x)) * 180 / .pi)
        if ang > 180 { ang = 360 - ang }
        return ang
    }

    private func angle3d(_ vertex: Pt, _ a: Pt, _ b: Pt) -> Double {
        let ax = a.x - vertex.x, ay = a.y - vertex.y, az = a.z - vertex.z
        let bx = b.x - vertex.x, by = b.y - vertex.y, bz = b.z - vertex.z
        let la = (ax * ax + ay * ay + az * az).squareRoot()
        let lb = (bx * bx + by * by + bz * bz).squareRoot()
        if la < 1 || lb < 1 { return .nan }
        let cosv = (ax * bx + ay * by + az * bz) / (la * lb)
        return acos(max(-1, min(1, cosv))) * 180 / .pi
    }

    /// Nota de 0 (joelho no chão) a 1 (pés no chão), ou NaN se não dá para saber.
    private func legScore(_ p: [Pt?], _ c: Cues) -> Double {
        var armLen = 0.0
        var arms = 0.0
        if let s = p[Self.LS], let e = p[Self.LE], let w = p[Self.LW],
           s.conf >= 0.3, e.conf >= 0.3, w.conf >= 0.3 {
            armLen += dist(s, e) + dist(e, w); arms += 1
        }
        if let s = p[Self.RS], let e = p[Self.RE], let w = p[Self.RW],
           s.conf >= 0.3, e.conf >= 0.3, w.conf >= 0.3 {
            armLen += dist(s, e) + dist(e, w); arms += 1
        }
        if arms == 0 { return .nan }
        armLen = max(1, armLen / arms)

        var sum = 0.0
        var weights = 0.0
        let legs = [[Self.LH, Self.LK, Self.LA], [Self.RH, Self.RK, Self.RA]]
        for leg in legs {
            guard let h = p[leg[0]], let k = p[leg[1]], let a = p[leg[2]],
                  h.conf >= 0.3, k.conf >= 0.3, a.conf >= 0.3 else { continue }
            let thigh = max(1, dist(h, k))
            let shin = max(1, dist(k, a))
            let side = clamp01((min(thigh, shin) / armLen - 0.2) / 0.35)

            let s1 = clamp01((angleAt(k, h, a) - 125) / 35.0)
            sum += 1.0 * side * s1
            weights += 1.0 * side

            let scale = max(max(thigh, shin), 0.25 * armLen)
            let s2 = clamp01(((c.height(k.x, k.y) - c.height(a.x, a.y)) / scale + 0.15) / 0.35)
            let w2 = 0.6 + 0.4 * side
            sum += 1.0 * w2 * s2
            weights += 1.0 * w2

            let s3 = clamp01((c.height(k.x, k.y) / armLen - 0.08) / 0.17)
            sum += 0.6 * side * s3
            weights += 0.6 * side

            let s4 = 1 - clamp01((c.height(a.x, a.y) / armLen - 0.2) / 0.2)
            sum += 0.5 * side * s4
            weights += 0.5 * side

            if h.hasZ && k.hasZ && a.hasZ {
                let ang3 = angle3d(k, h, a)
                if !ang3.isNaN {
                    let s5 = clamp01((ang3 - 120) / 35.0)
                    sum += 0.5 * s5
                    weights += 0.5
                }
            }
        }
        if weights < 0.3 { return .nan }
        return sum / weights
    }

    private func wristsPlanted(_ c: Cues, _ now: Int64) -> Bool {
        if !hasWrist {
            hasWrist = true
            wristRefX = c.wristX
            wristRefY = c.wristY
            wristSince = now
            wristLastMs = now
            return false
        }
        let dev = hypot(c.wristX - wristRefX, c.wristY - wristRefY) / c.scale
        if dev > WRIST_MOVE {
            wristRefX = c.wristX
            wristRefY = c.wristY
            wristSince = now
            wristLastMs = now
            return false
        }
        let dt = Double(max(1, now - wristLastMs))
        wristLastMs = now
        let k = 1 - exp(-dt / 2000.0)
        wristRefX += (c.wristX - wristRefX) * k
        wristRefY += (c.wristY - wristRefY) * k
        return now - wristSince >= PLANTED_MS
    }

    private func armDepth(_ s: Pt, _ e: Pt, _ w: Pt) -> Double {
        let upper = max(1, dist(s, e))
        let fore = max(1, dist(e, w))
        let length = upper + fore
        var angle = abs((atan2(w.y - e.y, w.x - e.x) - atan2(s.y - e.y, s.x - e.x)) * 180 / .pi)
        if angle > 180 { angle = 360 - angle }
        let bend = 180 - angle
        let reach = (w.y - s.y) / length
        return 0.5 * (bend / BEND_RANGE) + 0.5 * ((1 - reach) / WRIST_DROP_RANGE)
    }
}
