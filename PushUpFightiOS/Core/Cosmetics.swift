import SwiftUI

enum Avatars {
    static let list = [
        "😀", "😎", "🦁", "🐯", "🐺", "🦊", "🐼", "🦅",
        "🐻", "🐸", "🐵", "🦄", "🐲", "🦈", "🐙", "🦉",
        "🤖", "👽", "👻", "💀", "🥷", "🧙", "🧛", "🦸",
        "🔥", "⚡", "💎", "🚀", "🏆", "⭐", "🌵", "🍀"
    ]
    static func get(_ n: Int) -> String { n < 0 || n >= list.count ? list[0] : list[n] }
}

/// Decorações da foto de perfil (prêmio por derrotar chefes da campanha).
enum Frames {
    static let none = 0, halo = 1, laurel = 2, ring = 3, crown = 4
    static let names = ["Sem decoração", "Auréola", "Louro", "Círculo de ouro", "Coroa de ouro"]
    static let hints = ["", "Derrote o chefe da Vila", "Derrote o chefe da Academia",
                        "Derrote o Rei da Arena", "Vença a fase especial final"]

    static func zoneFor(_ frame: Int) -> Int { frame - 1 }
    static func isUnlocked(_ frame: Int) -> Bool {
        if frame <= none { return true }
        if frame > crown { return false }
        return CampaignProgress.shared.isZoneCleared(zoneFor(frame))
    }
    static func clean(_ frame: Int) -> Int { frame < none || frame > crown ? none : frame }
}

/// Fontes do nome (mesma lista e mesma ordem do Android: o número é salvo no servidor).
enum AppFonts {
    static let names = ["Padrão", "Elegante", "Condensada", "Pesada", "Estilo GTA", "Esportiva"]
    static var count: Int { names.count }

    /// Converte o número da lista antiga (10 fontes) para a nova (6).
    static func fromOld(_ old: Int) -> Int {
        switch old {
        case 1, 7: return 1
        case 3: return 2
        case 6: return 3
        case 8: return 4
        case 9: return 5
        default: return 0
        }
    }

    static func font(_ index: Int, size: CGFloat) -> Font {
        switch index {
        case 1: return .system(size: size, weight: .bold, design: .serif)
        case 2: return .custom("AvenirNextCondensed-Bold", size: size)
        case 3: return .system(size: size, weight: .black)
        case 4: return .custom("BowlbyOne-Regular", size: size)
        case 5: return .custom("BebasNeue-Regular", size: size)
        default: return .system(size: size, weight: .semibold)
        }
    }
}

enum SkeletonStyle {
    static let defaultColor: UInt32 = 0x9B8CFF
    /// Só 5 cores grátis; as outras estão na loja.
    static let colors: [UInt32] = [0x9B8CFF, 0x5AA9FF, 0x4ADE80, 0xFF6B81, 0xF2F1F8]
    // Loja (igual ao Android)
    static let shopColors: [UInt32] = [
        0xFF9F43, 0xFFD02E, 0x2DD4BF, 0xA1887F, 0xB0BEC5,
        0xFF5CCB, 0x22E5FF, 0xE040FB, 0x3D5AFE, 0x00C853,
        0xFF1744, 0x7C4DFF, 0xB8FF3A, 0xF5C542]
    static let shopColorNames = ["Laranja", "Amarelo", "Turquesa", "Marrom", "Prata",
                                 "Rosa", "Ciano", "Magenta", "Azul royal", "Esmeralda",
                                 "Vermelho vivo", "Roxo forte", "Lima", "Ouro"]
    static let shopColorPrices = [50, 50, 60, 60, 70, 80, 80, 100, 100, 120, 120, 150, 150, 250]
    static func colorKey(_ c: UInt32) -> String { "c" + String(c | 0xFF000000, radix: 16) }

    static func ownedColors(_ profile: Profile) -> [UInt32] {
        colors + shopColors.filter { profile.owns(colorKey($0)) }
    }
}
