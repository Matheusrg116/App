import AVFoundation

/// Voz da partida: lê em voz alta as mensagens da tela (se ligada nas Configurações).
final class GameVoice {
    private let minGap: TimeInterval = 1.2
    private let repeatAfter: TimeInterval = 8
    private let synth = AVSpeechSynthesizer()
    private var lastSpoken = ""
    private var lastTime = Date.distantPast

    /// Fala quando a mensagem muda. Com repeat = true (aviso de exercício errado),
    /// se o aviso continuar na tela ele é falado de novo de tempos em tempos.
    func say(_ text: String, repeatWhileShown: Bool) {
        if text.isEmpty { return }
        let now = Date()
        let same = text == lastSpoken
        if same && !(repeatWhileShown && now.timeIntervalSince(lastTime) >= repeatAfter) { return }
        if now.timeIntervalSince(lastTime) < minGap { return }
        lastSpoken = text
        lastTime = now
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "pt-BR")
        synth.stopSpeaking(at: .immediate)
        synth.speak(u)
    }

    func shutdown() { synth.stopSpeaking(at: .immediate) }
}
