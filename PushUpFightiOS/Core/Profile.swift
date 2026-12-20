import Foundation
import SwiftUI

/// Dados do jogador guardados no aparelho (equivale ao SharedPreferences "profile" do Android).
final class Profile: ObservableObject {
    static let shared = Profile()
    private let d = UserDefaults.standard

    private init() {
        // quem já jogava antes do ranking separado: os pontos antigos ficam na flexão
        if d.object(forKey: "points_pushup") == nil {
            d.set(d.integer(forKey: "points"), forKey: "points_pushup")
            d.set(d.integer(forKey: "wins"), forKey: "wins_pushup")
            d.set(d.integer(forKey: "losses"), forKey: "losses_pushup")
        }
    }

    private func set(_ value: Any?, _ key: String) {
        d.set(value, forKey: key)
        objectWillChange.send()
    }

    var exists: Bool { !id.isEmpty }
    var id: String { d.string(forKey: "id") ?? "" }
    var name: String { d.string(forKey: "name") ?? "" }
    var avatar: Int { d.integer(forKey: "avatar") }
    var photo: String { d.string(forKey: "photo") ?? "" }
    var photoImage: UIImage? { PhotoUtil.decode(photo) }

    func save(id: String, name: String, avatar: Int, photo: String?) {
        set(id, "id"); set(name, "name"); set(avatar, "avatar"); set(photo ?? "", "photo")
    }

    func saveAccount(name: String, avatar: Int, photo: String?) {
        set(name, "name"); set(avatar, "avatar"); set(photo ?? "", "photo")
    }

    // Aparência
    var appColor: Int {
        let c = d.integer(forKey: "appColor")
        return c < 0 || c >= AppTheme.names.count ? 0 : c
    }
    var font: Int {
        var f = d.integer(forKey: "font")
        if !d.bool(forKey: "fontV2") {
            f = AppFonts.fromOld(f)
            d.set(f, forKey: "font"); d.set(true, forKey: "fontV2")
        }
        return f < 0 || f >= AppFonts.count ? 0 : f
    }
    var frame: Int { Frames.clean(d.integer(forKey: "frame")) }

    func saveLook(appColor: Int, font: Int, frame: Int) {
        set(appColor, "appColor"); set(font, "font"); set(frame, "frame")
    }

    // Esqueleto
    var skeletonColor: UInt32 {
        let v = d.object(forKey: "skeletonColor") as? Int
        return v.map { UInt32(truncatingIfNeeded: $0) } ?? SkeletonStyle.defaultColor
    }

    func saveStyle(skeletonColor: UInt32) {
        set(Int(skeletonColor), "skeletonColor")
    }

    // Configurações
    var voiceEnabled: Bool {
        get { d.bool(forKey: "voice") }
        set { set(newValue, "voice") }
    }

    // Moedas, pontos e placar
    var coins: Int { d.integer(forKey: "coins") }
    var points: Int { d.integer(forKey: "points") }
    var wins: Int { d.integer(forKey: "wins") }
    var losses: Int { d.integer(forKey: "losses") }

    func pointsIn(_ e: String) -> Int { d.integer(forKey: "points_" + Exercise.clean(e)) }
    func winsIn(_ e: String) -> Int { d.integer(forKey: "wins_" + Exercise.clean(e)) }
    func lossesIn(_ e: String) -> Int { d.integer(forKey: "losses_" + Exercise.clean(e)) }

    func addWin(coins: Int, points: Int, exercise: String) {
        let k = Exercise.clean(exercise)
        d.set(self.coins + coins, forKey: "coins")
        d.set(self.points + points, forKey: "points")
        d.set(wins + 1, forKey: "wins")
        d.set(pointsIn(k) + points, forKey: "points_" + k)
        d.set(winsIn(k) + 1, forKey: "wins_" + k)
        objectWillChange.send()
    }

    func addLoss(exercise: String) {
        let k = Exercise.clean(exercise)
        d.set(losses + 1, forKey: "losses")
        d.set(lossesIn(k) + 1, forKey: "losses_" + k)
        objectWillChange.send()
    }

    // Loja
    func owns(_ key: String) -> Bool { (d.stringArray(forKey: "owned") ?? []).contains(key) }

    /// Retorna false se não tiver moedas suficientes.
    func buy(_ key: String, price: Int) -> Bool {
        if coins < price { return false }
        var owned = d.stringArray(forKey: "owned") ?? []
        if !owned.contains(key) { owned.append(key) }
        d.set(coins - price, forKey: "coins")
        d.set(owned, forKey: "owned")
        objectWillChange.send()
        return true
    }
}
