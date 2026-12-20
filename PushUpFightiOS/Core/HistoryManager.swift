import Foundation

final class HistoryManager {
    private let d = UserDefaults.standard
    private let maxGames = 100

    private func scoresKey(_ e: String) -> String { e == Exercise.squat ? "scores_squat" : "scores" }

    func saveGame(level: String, myScore: Int, botScore: Int, exercise: String = Exercise.pushup) {
        saveLine("Bot " + levelName(level), myScore, botScore, exercise)
    }

    func saveOnlineGame(opponent: String, myScore: Int, friendScore: Int, exercise: String = Exercise.pushup) {
        saveLine(opponent, myScore, friendScore, exercise)
    }

    private func saveLine(_ opponentIn: String, _ myScore: Int, _ otherScore: Int, _ exercise: String) {
        var opponent = opponentIn
        if exercise == Exercise.squat { opponent += " · Agachamento" }
        let result = myScore > otherScore ? "Vitória" : (myScore < otherScore ? "Derrota" : "Empate")
        let f = DateFormatter()
        f.dateFormat = "dd/MM HH:mm"
        let line = "\(f.string(from: Date())) - \(opponent): \(myScore) x \(otherScore) (\(result))"

        var lines = [line] + games
        if lines.count > maxGames { lines = Array(lines.prefix(maxGames)) }
        d.set(lines, forKey: "history_games")

        // guarda as últimas 5 pontuações para adaptar o bot
        var scores = (d.string(forKey: scoresKey(exercise)) ?? "")
            .split(separator: ",").map(String.init)
        scores.insert(String(myScore), at: 0)
        d.set(scores.prefix(5).joined(separator: ","), forKey: scoresKey(exercise))
    }

    /// Partidas, da mais nova para a mais antiga.
    var games: [String] { d.stringArray(forKey: "history_games") ?? [] }

    func averageScore(_ exercise: String = Exercise.pushup) -> Double {
        let fallback: Double = exercise == Exercise.squat ? 25 : 20
        let parts = (d.string(forKey: scoresKey(exercise)) ?? "").split(separator: ",")
        let nums = parts.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        if nums.isEmpty { return fallback }
        return Double(nums.reduce(0, +)) / Double(nums.count)
    }

    private func levelName(_ level: String) -> String {
        switch level {
        case "EASY": return "Fácil"
        case "HARD": return "Difícil"
        case "ADVANCED": return "Avançado"
        default: return "Adaptativo"
        }
    }
}

enum Rewards {
    static func coinsFor(online: Bool, level: String?) -> Int {
        if online { return 40 }
        switch level ?? "EASY" {
        case "HARD": return 30
        case "ADVANCED": return 50
        case "ADAPTIVE": return 35
        default: return 15
        }
    }

    static func pointsFor(online: Bool, level: String?) -> Int {
        if online { return 25 }
        switch level ?? "EASY" {
        case "HARD": return 20
        case "ADVANCED": return 30
        case "ADAPTIVE": return 20
        default: return 10
        }
    }

    /// Guarda a vitória no aparelho e manda os pontos para o ranking online.
    static func giveWin(coins: Int, points: Int, exercise: String) {
        Profile.shared.addWin(coins: coins, points: points, exercise: exercise)
        Backend.shared.syncRanking()
    }
}
