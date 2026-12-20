import Foundation

/// Lê o corpo em pé e conta agachamentos. Porte direto do SquatAnalyzer.java.
final class SquatAnalyzer {
    typealias Pt = PushUpAnalyzer.Pt

    enum Warning: Int {
        case none = 0, body = 1, position = 2, depth = 3
    }

    private let VISIBLE_ON = 0.5
    private let VISIBLE_OFF = 0.3
    private let MIN_DROP = 0.42
    private let START_DROP = 0.20
    private let IGNORE_DROP = 0.28
    private let RETURN_FRACTION = 0.60
    private let SMOOTH_MS = 100.0
    private let TOP_DRIFT_MS = 3000.0
    private let SCALE_RISE_MS = 300.0
    private let SCALE_FALL_MS = 2000.0
    private let MIN_DOWN_MS: Int64 = 300
    private let MAX_DOWN_MS: Int64 = 12000
    private let MIN_REP_MS: Int64 = 500
    private let DEPTH_WARN_MS: Int64 = 2500
    private let UPRIGHT_ENTER = 0.45
    private let UPRIGHT_STAY = 0.20
    private let LEGS_MIN = 0.25
    private let STARTUP_GRACE_MS: Int64 = 1200
    private let BODY_WARN_MS: Int64 = 600
    private let POSITION_WARN_MS: Int64 = 700
    private let CLEAR_MS: Int64 = 250
    private let LOST_RESET_MS: Int64 = 1000

    private var firstMs: Int64 = -1
    private var lastMs: Int64 = 0
    private(set) var isBodyVisible = false
    private(set) var isStanding = false
    private var bodyBadSince: Int64 = -1
    private var bodyGoodSince: Int64 = -1
    private var standBadSince: Int64 = -1
    private var standGoodSince: Int64 = -1
    private var bodyWarning = false
    private var positionWarning = false
    private var depthWarnUntil: Int64 = 0

    private var scaleInit = false
    private var scale = 1.0
    private var heightInit = false
    private var raw1 = 0.0, raw2 = 0.0, smoothH = 0.0, topH = 0.0

    private var down = false
    private var topAtStart = 0.0
    private var troughH = 0.0
    private var downSince: Int64 = 0
    private var lastRepMs: Int64 = 0

    var warning: Warning {
        if bodyWarning { return .body }
        if positionWarning { return .position }
        if lastMs < depthWarnUntil { return .depth }
        return .none
    }

    private func seen(_ point: Pt?) -> Bool {
        guard let point = point else { return false }
        return point.conf >= (isBodyVisible ? VISIBLE_OFF : VISIBLE_ON)
    }

    private func mid(_ a: Pt?, _ b: Pt?) -> (Double, Double)? {
        let sa = seen(a), sb = seen(b)
        if sa && sb, let a = a, let b = b {
            let total = a.conf + b.conf
            return ((a.x * a.conf + b.x * b.conf) / total, (a.y * a.conf + b.y * b.conf) / total)
        }
        if sa, let a = a { return (a.x, a.y) }
        if sb, let b = b { return (b.x, b.y) }
        return nil
    }

    private func median(_ a: Double, _ b: Double, _ c: Double) -> Double {
        max(min(a, b), min(max(a, b), c))
    }

    private func resetAll() {
        down = false
        heightInit = false
        scaleInit = false
    }

    /// Retorna true quando um novo agachamento foi completado.
    func update(_ p: [Pt?], nowMs: Int64) -> Bool {
        if firstMs < 0 {
            firstMs = nowMs
            lastMs = nowMs
        }
        let dt = Double(max(1, nowMs - lastMs))
        lastMs = nowMs
        let grace = nowMs - firstMs < STARTUP_GRACE_MS

        let shoulder = mid(p[PushUpAnalyzer.LS], p[PushUpAnalyzer.RS])
        let hip = mid(p[PushUpAnalyzer.LH], p[PushUpAnalyzer.RH])
        let knee = mid(p[PushUpAnalyzer.LK], p[PushUpAnalyzer.RK])
        let ankle = mid(p[PushUpAnalyzer.LA], p[PushUpAnalyzer.RA])
        guard let shoulder = shoulder, let hip = hip, knee != nil, let ankle = ankle else {
            isBodyVisible = false
            bodyGoodSince = -1
            if bodyBadSince < 0 { bodyBadSince = nowMs }
            if !grace && nowMs - bodyBadSince >= BODY_WARN_MS { bodyWarning = true }
            if nowMs - bodyBadSince >= LOST_RESET_MS { resetAll() }
            isStanding = false
            return false
        }
        isBodyVisible = true

        bodyBadSince = -1
        if bodyGoodSince < 0 { bodyGoodSince = nowMs }
        if bodyWarning && nowMs - bodyGoodSince >= CLEAR_MS { bodyWarning = false }

        let dx = hip.0 - shoulder.0
        let dy = hip.1 - shoulder.1
        let torso = (dx * dx + dy * dy).squareRoot()
        if torso < 1 { return false }
        let upright = dy / torso

        if !scaleInit {
            scaleInit = true
            scale = torso
        }
        if torso > scale {
            scale += (torso - scale) * (1 - exp(-dt / SCALE_RISE_MS))
        } else if !down {
            scale += (torso - scale) * (1 - exp(-dt / SCALE_FALL_MS))
        }
        let legs = (ankle.1 - hip.1) / scale

        let standRaw = upright >= (isStanding ? UPRIGHT_STAY : UPRIGHT_ENTER) && legs >= LEGS_MIN
        isStanding = standRaw
        if standRaw {
            standBadSince = -1
            if standGoodSince < 0 { standGoodSince = nowMs }
            if positionWarning && nowMs - standGoodSince >= CLEAR_MS { positionWarning = false }
        } else {
            standGoodSince = -1
            if standBadSince < 0 { standBadSince = nowMs }
            if !grace && !bodyWarning && nowMs - standBadSince >= POSITION_WARN_MS {
                positionWarning = true
            }
            if nowMs - standBadSince >= LOST_RESET_MS { resetAll() }
            return false
        }

        if !heightInit {
            heightInit = true
            raw1 = legs; raw2 = legs; smoothH = legs; topH = legs
        }
        let clean = median(raw1, raw2, legs)
        raw1 = raw2
        raw2 = legs
        smoothH += (clean - smoothH) * (1 - exp(-dt / SMOOTH_MS))

        if !down {
            if smoothH > topH {
                topH = smoothH
            } else {
                topH += (smoothH - topH) * (1 - exp(-dt / TOP_DRIFT_MS))
            }
            if topH - smoothH >= START_DROP {
                down = true
                topAtStart = topH
                troughH = smoothH
                downSince = nowMs
            }
            return false
        }

        if smoothH < troughH { troughH = smoothH }
        let drop = topAtStart - troughH

        if nowMs - downSince > MAX_DOWN_MS {
            down = false
            topH = smoothH
            return false
        }

        let backUp = smoothH >= troughH + RETURN_FRACTION * drop
        if drop >= MIN_DROP && backUp {
            down = false
            topH = smoothH
            if nowMs - downSince >= MIN_DOWN_MS && nowMs - lastRepMs >= MIN_REP_MS {
                lastRepMs = nowMs
                return true
            }
            return false
        }

        if drop < MIN_DROP && smoothH >= topAtStart - START_DROP / 2 {
            down = false
            if drop >= IGNORE_DROP { depthWarnUntil = nowMs + DEPTH_WARN_MS }
        }
        return false
    }
}
