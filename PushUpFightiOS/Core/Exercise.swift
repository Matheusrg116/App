import Foundation

/// Os exercícios do jogo.
enum Exercise {
    static let pushup = "pushup"
    static let squat = "squat"
    static let all = [pushup, squat]

    static func name(_ e: String) -> String { e == squat ? "Agachamento" : "Flexão" }
    static func plural(_ e: String) -> String { e == squat ? "agachamentos" : "flexões" }
    static func emoji(_ e: String) -> String { e == squat ? "🦵" : "💪" }
    static func clean(_ e: String?) -> String { e == squat ? squat : pushup }

    /// Regra da votação (igual ao Android):
    ///  - ninguém votou: sorteia; só um votou: vale o voto; iguais: vale; diferentes: sorteia entre os dois.
    static func decide(_ a: String?, _ b: String?) -> String {
        if a == nil && b == nil { return all.randomElement()! }
        guard let a = a else { return b! }
        guard let b = b else { return a }
        if a == b { return a }
        return Bool.random() ? a : b
    }
}
