import SwiftUI
import FirebaseFirestore

struct GameResult: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

/// Toda a lógica da partida (equivale ao GameActivity do Android).
final class GameModel: ObservableObject {

    // Constantes iguais às do Android
    private let gameTime: Int64 = 60000
    private let knockoutLeadPushup = 40
    private let knockoutLeadSquat = 30
    private let waitFriendTime: TimeInterval = 30
    private let finalWaitTime: TimeInterval = 5

    let config: GameConfig
    let tracker = PoseTracker()
    private let pushup = PushUpAnalyzer()
    private let squat = SquatAnalyzer()
    private let history = HistoryManager()
    private let profile = Profile.shared
    private var voice: GameVoice?

    // Estado mostrado na tela
    @Published var exercise: String
    @Published var myScore = 0
    @Published var opponentScore = 0
    @Published var secondsLeft = 60
    @Published var countdown = ""
    @Published var countdownBig = true
    @Published var message = ""
    @Published var warning: String?
    @Published var pose: PoseFrame?
    @Published var showVote = false
    @Published var voteStatus = ""
    @Published var myVote: String?
    @Published var result: GameResult?
    @Published var toast: String?
    @Published var closeRequested = false

    // Estado interno
    private var bot: Bot?
    private var playing = false
    private var closed = false
    private var opponentName: String
    private var countdownStarted = false
    private var countdownTimer: Timer?
    private var gameTimer: Timer?
    private var gameStart = Date()

    // Online
    private let online: Bool
    private var matchId = ""
    private var myId = ""
    private var opponentId = ""
    private var host = false
    private var listener: ListenerRegistration?
    private var exerciseDecided = false
    private var opponentVote: String?
    private var myReady = false
    private var opponentReady = false
    private var iEnded = false
    private var opponentDone = false
    private var resultShown = false
    private var errorShown = false
    private var waitTimeout: DispatchWorkItem?
    private var finalTimeout: DispatchWorkItem?
    private var voteTimeout: DispatchWorkItem?

    var opponentDisplay: String { opponentName }
    var isOnline: Bool { online }
    var opponentId_: String { opponentId }
    var knockoutLead: Int { exercise == Exercise.squat ? knockoutLeadSquat : knockoutLeadPushup }

    init(config: GameConfig) {
        self.config = config
        self.exercise = Exercise.clean(config.exercise)
        self.opponentName = config.opponentName
        self.online = config.matchId != nil

        if profile.voiceEnabled { voice = GameVoice() }

        if let match = config.matchId {
            matchId = match
            myId = profile.id
            opponentId = config.opponentId
            host = config.host
            if opponentName.trimmingCharacters(in: .whitespaces).isEmpty { opponentName = "Amigo" }
        } else if config.campaignStage >= 0 {
            let stage = Campaign.stages[config.campaignStage]
            bot = Bot(repsPerMinute: stage.botSpeed)
            opponentName = stage.opponent
        } else {
            let speed = exercise == Exercise.squat ? 0.6 : 1.0
            bot = Bot(level: config.level, userAverage: history.averageScore(exercise), speedFactor: speed)
            opponentName = "Bot"
        }
    }

    // MARK: - Abrir e fechar

    func open() {
        UIApplication.shared.isIdleTimerDisabled = true
        if online {
            listenMatch()
            showVoteScreen()      // a câmera só abre depois que o exercício for escolhido
        } else {
            openCamera()
        }
    }

    func close() {
        if closed { return }
        closed = true
        UIApplication.shared.isIdleTimerDisabled = false
        voice?.shutdown()
        tracker.stop()
        if online && !iEnded && !myId.isEmpty {
            // avisa o amigo que saí, para ele não ficar esperando meu resultado
            write(["score_" + myId: myScore, "done_" + myId: true])
        }
        countdownTimer?.invalidate()
        gameTimer?.invalidate()
        waitTimeout?.cancel(); finalTimeout?.cancel(); voteTimeout?.cancel()
        listener?.remove()
    }

    /// Saiu do app no meio da partida: ela é cancelada (sem câmera ninguém consegue contar).
    func appWentToBackground() {
        if closed || resultShown { return }
        if online && !exerciseDecided {
            requestClose()
            return
        }
        if countdownStarted && !iEnded {
            notice("Partida cancelada: você saiu do app.")
            requestClose()
        }
    }

    private func requestClose() {
        close()
        closeRequested = true
    }

    // MARK: - Câmera

    private func openCamera() {
        tracker.start { [weak self] ok in
            guard let self = self, !self.closed else { return }
            if !ok {
                self.notice("Preciso da câmera para contar os \(Exercise.plural(self.exercise)). Libere em Ajustes > Privacidade > Câmera.")
                self.requestClose()
                return
            }
            self.tracker.onFrame = { [weak self] frame in self?.handle(frame) }
            if self.online { self.markReady() } else { self.startCountdown() }
        }
    }

    private func nowMs() -> Int64 { Int64(ProcessInfo.processInfo.systemUptime * 1000) }

    private func handle(_ frame: PoseFrame) {
        if closed { return }
        let counted = exercise == Exercise.squat
            ? squat.update(frame.points, nowMs: nowMs())
            : pushup.update(frame.points, nowMs: nowMs())
        pose = frame
        if !playing {
            updateMessage()      // antes de começar, só mostra os avisos de posição
            return
        }
        if counted {
            myScore += 1
            if online { write(["score_" + myId: myScore]) }
        }
        updateScreen()
    }

    // MARK: - Votação do exercício (partida online)

    private func showVoteScreen() {
        showVote = true
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            if self.host {
                self.hostDecide()
            } else if !self.exerciseDecided {
                self.notice("\(self.opponentName) não respondeu a votação.")
                self.requestClose()
            }
        }
        voteTimeout = item
        DispatchQueue.main.asyncAfter(deadline: .now() + (host ? 15 : 45), execute: item)
    }

    func vote(_ choice: String) {
        if myVote != nil || exerciseDecided { return }
        myVote = choice
        voteStatus = "Você votou em \(Exercise.name(choice)). Esperando \(opponentName)..."
        write(["vote_" + myId: choice])
        if host && opponentVote != nil { hostDecide() }
    }

    /// Só o host sorteia/decide e grava o resultado; o outro celular só lê.
    private func hostDecide() {
        if !host || exerciseDecided { return }
        let chosen = Exercise.decide(myVote, opponentVote)
        write(["exercise": chosen])
        applyExercise(chosen)
    }

    private func applyExercise(_ chosen: String) {
        if exerciseDecided { return }
        exerciseDecided = true
        exercise = chosen
        voteTimeout?.cancel()
        showVote = false
        notice("Exercício: \(Exercise.name(chosen))")
        openCamera()
    }

    // MARK: - Partida online

    private func listenMatch() {
        listener = Backend.shared.listenMatch(matchId) { [weak self] data, error in
            guard let self = self, !self.closed else { return }
            if let error = error { self.showOnlineError(error); return }
            guard let d = data else { return }

            if let their = d["vote_" + self.opponentId] as? String {
                self.opponentVote = Exercise.clean(their)
                if self.host && !self.exerciseDecided && self.myVote != nil { self.hostDecide() }
            }
            if let chosen = d["exercise"] as? String, !self.exerciseDecided {
                self.applyExercise(Exercise.clean(chosen))
            }
            if let score = d["score_" + self.opponentId] as? NSNumber {
                self.opponentScore = score.intValue
                if self.playing { self.updateScreen() }
            }
            if (d["ready_" + self.opponentId] as? Bool) == true {
                self.opponentReady = true
                self.startWhenReady()
            }
            if (d["done_" + self.opponentId] as? Bool) == true {
                self.opponentDone = true
                if self.iEnded { self.showResult() }
            }
        }
    }

    private func write(_ data: [String: Any]) {
        guard online, !matchId.isEmpty else { return }
        Backend.shared.writeMatch(matchId, data) { [weak self] error in self?.showOnlineError(error) }
    }

    private func showOnlineError(_ error: Error) {
        if errorShown { return }
        errorShown = true
        var text = "Erro no jogo online. Confira a internet."
        if (error as NSError).code == FirestoreErrorCode.permissionDenied.rawValue {
            text = "O Firebase bloqueou o jogo online. Libere a coleção \"matches\" nas regras do Firestore."
        }
        notice(text)
    }

    /// Avisa o amigo que a câmera já funciona e espera ele ficar pronto também.
    private func markReady() {
        myReady = true
        write(["ready_" + myId: true, "score_" + myId: 0])
        countdownBig = false
        countdown = "Esperando \(opponentName)..."
        let item = DispatchWorkItem { [weak self] in
            guard let self = self, !self.countdownStarted else { return }
            self.notice("\(self.opponentName) não entrou na partida.")
            self.requestClose()
        }
        waitTimeout = item
        DispatchQueue.main.asyncAfter(deadline: .now() + waitFriendTime, execute: item)
        startWhenReady()
    }

    private func startWhenReady() {
        if countdownStarted || !myReady || !opponentReady { return }
        waitTimeout?.cancel()
        countdownBig = true
        startCountdown()
    }

    // MARK: - Contagem e relógio

    private func startCountdown() {
        countdownStarted = true
        let start = Date()
        countdown = "3"
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            let left = 3.0 - Date().timeIntervalSince(start)
            if left <= 0 {
                timer.invalidate()
                self.countdown = ""
                self.startGame()
            } else {
                self.countdown = String(Int(left.rounded(.up)))
            }
        }
    }

    private func startGame() {
        playing = true
        gameStart = Date()
        gameTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            let elapsed = Int64(Date().timeIntervalSince(self.gameStart) * 1000)
            let left = self.gameTime - elapsed
            if left <= 0 {
                timer.invalidate()
                self.secondsLeft = 0
                self.endGame()
                return
            }
            if let bot = self.bot { self.opponentScore = bot.update(elapsedMs: elapsed) }
            self.secondsLeft = Int((left + 999) / 1000)
            self.updateScreen()
        }
    }

    var timerText: String { String(format: "%d:%02d", secondsLeft / 60, secondsLeft % 60) }

    /// Fração (0 a 1) da barra azul: no meio = empate; cheia de um lado = vantagem do nocaute.
    var blueFraction: Double {
        let lead = knockoutLead
        let weight = max(0, min(2 * lead, lead + (myScore - opponentScore)))
        return Double(weight) / Double(2 * lead)
    }

    private func updateScreen() {
        updateMessage()
        if playing && abs(myScore - opponentScore) >= knockoutLead { endGame() }
        objectWillChange.send()
    }

    private func updateMessage() {
        var text: String
        var warn = false
        if exercise == Exercise.squat {
            switch squat.warning {
            case .body: text = "Corpo fora da câmera: mostre o corpo todo, dos pés à cabeça."; warn = true
            case .position: text = "Fique em pé, de frente ou de lado para a câmera."; warn = true
            case .depth: text = "Desça mais: o quadril precisa chegar perto da altura dos joelhos."; warn = true
            case .none: text = scoreMessage()
            }
        } else {
            switch pushup.warning {
            case .body: text = "Corpo fora da câmera: mostre o corpo todo."; warn = true
            case .position: text = "Você não está na posição de flexão."; warn = true
            case .knees: text = "Joelho no chão não conta: apoie os pés no chão."; warn = true
            case .none: text = scoreMessage()
            }
        }
        warning = warn ? text : nil
        if let voice = voice {
            if warn { voice.say(text, repeatWhileShown: true) }
            else if playing { voice.say(text, repeatWhileShown: false) }
        }
        if playing && secondsLeft <= 10 { text += " (faltam \(secondsLeft)s)" }
        message = text
    }

    private func scoreMessage() -> String {
        if !playing {
            if iEnded { return "Calculando resultado..." }
            return exercise == Exercise.squat ? "Agachamento: fique em pé, com o corpo todo na câmera." : ""
        }
        if myScore > opponentScore { return "Você está ganhando!" }
        if myScore < opponentScore { return "Você está perdendo!" }
        return "Empatado!"
    }

    /// Aviso rápido na tela (e falado, se a voz estiver ligada).
    private func notice(_ text: String) {
        toast = text
        voice?.say(text, repeatWhileShown: false)
    }

    // MARK: - Fim da partida

    private func endGame() {
        if !playing { return }
        playing = false
        gameTimer?.invalidate()
        if online {
            // manda o placar final e espera o amigo terminar, para os dois verem o mesmo resultado
            iEnded = true
            write(["score_" + myId: myScore, "done_" + myId: true])
            message = "Calculando resultado..."
            if opponentDone {
                showResult()
            } else {
                let item = DispatchWorkItem { [weak self] in self?.showResult() }
                finalTimeout = item
                DispatchQueue.main.asyncAfter(deadline: .now() + finalWaitTime, execute: item)
            }
        } else {
            showResult()
        }
    }

    private func showResult() {
        if resultShown || closed { return }
        resultShown = true
        finalTimeout?.cancel()
        tracker.stop()

        let stage = config.campaignStage
        if online {
            history.saveOnlineGame(opponent: opponentName, myScore: myScore, friendScore: opponentScore, exercise: exercise)
        } else if stage >= 0 {
            history.saveOnlineGame(opponent: "Campanha \(stage + 1) - \(opponentName)",
                                   myScore: myScore, friendScore: opponentScore)
        } else {
            history.saveGame(level: config.level, myScore: myScore, botScore: opponentScore, exercise: exercise)
        }

        let knockout = abs(myScore - opponentScore) >= knockoutLead
        var title: String
        var reward = ""
        var zonePrize = ""

        if myScore > opponentScore {
            title = "Você venceu!"
            var coins = Rewards.coinsFor(online: online, level: config.level)
            var points = Rewards.pointsFor(online: online, level: config.level)
            if stage >= 0 {
                // campanha: prêmio cheio só na primeira vez; depois um prêmio pequeno
                let progress = CampaignProgress.shared
                let firstTime = progress.stars(stage) == 0
                let st = Campaign.stages[stage]
                coins = firstTime ? st.coins : 10
                points = firstTime ? st.points : 0
                let stars = Campaign.starsFor(myScore - opponentScore)
                let zone = Campaign.zoneOf(stage)
                let zoneBefore = progress.isZoneCleared(zone)
                progress.setStars(stage, stars)
                if !zoneBefore && progress.isZoneCleared(zone) {
                    zonePrize = "\n\n🎉 Você derrotou o chefe: \(Campaign.zones[zone])!\n"
                        + "\(Campaign.zoneIcons[zone]) Decoração nova: \(Campaign.zonePrizes[zone])"
                        + "\nEquipe em Personalizações > Decoração da foto."
                }
                let starsText = (0..<3).map { $0 < stars ? "★" : "☆" }.joined()
                reward = "\n\nFase \(stage + 1) concluída  \(starsText)"
                if stage + 1 < Campaign.stages.count && firstTime { reward += "\nA próxima fase foi aberta!" }
            }
            Rewards.giveWin(coins: coins, points: points, exercise: exercise)
            reward += "\n\n+\(coins) moedas   +\(points) pontos no ranking" + zonePrize
        } else if myScore < opponentScore {
            title = "Você perdeu"
            profile.addLoss(exercise: exercise)
        } else {
            title = "Empate"
        }

        result = GameResult(title: title,
                            message: "\(Exercise.name(exercise))\nVocê: \(myScore)  x  \(opponentName): \(opponentScore)"
                                + (knockout ? "\nA barra encheu de um lado só!" : "") + reward)
    }
}
