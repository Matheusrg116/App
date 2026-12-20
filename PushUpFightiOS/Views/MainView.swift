import SwiftUI

struct MainView: View {
    @EnvironmentObject var router: Router
    @ObservedObject private var profile = Profile.shared
    @StateObject private var store = RequestsStore()
    @State private var showExercise = false
    @State private var levelFor: String?

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 12) {
                    cover
                    profileCard
                    statsRow
                    notifications

                    SectionLabel(text: "Jogar")
                    Button("🏆  Campanha") { router.push(.campaign) }.buttonStyle(PrimaryButtonStyle())
                    Button("🤖  Duelo contra o bot") { showExercise = true }.buttonStyle(PrimaryButtonStyle())

                    SectionLabel(text: "Social")
                    HStack(spacing: 10) {
                        Button("🛒 Loja") { router.push(.shop) }.buttonStyle(SecondaryButtonStyle())
                        Button("🥇 Ranking") { router.push(.ranking) }.buttonStyle(SecondaryButtonStyle())
                    }
                    HStack(spacing: 10) {
                        Button("👥 Amigos") { router.push(.friends) }.buttonStyle(SecondaryButtonStyle())
                        Button("➕ Adicionar") { router.push(.addFriend) }.buttonStyle(SecondaryButtonStyle())
                    }

                    SectionLabel(text: "Você")
                    HStack(spacing: 10) {
                        Button(store.waiting.isEmpty ? "✉️ Mensagens" : "✉️ Mensagens (\(store.waiting.count))") {
                            router.push(.messages)
                        }.buttonStyle(SecondaryButtonStyle())
                        Button("📜 Histórico") { router.push(.history) }.buttonStyle(SecondaryButtonStyle())
                    }
                    Button("🎨  Personalizações") { router.push(.personalize) }.buttonStyle(SecondaryButtonStyle())
                }
                .padding(16)
            }

            if let popup = store.popup {
                Color.black.opacity(0.6).ignoresSafeArea()
                    .onTapGesture { store.popup = nil }   // tocar fora só fecha: o desafio continua em Mensagens
                ChallengeDialog(request: popup, store: store)
            }
        }
        .screenBackground()
        .navigationBarHidden(true)
        .toast($store.toast)
        .onAppear { store.start() }
        .onDisappear { store.stop() }
        .confirmationDialog("Escolha o exercício", isPresented: $showExercise, titleVisibility: .visible) {
            Button("💪  Flexão") { levelFor = Exercise.pushup }
            Button("🦵  Agachamento") { levelFor = Exercise.squat }
        }
        .confirmationDialog("Escolha o nível do bot",
                            isPresented: Binding(get: { levelFor != nil }, set: { if !$0 { levelFor = nil } }),
                            titleVisibility: .visible) {
            ForEach([("Fácil", "EASY"), ("Difícil", "HARD"), ("Avançado", "ADVANCED"), ("Adaptativo", "ADAPTIVE")],
                    id: \.1) { item in
                Button(item.0) {
                    var config = GameConfig()
                    config.level = item.1
                    config.exercise = levelFor ?? Exercise.pushup
                    levelFor = nil
                    router.push(.game(config))
                }
            }
        }
    }

    private var cover: some View {
        ZStack(alignment: .bottomLeading) {
            Image("Cover").resizable().scaledToFill()
                .frame(height: 150).clipped()
            LinearGradient(colors: [.clear, AppColor.bg.opacity(0.9)], startPoint: .top, endPoint: .bottom)
            Text("OS IRMÃO TREINAM")
                .font(.system(size: 20, weight: .black)).foregroundColor(.white).padding(14)
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var profileCard: some View {
        HStack(spacing: 14) {
            AvatarView(avatar: profile.avatar, photo: profile.photoImage,
                       frame: Frames.isUnlocked(profile.frame) ? profile.frame : 0, size: 62)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name).font(AppFonts.font(profile.font, size: 22)).foregroundColor(AppColor.text)
                Text("ID: \(profile.id)").font(.system(size: 12)).foregroundColor(AppColor.textMuted)
            }
            Spacer()
            Button { router.push(.settings) } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 20))
                    .foregroundColor(AppColor.textMuted)
            }
        }
        .card()
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            stat("🪙", "\(profile.coins)", "moedas", AppColor.gold)
            stat("⭐", "\(profile.points)", "pontos", AppTheme.light(profile.appColor))
        }
    }

    private func stat(_ icon: String, _ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(icon) \(value)").font(.system(size: 20, weight: .heavy)).foregroundColor(color)
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.6), value: value)
            Text(label).font(.system(size: 12)).foregroundColor(AppColor.textMuted)
        }
        .frame(maxWidth: .infinity).card()
    }

    @ViewBuilder private var notifications: some View {
        let items = Array(store.waiting.prefix(4))
        if !items.isEmpty {
            VStack(spacing: 8) {
                ForEach(items) { r in RequestRow(request: r, compact: true, store: store) }
            }
        }
    }
}
