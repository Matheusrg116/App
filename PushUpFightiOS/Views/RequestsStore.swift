import SwiftUI
import FirebaseFirestore

/// Fica de olho nos pedidos que chegam (desafios e amizades) e aceita/recusa.
final class RequestsStore: ObservableObject {
    @Published var requests: [RequestItem] = []
    @Published var popup: RequestItem?
    @Published var toast: String?

    private var registration: ListenerRegistration?
    private var alreadyShown = Set<String>()
    private var ticker: Timer?

    var waiting: [RequestItem] { requests.filter { !$0.isExpired } }

    func start() {
        let me = Profile.shared.id
        guard !me.isEmpty, registration == nil else { return }
        registration = Backend.shared.listenRequests(to: me) { [weak self] items in
            guard let self = self else { return }
            let valid = items.filter { !$0.isExpired }
            self.requests = items.sorted { $0.sentMillis > $1.sentMillis }

            // quem desafiou desistiu enquanto o pop-up estava aberto
            if let current = self.popup, !valid.contains(where: { $0.id == current.id }) {
                self.popup = nil
                self.toast = "Quem desafiou cancelou o desafio."
            }
            // desafio novo = pop-up (uma vez para cada desafio)
            if self.popup == nil,
               let newest = valid.filter({ $0.isChallenge && !self.alreadyShown.contains($0.id) })
                                 .max(by: { $0.sentMillis < $1.sentMillis }) {
                self.alreadyShown.insert(newest.id)
                self.popup = newest
            }
        }
        // some o que expirou, mesmo sem mudança no servidor
        ticker = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    func stop() {
        registration?.remove()
        registration = nil
        ticker?.invalidate()
        ticker = nil
        popup = nil
    }

    func decline(_ r: RequestItem) {
        if popup?.id == r.id { popup = nil }
        Backend.shared.decline(requestId: r.id)
    }

    func accept(_ r: RequestItem, router: Router) {
        if popup?.id == r.id { popup = nil }
        Task { @MainActor in
            do {
                if r.isChallenge {
                    if try await Backend.shared.acceptChallenge(r) {
                        var config = GameConfig()
                        config.matchId = r.matchId
                        config.opponentId = r.from
                        config.opponentName = r.fromName
                        config.host = false
                        router.push(.game(config))
                    } else {
                        toast = "Esse desafio não está mais disponível."
                    }
                } else {
                    try await Backend.shared.acceptFriend(r)
                    toast = "Agora vocês são amigos!"
                }
            } catch {
                toast = "Erro. Tente de novo."
            }
        }
    }
}

/// Cartão de pedido (usado na tela inicial e em Mensagens).
struct RequestRow: View {
    let request: RequestItem
    var compact = false
    @ObservedObject var store: RequestsStore
    @EnvironmentObject var router: Router
    @ObservedObject private var profile = Profile.shared

    var body: some View {
        let challenge = request.isChallenge
        HStack(alignment: .center, spacing: 12) {
            UserAvatar(userId: request.from, fallback: request.fromAvatar, size: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(challenge ? "⚔️ DUELO" : "👋 PEDIDO DE AMIZADE")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(challenge ? AppColor.gold : AppTheme.light(profile.appColor))
                Text(challenge ? "\(request.displayName) chamou você para um duelo!"
                               : "\(request.displayName) quer ser seu amigo!")
                    .font(.system(size: 13, weight: .semibold)).foregroundColor(AppColor.text)
                HStack(spacing: 8) {
                    Button(challenge ? "Aceitar duelo" : "Aceitar") { store.accept(request, router: router) }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("Recusar") { store.decline(request) }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .frame(height: 38)
                .font(.system(size: 12))
            }
        }
        .card()
    }
}

/// Pop-up que aparece na tela inicial quando alguém desafia você.
struct ChallengeDialog: View {
    let request: RequestItem
    @ObservedObject var store: RequestsStore
    @EnvironmentObject var router: Router
    @State private var left: Int64 = RequestItem.challengeLife
    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 14) {
            UserAvatar(userId: request.from, fallback: request.fromAvatar, size: 84)
            Text(request.displayName).font(.system(size: 20, weight: .heavy)).foregroundColor(AppColor.text)
            Text("chamou você para um duelo!").foregroundColor(AppColor.textMuted)
            let s = Int((left + 999) / 1000)
            Text(String(format: "Expira em %d:%02d", s / 60, s % 60))
                .font(.system(size: 12, weight: .bold)).foregroundColor(AppColor.gold)
            HStack(spacing: 10) {
                Button("Recusar") { store.decline(request) }.buttonStyle(SecondaryButtonStyle())
                Button("Aceitar") { store.accept(request, router: router) }.buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(22)
        .background(AppColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .padding(30)
        .onReceive(timer) { _ in
            left = request.remaining
            if left <= 0 {
                store.toast = "O desafio expirou."
                store.decline(request)
            }
        }
        .onAppear { left = request.remaining }
    }
}

struct MessagesView: View {
    @StateObject private var store = RequestsStore()
    @ObservedObject private var profile = Profile.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if store.waiting.isEmpty {
                    Text("Nenhuma mensagem por enquanto.")
                        .foregroundColor(AppColor.textMuted).padding(.top, 40)
                }
                ForEach(store.waiting) { r in RequestRow(request: r, store: store) }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Mensagens")
        .toast($store.toast)
        .onAppear { store.start() }
        .onDisappear { store.stop() }
    }
}
