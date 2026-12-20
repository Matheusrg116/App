import SwiftUI

struct CampaignView: View {
    @EnvironmentObject var router: Router
    @ObservedObject private var progress = CampaignProgress.shared
    @ObservedObject private var profile = Profile.shared
    @State private var message: String?
    @State private var selected: Int?

    private static let zoneColors: [Color] = [
        Color(red: 0.35, green: 0.66, blue: 1.0), Color(red: 0.29, green: 0.87, blue: 0.5),
        Color(red: 0.88, green: 0.25, blue: 0.98), Color(red: 1.0, green: 0.82, blue: 0.18)]
    private static let bossColor = Color(red: 1.0, green: 0.33, blue: 0.44)

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                Text(progress.totalStars >= Campaign.throneStars
                     ? "👑 Trono Dourado liberado depois do Rei da Arena!"
                     : "👑 Para abrir o Trono Dourado: \(Campaign.throneStars) ★ (você tem \(progress.totalStars))")
                    .font(.system(size: 12)).foregroundColor(AppColor.textMuted)
                ForEach(0..<Campaign.zones.count, id: \.self) { zone in zoneSection(zone) }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Campanha")
        .toast($message)
        .alert(selected.map { "Fase \($0 + 1) · \(Campaign.stages[$0].name)" } ?? "",
               isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
            Button("Jogar") { if let i = selected { play(i) } }
            Button("Fechar", role: .cancel) {}
        } message: {
            if let i = selected { Text(details(i)) }
        }
    }

    private var header: some View {
        let total = Campaign.stages.count * 3
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("⚔ Vença os bots, ganhe estrelas e derrote os chefes")
                        .font(.system(size: 13)).foregroundColor(AppColor.textMuted)
                }
                Spacer()
                Text("★ \(progress.totalStars)/\(total)")
                    .font(.system(size: 16, weight: .heavy)).foregroundColor(AppColor.gold)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(AppColor.surface).clipShape(Capsule())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(AppColor.stroke)
                    Capsule().fill(AppColor.gold)
                        .frame(width: geo.size.width * CGFloat(progress.totalStars) / CGFloat(max(total, 1)))
                }
            }.frame(height: 8)
        }
    }

    private func zoneSection(_ zone: Int) -> some View {
        let start = Campaign.zoneStart(zone)
        let size = Campaign.zoneSize(zone)
        let cleared = progress.isZoneCleared(zone)
        let color = cleared ? AppColor.gold : Self.zoneColors[zone % Self.zoneColors.count]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(Campaign.zoneIcons[zone])  \(Campaign.zones[zone])")
                    .font(.system(size: 17, weight: .heavy)).foregroundColor(color)
                Spacer()
                Text(cleared ? "✓ completa" : "\(progress.zoneCleared(zone))/\(size)")
                    .font(.system(size: 13, weight: .semibold)).foregroundColor(color)
            }
            Text("🎁 Prêmio do chefe: \(Campaign.zonePrizes[zone])")
                .font(.system(size: 12)).foregroundColor(AppColor.textMuted)

            ForEach(start..<(start + size), id: \.self) { i in stageRow(i) }
        }
        .padding(14)
        .background(color.opacity(0.08))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(color.opacity(0.5), lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func stageRow(_ i: Int) -> some View {
        let stage = Campaign.stages[i]
        let unlocked = progress.isUnlocked(i)
        let stars = progress.stars(i)
        let main = stage.boss ? Self.bossColor : AppTheme.accent(profile.appColor)
        let current = unlocked && stars == 0
        return HStack(spacing: 12) {
            ZStack {
                Circle().fill(stars > 0 ? main : (unlocked ? main.opacity(0.25) : AppColor.surfaceAlt))
                Circle().stroke(stars > 0 ? Color.white : (unlocked ? main : AppColor.stroke), lineWidth: 2.5)
                Text(unlocked ? "\(i + 1)" : "🔒")
                    .font(.system(size: 18, weight: .black)).foregroundColor(.white)
            }
            .frame(width: stage.boss ? 50 : 44, height: stage.boss ? 50 : 44)
            .overlay(alignment: .top) { if stage.boss { Text("👑").font(.system(size: 16)).offset(y: -14) } }
            .shadow(color: unlocked ? main.opacity(0.6) : .clear, radius: current ? 8 : 4)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(stage.name).font(.system(size: 15, weight: .bold))
                        .foregroundColor(unlocked ? AppColor.text : AppColor.textMuted)
                    if current { Text("🚩").font(.system(size: 14)) }
                }
                Text(unlocked || i != Campaign.stages.count - 1 ? "vs \(stage.opponent)" : "🔒 \(Campaign.throneStars) ★ para abrir")
                    .font(.system(size: 12)).foregroundColor(AppColor.textMuted)
            }
            Spacer()
            Text(String(repeating: "★", count: stars) + String(repeating: "☆", count: 3 - stars))
                .font(.system(size: 16)).foregroundColor(AppColor.gold)
        }
        .padding(10)
        .background(AppColor.surface.opacity(unlocked ? 0.9 : 0.5))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(current ? main : Color.clear, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .onTapGesture {
            if !unlocked {
                if i == Campaign.stages.count - 1 && progress.stars(i - 1) > 0 {
                    message = "🔒 Junte \(Campaign.throneStars) estrelas (você tem \(progress.totalStars)) para abrir o Trono."
                } else { message = "🔒 Vença a fase anterior para abrir esta." }
                return
            }
            selected = i
        }
    }

    private func details(_ i: Int) -> String {
        let s = Campaign.stages[i]
        let zone = Campaign.zoneOf(i)
        var t = "★☆☆  Vença o bot\n★★☆  Vença com 8 flexões de vantagem\n★★★  Vença com 16 flexões de vantagem"
        if s.boss { t += "\n\n\(Campaign.zoneIcons[zone]) Chefe! Prêmio da foto: \(Campaign.zonePrizes[zone])" }
        if i == Campaign.stages.count - 1 { t += "\n⚠ Fase especial: muito difícil!" }
        t += "\n\nAdversário: \(s.opponent)"
        return t
    }

    private func play(_ i: Int) {
        var config = GameConfig()
        config.campaignStage = i
        config.exercise = Exercise.pushup   // a campanha é de flexão (igual ao Android)
        config.opponentName = Campaign.stages[i].opponent
        router.push(.game(config))
    }
}
