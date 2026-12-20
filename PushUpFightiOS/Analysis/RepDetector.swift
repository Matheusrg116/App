import Foundation

/// Conta repetições a partir de um sinal "depth": quanto MAIOR o valor, MAIS BAIXO o corpo está.
/// Porte direto do RepDetector.java (não depende de câmera nem de Vision).
final class RepDetector {
    private let SWING = 0.55
    private let RETURN_FRACTION = 0.60
    private let SMOOTH_MS = 90.0
    private let DRIFT_MS = 4000.0
    private let MAX_DOWN_MS: Int64 = 8000
    private let MIN_REP_MS: Int64 = 400
    private let RELATIVE_MIN = 0.6
    private let NEW_SET_MS: Int64 = 20000
    private let NOISE_K = 6.0
    private let BODY_MIN = 0.6
    private let MIN_ACTION_MS: Int64 = 200

    private var started = false
    private var down = false
    private var smooth = 0.0
    private var top = 0.0
    private var bottom = 0.0
    private var lastMs: Int64 = 0
    private var downSince: Int64 = 0
    private var lastRepMs: Int64 = 0
    private var lastAttemptMs: Int64 = 0

    private var recent = [Double](repeating: 0, count: 5)
    private var recentCount = 0
    private var recentNext = 0

    private var noiseWindow = [Double](repeating: 0, count: 45)
    private var noiseCount = 0
    private var noiseNext = 0
    private var rawA = 0.0
    private var rawB = 0.0
    private var rawCount = 0
    private var noise = 0.0

    private var bodySmooth = 0.0
    private var bodyTop = 0.0
    private var bodyBottom = 0.0
    private var bodyTopAtDown = 0.0

    func reset() {
        started = false
        down = false
        rawCount = 0
    }

    private func updateNoise(_ depth: Double) {
        if rawCount >= 2 {
            let d2 = abs(depth - 2 * rawB + rawA)
            noiseWindow[noiseNext] = d2
            noiseNext = (noiseNext + 1) % noiseWindow.count
            if noiseCount < noiseWindow.count { noiseCount += 1 }
            if noiseCount >= 10 {
                let copy = Array(noiseWindow[0..<noiseCount]).sorted()
                noise = copy[noiseCount / 2] * 0.605
            }
        }
        rawA = rawB
        rawB = depth
        if rawCount < 2 { rawCount += 1 }
    }

    /// Retorna true quando uma nova repetição foi completada.
    func update(depth: Double, body: Double = .nan, nowMs: Int64) -> Bool {
        let useBody = !body.isNaN
        if !started {
            started = true
            down = false
            smooth = depth
            top = depth
            if useBody {
                bodySmooth = body
                bodyTop = body
            }
            lastMs = nowMs
            return false
        }
        updateNoise(depth)
        let swing = max(SWING, NOISE_K * noise)
        let dt = Double(max(1, nowMs - lastMs))
        lastMs = nowMs
        let follow = 1 - exp(-dt / SMOOTH_MS)
        smooth += (depth - smooth) * follow
        if useBody { bodySmooth += (body - bodySmooth) * follow }

        if !down {
            if smooth < top {
                top = smooth
            } else {
                top += (smooth - top) * (1 - exp(-dt / DRIFT_MS))
            }
            if useBody {
                if bodySmooth < bodyTop {
                    bodyTop = bodySmooth
                } else {
                    bodyTop += (bodySmooth - bodyTop) * (1 - exp(-dt / DRIFT_MS))
                }
            }
            if smooth - top >= swing {
                down = true
                bottom = smooth
                downSince = nowMs
                bodyBottom = bodySmooth
                bodyTopAtDown = bodyTop
            }
            return false
        }

        if smooth > bottom { bottom = smooth }
        if useBody && bodySmooth > bodyBottom { bodyBottom = bodySmooth }

        if nowMs - downSince > MAX_DOWN_MS {
            down = false
            top = smooth
            bodyTop = bodySmooth
            return false
        }

        let amplitude = bottom - top
        if smooth <= top + amplitude * (1 - RETURN_FRACTION) {
            down = false
            top = smooth
            bodyTop = bodySmooth
            if nowMs - lastAttemptMs > NEW_SET_MS {
                recentCount = 0
                recentNext = 0
            }
            lastAttemptMs = nowMs
            if nowMs - downSince < MIN_ACTION_MS { return false }
            if useBody && bodyBottom - bodyTopAtDown < BODY_MIN { return false }
            if recentCount >= 3 && amplitude < RELATIVE_MIN * typicalAmplitude() { return false }
            if nowMs - lastRepMs >= MIN_REP_MS {
                lastRepMs = nowMs
                remember(amplitude)
                return true
            }
        }
        return false
    }

    private func remember(_ amplitude: Double) {
        recent[recentNext] = amplitude
        recentNext = (recentNext + 1) % recent.count
        if recentCount < recent.count { recentCount += 1 }
    }

    private func typicalAmplitude() -> Double {
        let copy = Array(recent[0..<recentCount]).sorted()
        return copy[recentCount / 2]
    }
}
