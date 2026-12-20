import SwiftUI
import PhotosUI

/// Primeira vez: cria a conta (nome, emoji e foto opcional).
struct SetupView: View {
    @State private var name = ""
    @State private var avatar = 0
    @State private var photo = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var creating = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("Crie sua conta")
                    .font(.system(size: 23, weight: .heavy)).foregroundColor(AppColor.text)
                    .padding(.top, 30)
                AvatarView(avatar: avatar, photo: PhotoUtil.decode(photo), size: 96)

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text("Escolher foto da galeria")
                }.buttonStyle(SecondaryButtonStyle())

                if !photo.isEmpty {
                    Button("Tirar a foto") { photo = "" }
                        .font(.system(size: 13)).foregroundColor(AppColor.textMuted)
                }

                TextField("Seu nome", text: $name)
                    .padding(14).background(AppColor.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .foregroundColor(AppColor.text)

                SectionLabel(text: "Ou escolha um emoji")
                EmojiGrid(selected: avatar) { avatar = $0 }

                Button(creating ? "Criando..." : "Criar conta") { create() }
                    .buttonStyle(PrimaryButtonStyle(enabled: !creating))
                    .disabled(creating)
            }
            .padding(20)
        }
        .screenBackground()
        .toast($message)
        .onChange(of: pickerItem) { item in
            guard let item = item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let result = PhotoUtil.fromData(data) {
                    photo = result
                } else {
                    message = "Não consegui abrir essa foto."
                }
            }
        }
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { message = "Escreva seu nome."; return }
        creating = true
        Task {
            do {
                let id = try await Backend.shared.createUser(name: trimmed, avatar: avatar, photo: photo)
                Profile.shared.save(id: id, name: trimmed, avatar: avatar, photo: photo)
            } catch {
                message = "Sem internet ou erro no servidor. Tente de novo."
                creating = false
            }
        }
    }
}

struct EmojiGrid: View {
    let selected: Int
    let onPick: (Int) -> Void
    private let columns = [GridItem(.adaptive(minimum: 46), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(0..<Avatars.list.count, id: \.self) { i in
                Text(Avatars.list[i]).font(.system(size: 25))
                    .frame(width: 46, height: 46)
                    .background(selected == i ? AppColor.surfaceAlt : AppColor.surface)
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(selected == i ? AppTheme.accent(Profile.shared.appColor) : AppColor.stroke,
                                lineWidth: selected == i ? 2 : 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .onTapGesture { onPick(i) }
            }
        }
    }
}
