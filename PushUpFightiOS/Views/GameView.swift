import SwiftUI

struct GameView: View {
    let config: GameConfig
    @EnvironmentObject var router: Router
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model: GameModel
    @ObservedObject private var profile = Profile.shared

    init(config: GameConfig) {
        self.config = config
        _model = StateObject(wrappedValue: GameModel(config: config))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: model.tracker.session).ignoresSafeArea()
            PoseOverlay(frame: model.pose,
                        color: Color(hex: profile.skeletonColor),
                        decoration: Frames.isUnlocked(profile.frame) ? profile.frame : 0)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                hud
                Spacer()
                Text(model.message)
                    .font(.system(size: 12)).multilineTextAlignment(.center)
                    .foregroundColor(AppColor.text.opacity(0.9))
                    .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Color.black.opacity(0.6))
            }

            if !model.countdown.isEmpty {
                Text(model.countdown)
                    .font(.system(size: model.countdownBig ? 120 : 24, weight: .black))
                    .foregroundColor(.white).shadow(radius: 8)
            }

            if model.showVote { voteLayer }
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarHidden(true)
        .toast($model.toast)
        .onAppear { model.open() }
        .onDisappear { model.close() }
        .onChange(of: scenePhase) { phase in
            if phase == .background { model.appWentToBackground() }
        }
        .onChange(of: model.closeRequested) { requested in
            if requested { router.pop() }
        }
        .alert(item: $model.result) { result in
            Alert(title: Text(result.title), message: Text(result.message),
                  dismissButton: .default(Text("OK")) { router.pop() })
        }
    }

    // Placar, tempo e barra de vantagem
    private var hud: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center) {
                VStack(spacing: 2) {
                    AvatarView(avatar: profile.avatar, photo: profile.photoImage,
                               frame: Frames.isUnlocked(profile.frame) ? profile.frame : 0, size: 38)
                    Text("\(model.myScore)").font(.system(size: 31, weight: .black)).foregroundColor(AppColor.blue)
                }
                Spacer()
                Text(model.timerText).font(.system(size: 25, weight: .heavy)).foregroundColor(.white)
                Spacer()
                VStack(spacing: 2) {
                    if model.isOnline {
                        UserAvatar(userId: config.opponentId, fallback: 0, size: 38)
                    } else {
                        AvatarView(avatar: 16, photo: nil, size: 38)
                    }
                    Text("\(model.opponentScore)").font(.system(size: 31, weight: .black)).foregroundColor(AppColor.red)
                }
            }
            Text(model.opponentDisplay)
                .font(.system(size: 12, weight: .semibold)).foregroundColor(AppColor.textMuted)
                .frame(maxWidth: .infinity, alignment: .trailing)

            GeometryReader { geo in
                HStack(spacing: 0) {
                    Rectangle().fill(AppColor.blue).frame(width: geo.size.width * model.blueFraction)
                    Rectangle().fill(AppColor.red)
                }
                .clipShape(Capsule())
                .animation(.easeOut(duration: 0.2), value: model.blueFraction)
            }
            .frame(height: 10)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(AppColor.hud)
    }

    // Votação do exercício (só nas partidas online)
    private var voteLayer: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Escolha o exercício").font(.system(size: 20, weight: .heavy)).foregroundColor(.white)
                Text("Se os dois votarem diferente, o app sorteia.")
                    .font(.system(size: 12)).foregroundColor(AppColor.textMuted)
                Button("💪  Flexão") { model.vote(Exercise.pushup) }
                    .buttonStyle(PrimaryButtonStyle(enabled: model.myVote == nil)).disabled(model.myVote != nil)
                Button("🦵  Agachamento") { model.vote(Exercise.squat) }
                    .buttonStyle(PrimaryButtonStyle(enabled: model.myVote == nil)).disabled(model.myVote != nil)
                Text(model.voteStatus).font(.system(size: 13)).foregroundColor(AppColor.text)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        }
    }
}
