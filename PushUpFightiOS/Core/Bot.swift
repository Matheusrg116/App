import Foundation

final class Bot {
    private var repsPerMinute: Double
    private var nextRepTime: Int64 = 0
    private var score = 0

    convenience init(level: String, userAverage: Double) {
        self.init(level: level, userAverage: userAverage, speedFactor: 1.0)
    }

    init(level: String, userAverage: Double, speedFactor: Double) {
        switch level {
        case "EASY": repsPerMinute = 12 * speedFactor
        case "HARD": repsPerMinute = 28 * speedFactor
        case "ADVANCED": repsPerMinute = 42 * speedFactor
        default: repsPerMinute = userAverage * 1.05   // ADAPTIVE
        }
        if repsPerMinute < 5 { repsPerMinute = 5 }
        nextRepTime = interval()
    }

    /// Bot da campanha: velocidade escolhida direto (repetições por minuto).
    init(repsPerMinute: Double) {
        self.repsPerMinute = repsPerMinute
        nextRepTime = interval()
    }

    private func interval() -> Int64 {
        let base = 60000.0 / repsPerMinute
        return Int64(base * (0.8 + Double.random(in: 0..<1) * 0.4))
    }

    func update(elapsedMs: Int64) -> Int {
        while elapsedMs >= nextRepTime {
            score += 1
            nextRepTime += interval()
        }
        return score
    }
}
