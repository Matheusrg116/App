import SwiftUI
import FirebaseCore

@main
struct PushUpFightApp: App {
    init() {
        // Se existir GoogleService-Info.plist no projeto, usa ele. Senão usa as mesmas chaves do
        // google-services.json do Android: o iPhone fala com o MESMO banco (Firestore) do Android.
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        } else {
            let options = FirebaseOptions(googleAppID: "1:441959284459:android:6835796f42d4b6f1b108ae",
                                          gcmSenderID: "441959284459")
            options.apiKey = "AIzaSyDI4Pe2ZdGiRXVJOafpLV9RXGckwuYD_B4"
            options.projectID = "toscanetos-puch-up"
            options.storageBucket = "toscanetos-puch-up.firebasestorage.app"
            FirebaseApp.configure(options: options)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
    }
}

enum Route: Hashable {
    case campaign, shop, ranking, friends, addFriend, messages, history, personalize, settings
    case game(GameConfig)
}

/// Dados para abrir uma partida.
struct GameConfig: Hashable {
    var exercise: String = Exercise.pushup
    var level: String = "EASY"
    var campaignStage: Int = -1
    var matchId: String? = nil        // preenchido = partida online
    var opponentId: String = ""
    var opponentName: String = "Bot"
    var host: Bool = false
}

final class Router: ObservableObject {
    @Published var path: [Route] = []
    func push(_ route: Route) { path.append(route) }
    func pop() { if !path.isEmpty { path.removeLast() } }
    func popToRoot() { path.removeAll() }
}

struct RootView: View {
    @StateObject private var router = Router()
    @ObservedObject private var profile = Profile.shared

    var body: some View {
        Group {
            if profile.exists {
                NavigationStack(path: $router.path) {
                    MainView()
                        .navigationDestination(for: Route.self) { route in
                            switch route {
                            case .campaign: CampaignView()
                            case .shop: ShopView()
                            case .ranking: RankingView()
                            case .friends: FriendsView()
                            case .addFriend: AddFriendView()
                            case .messages: MessagesView()
                            case .history: HistoryView()
                            case .personalize: PersonalizeView()
                            case .settings: SettingsView()
                            case .game(let config): GameView(config: config)
                            }
                        }
                }
                .tint(AppTheme.light(profile.appColor))
            } else {
                SetupView()
            }
        }
        .environmentObject(router)
        .screenBackground()
    }
}
