import SwiftUI

/// Foto (ou emoji) redonda com a decoração do perfil.
struct AvatarView: View {
    var avatar: Int
    var photo: UIImage?
    var frame: Int = 0
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            Circle().fill(AppColor.surfaceAlt)
            if let photo = photo {
                Image(uiImage: photo).resizable().scaledToFill()
                    .frame(width: size, height: size).clipShape(Circle())
            } else {
                Text(Avatars.get(avatar)).font(.system(size: size * 0.55))
            }
            decoration
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(AppColor.stroke, lineWidth: frame == Frames.ring ? 0 : 1))
    }

    @ViewBuilder private var decoration: some View {
        switch frame {
        case Frames.halo:
            Ellipse().stroke(AppColor.gold, lineWidth: max(2, size * 0.06))
                .frame(width: size * 0.62, height: size * 0.2)
                .shadow(color: AppColor.gold.opacity(0.8), radius: 4)
                .offset(y: -size * 0.58)
        case Frames.laurel:
            Circle().stroke(Color(hex: 0x4ADE80), style: StrokeStyle(lineWidth: size * 0.09, dash: [size * 0.12, size * 0.05]))
                .frame(width: size * 1.08, height: size * 1.08)
        case Frames.ring:
            Circle().stroke(AppColor.gold, lineWidth: max(3, size * 0.08))
                .frame(width: size * 1.04, height: size * 1.04)
                .shadow(color: AppColor.gold.opacity(0.7), radius: 4)
        case Frames.crown:
            Text("👑").font(.system(size: size * 0.5)).offset(y: -size * 0.58)
        default:
            EmptyView()
        }
    }
}

/// Avatar de outro jogador: mostra o emoji e troca pela foto quando chega do servidor.
struct UserAvatar: View {
    let userId: String
    var fallback: Int = 0
    var size: CGFloat = 56
    @State private var entry: UserEntry?

    var body: some View {
        AvatarView(avatar: entry?.avatar ?? fallback, photo: entry?.photo,
                   frame: entry?.frame ?? 0, size: size)
            .task(id: userId) { entry = await Backend.shared.user(userId) }
    }
}

struct Toast: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let m = message {
                Text(m)
                    .font(.system(size: 13, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(AppColor.surfaceAlt)
                    .clipShape(Capsule())
                    .padding(.bottom, 40)
                    .transition(.opacity)
                    .task(id: m) {
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        withAnimation { message = nil }
                    }
            }
        }
        .animation(.easeInOut, value: message)
    }
}

extension View {
    func toast(_ message: Binding<String?>) -> some View { modifier(Toast(message: message)) }
}
