import Foundation

/// As fases da campanha: cada fase é um bot diferente, cada vez mais rápido.
enum Campaign {
    struct Stage {
        let name: String
        let opponent: String
        let botSpeed: Double
        let coins: Int
        let points: Int
        let boss: Bool
    }

    static let zones = ["VILA", "ACADEMIA", "ARENA", "TRONO"]
    static let stagesPerZone = 4
    /// Estrelas (somando as 12 primeiras fases) para abrir o Trono Dourado.
    static let throneStars = 24
    static let zonePrizes = ["Auréola", "Louro", "Círculo de ouro", "Coroa de ouro"]
    static let zoneIcons = ["😇", "🌿", "✨", "👑"]

    static func zoneStart(_ zone: Int) -> Int { zone * stagesPerZone }
    static func zoneSize(_ zone: Int) -> Int { zone >= zones.count - 1 ? 1 : stagesPerZone }
    static func zoneOf(_ stage: Int) -> Int { min(stage / stagesPerZone, zones.count - 1) }
    static func bossOf(_ zone: Int) -> Int { zoneStart(zone) + zoneSize(zone) - 1 }

    static let stages: [Stage] = [
        Stage(name: "Primeiro treino", opponent: "Novato", botSpeed: 8, coins: 20, points: 5, boss: false),
        Stage(name: "Aquecimento", opponent: "Júnior", botSpeed: 11, coins: 25, points: 7, boss: false),
        Stage(name: "Ritmo", opponent: "Rafa", botSpeed: 14, coins: 30, points: 9, boss: false),
        Stage(name: "Chefe da Vila", opponent: "Brutus", botSpeed: 17, coins: 90, points: 20, boss: true),

        Stage(name: "Força", opponent: "Leo", botSpeed: 20, coins: 40, points: 12, boss: false),
        Stage(name: "Resistência", opponent: "Maya", botSpeed: 23, coins: 45, points: 14, boss: false),
        Stage(name: "Explosão", opponent: "Thor", botSpeed: 26, coins: 55, points: 16, boss: false),
        Stage(name: "Chefe da Academia", opponent: "Titã", botSpeed: 29, coins: 140, points: 35, boss: true),

        Stage(name: "Elite", opponent: "Kaizen", botSpeed: 33, coins: 65, points: 20, boss: false),
        Stage(name: "Sem descanso", opponent: "Vulcano", botSpeed: 37, coins: 75, points: 22, boss: false),
        Stage(name: "Mestre", opponent: "Sensei", botSpeed: 41, coins: 85, points: 24, boss: false),
        Stage(name: "Rei da Arena", opponent: "O Irmão", botSpeed: 46, coins: 250, points: 70, boss: true),

        Stage(name: "Trono Dourado", opponent: "Rei Supremo", botSpeed: 54, coins: 500, points: 150, boss: true)
    ]

    /// 1 estrela por vencer, 2 com 8 de vantagem, 3 com 16.
    static func starsFor(_ difference: Int) -> Int {
        if difference >= 16 { return 3 }
        if difference >= 8 { return 2 }
        return 1
    }
}

/// Guarda no aparelho quantas estrelas o jogador ganhou em cada fase.
final class CampaignProgress: ObservableObject {
    static let shared = CampaignProgress()
    private let defaults = UserDefaults.standard

    func stars(_ stage: Int) -> Int { defaults.integer(forKey: "campaign_stars_\(stage)") }

    func setStars(_ stage: Int, _ stars: Int) {
        if stars > self.stars(stage) {
            defaults.set(stars, forKey: "campaign_stars_\(stage)")
            objectWillChange.send()
        }
    }

    func isUnlocked(_ stage: Int) -> Bool {
        if stage == 0 { return true }
        if stage == Campaign.stages.count - 1 && totalStars < Campaign.throneStars { return false }
        return stars(stage - 1) > 0
    }

    var totalStars: Int { (0..<Campaign.stages.count).reduce(0) { $0 + stars($1) } }

    func isZoneCleared(_ zone: Int) -> Bool {
        if zone < 0 || zone >= Campaign.zones.count { return false }
        return stars(Campaign.bossOf(zone)) > 0
    }

    func zoneCleared(_ zone: Int) -> Int {
        let first = Campaign.zoneStart(zone)
        return (first..<(first + Campaign.zoneSize(zone))).filter { stars($0) > 0 }.count
    }
}
