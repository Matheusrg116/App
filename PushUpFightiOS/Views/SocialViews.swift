import SwiftUI
import FirebaseFirestore

// MARK: - Amigos

struct FriendsView: View {
    @EnvironmentObject var router: Router
    @State private var friends: [FriendItem] = []
    @State private var registration: ListenerRegistration?
    @State private var names: [String: UserEntry] = [:]
    @State private var sending = false
    @State private var waitingFor: String?       // nome do amigo enquanto espera a resposta
    @State private var waitRequestId: String?
    @State private var statusReg: ListenerRegistration?
    @State private var timeoutTask: Task<Void, Never>?
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text(friends.count == 1 ? "1 amigo" : "\(friends.count) amigos")
                    .font(.system(size: 12, weight: .bold)).foregroundColor(AppColor.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if friends.isEmpty {
                    Text("Você ainda não tem amigos. Toque em Adicionar na tela inicial.")
                        .foregroundColor(AppColor.textMuted).padding(.top, 30)
                }
                ForEach(friends) { f in row(f) }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Amigos")
        .toast($message)
        .onAppear {
            registration = Backend.shared.listenFriends(me: Profile.shared.id) { friends = $0 }
        }
        .onDisappear {
            registration?.remove()
            cancelWaiting(declineRequest: true)
        }
        .alert("Esperando \(waitingFor ?? "")...", isPresented: Binding(
            get: { waitingFor != nil }, set: { _ in })) {
            Button("Cancelar", role: .cancel) { cancelWaiting(declineRequest: true) }
        } message: {
            Text("O desafio apareceu na tela inicial do seu amigo. Ele tem 3 minutos para aceitar.")
        }
    }

    private func row(_ f: FriendItem) -> some View {
        let entry = names[f.id]
        return HStack(spacing: 12) {
            UserAvatar(userId: f.id, fallback: f.avatar, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry?.name ?? f.name)
                    .font(AppFonts.font(entry?.font ?? 0, size: 17)).foregroundColor(AppColor.text)
                Text("ID \(f.id)").font(.system(size: 12)).foregroundColor(AppColor.textMuted)
            }
            Spacer()
            Button("⚔️ Desafiar") { challenge(f, name: entry?.name ?? f.name) }
                .buttonStyle(PrimaryButtonStyle())
                .frame(width: 130, height: 42)
                .font(.system(size: 13))
        }
        .card()
        .task(id: f.id) { names[f.id] = await Backend.shared.user(f.id) }
    }

    private func challenge(_ f: FriendItem, name: String) {
        if sending || waitingFor != nil { return }
        sending = true
        let friendName = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Seu amigo" : name
        let matchId = UUID().uuidString
        Task {
            do {
                let requestId = try await Backend.shared.sendChallenge(to: f.id, matchId: matchId)
                sending = false
                waitRequestId = requestId
                waitingFor = friendName
                statusReg = Backend.shared.listenStatus(requestId: requestId) { status in
                    if status == "accepted" {
                        cancelWaiting(declineRequest: false)
                        var config = GameConfig()
                        config.matchId = matchId
                        config.opponentId = f.id
                        config.opponentName = friendName
                        config.host = true
                        router.push(.game(config))
                    } else if status == "declined", waitingFor != nil {
                        cancelWaiting(declineRequest: false)
                        message = "\(friendName) recusou o desafio."
                    }
                }
                // o desafio dura 3 minutos
                timeoutTask = Task {
                    try? await Task.sleep(nanoseconds: UInt64(RequestItem.challengeLife) * 1_000_000)
                    if !Task.isCancelled, waitingFor != nil {
                        cancelWaiting(declineRequest: true)
                        message = "Seu amigo não respondeu ao desafio."
                    }
                }
            } catch {
                sending = false
                message = "Sem internet ou erro no servidor."
            }
        }
    }

    private func cancelWaiting(declineRequest: Bool) {
        timeoutTask?.cancel(); timeoutTask = nil
        statusReg?.remove(); statusReg = nil
        if declineRequest, let id = waitRequestId { Backend.shared.decline(requestId: id) }
        waitRequestId = nil
        waitingFor = nil
    }
}

// MARK: - Adicionar amigo

struct AddFriendView: View {
    @ObservedObject private var profile = Profile.shared
    @State private var friendId = ""
    @State private var found: (id: String, entry: UserEntry)?
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 6) {
                    Text("Seu ID").font(.system(size: 12)).foregroundColor(AppColor.textMuted)
                    Text(profile.id).font(.system(size: 31, weight: .heavy)).foregroundColor(AppColor.text)
                    Button("Copiar ID") {
                        UIPasteboard.general.string = profile.id
                        message = "ID copiado!"
                    }.buttonStyle(SecondaryButtonStyle())
                }
                .frame(maxWidth: .infinity).card()

                SectionLabel(text: "Procurar amigo")
                TextField("ID do amigo", text: $friendId)
                    .keyboardType(.numberPad)
                    .padding(14).background(AppColor.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .foregroundColor(AppColor.text)
                Button(busy ? "Procurando..." : "Procurar") { search() }
                    .buttonStyle(PrimaryButtonStyle(enabled: !busy)).disabled(busy)

                if let found = found {
                    HStack(spacing: 12) {
                        AvatarView(avatar: found.entry.avatar, photo: found.entry.photo,
                                   frame: found.entry.frame, size: 52)
                        Text(found.entry.name ?? "Jogador")
                            .font(AppFonts.font(found.entry.font, size: 18)).foregroundColor(AppColor.text)
                        Spacer()
                    }.card()
                    Button("Enviar pedido de amizade") { sendRequest(found.id) }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Adicionar amigos")
        .toast($message)
    }

    private func search() {
        let id = friendId.trimmingCharacters(in: .whitespaces)
        if id.isEmpty { message = "Escreva o ID do amigo."; return }
        if id == profile.id { message = "Esse é o seu próprio ID."; return }
        busy = true
        found = nil
        Task {
            defer { busy = false }
            do {
                Backend.shared.forget(id)
                guard let entry = await Backend.shared.user(id) else { message = "ID não encontrado."; return }
                if try await Backend.shared.areFriends(me: profile.id, other: id) {
                    message = "Vocês já são amigos."
                    return
                }
                found = (id, entry)
            } catch {
                message = "Sem internet ou erro no servidor."
            }
        }
    }

    private func sendRequest(_ id: String) {
        Task {
            do {
                try await Backend.shared.sendFriendRequest(to: id)
                message = "Pedido enviado!"
                found = nil
            } catch {
                message = "Sem internet ou erro no servidor."
            }
        }
    }
}

// MARK: - Ranking

struct RankingView: View {
    @ObservedObject private var profile = Profile.shared
    @State private var selected = Exercise.pushup
    @State private var entries: [RankEntry] = []
    @State private var status: String? = "Carregando..."

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Picker("", selection: $selected) {
                    ForEach(Exercise.all, id: \.self) { Text(Exercise.emoji($0) + " " + Exercise.name($0)).tag($0) }
                }.pickerStyle(.segmented)

                SectionLabel(text: "Melhores em \(Exercise.name(selected))")
                if let status = status {
                    Text(status).foregroundColor(AppColor.textMuted).padding(.top, 20)
                }
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, e in
                    HStack(spacing: 12) {
                        Text("\(index + 1)").font(.system(size: 16, weight: .heavy))
                            .foregroundColor(medal(index)).frame(width: 30)
                        AvatarView(avatar: e.avatar, photo: e.photo, frame: e.frame, size: 44)
                        VStack(alignment: .leading) {
                            Text(e.name).font(AppFonts.font(e.font, size: 16)).foregroundColor(AppColor.text)
                            Text("\(e.points) pts").font(.system(size: 12))
                                .foregroundColor(AppTheme.light(profile.appColor))
                        }
                        Spacer()
                    }
                    .card()
                    .overlay(RoundedRectangle(cornerRadius: 18)
                        .stroke(e.id == profile.id ? AppTheme.accent(profile.appColor) : .clear, lineWidth: 2))
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Ranking")
        .task(id: selected) { await load() }
    }

    private func medal(_ i: Int) -> Color {
        i == 0 ? AppColor.gold : (i == 1 ? AppColor.silver : (i == 2 ? AppColor.bronze : AppColor.textMuted))
    }

    private func load() async {
        status = "Carregando..."
        entries = []
        do {
            let result = try await Backend.shared.ranking(exercise: selected)
            entries = result
            status = result.isEmpty
                ? "Ninguém no ranking de \(Exercise.name(selected).lowercased()) ainda. Ganhe uma partida!"
                : nil
        } catch {
            status = "Não consegui carregar o ranking. Confira a internet e as regras do Firebase."
        }
    }
}

// MARK: - Histórico

struct HistoryView: View {
    @State private var games = HistoryManager().games

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if games.isEmpty {
                    Text("Nenhuma partida ainda.").foregroundColor(AppColor.textMuted).padding(.top, 40)
                }
                ForEach(Array(games.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 13)).foregroundColor(color(for: line))
                        .frame(maxWidth: .infinity, alignment: .leading).card()
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Histórico")
    }

    private func color(for line: String) -> Color {
        if line.hasSuffix("(Vitória)") { return AppColor.win }
        if line.hasSuffix("(Derrota)") { return AppColor.red }
        return AppColor.text
    }
}

// MARK: - Loja

struct ShopView: View {
    @ObservedObject private var profile = Profile.shared
    @State private var pending: (name: String, price: Int, key: String)?
    @State private var message: String?
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("🪙 \(profile.coins) moedas")
                    .font(.system(size: 20, weight: .heavy)).foregroundColor(AppColor.gold)

                SectionLabel(text: "Cores do esqueleto")
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(0..<SkeletonStyle.shopColors.count, id: \.self) { i in
                        let c = SkeletonStyle.shopColors[i]
                        item(preview: AnyView(Circle().fill(Color(hex: c)).frame(width: 40, height: 40)),
                             name: SkeletonStyle.shopColorNames[i],
                             price: SkeletonStyle.shopColorPrices[i], key: SkeletonStyle.colorKey(c))
                    }
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Loja")
        .toast($message)
        .alert("Comprar \(pending?.name ?? "")?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button("Comprar") {
                if let p = pending {
                    message = profile.buy(p.key, price: p.price)
                        ? "Comprado! Equipe em Personalizações."
                        : "Você não tem moedas suficientes."
                }
                pending = nil
            }
            Button("Cancelar", role: .cancel) { pending = nil }
        } message: {
            Text("\(pending?.price ?? 0) moedas. Você tem \(profile.coins).")
        }
    }

    private func item(preview: AnyView, name: String, price: Int, key: String) -> some View {
        let owned = profile.owns(key)
        return VStack(spacing: 6) {
            preview
            Text(name).font(.system(size: 12, weight: .semibold)).foregroundColor(AppColor.text)
            Text(owned ? "Comprado" : "\(price) moedas")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(owned ? AppColor.textMuted : AppColor.gold)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(owned ? AppColor.surfaceAlt : AppColor.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppColor.stroke, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { if !owned { pending = (name, price, key) } }
    }
}
