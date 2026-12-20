import SwiftUI
import PhotosUI

// MARK: - Configurações (nome, foto, emoji, voz)

struct SettingsView: View {
    @EnvironmentObject var router: Router
    @ObservedObject private var profile = Profile.shared
    @State private var name = Profile.shared.name
    @State private var avatar = Profile.shared.avatar
    @State private var photo = Profile.shared.photo
    @State private var voice = Profile.shared.voiceEnabled
    @State private var pickerItem: PhotosPickerItem?
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                AvatarView(avatar: avatar, photo: PhotoUtil.decode(photo),
                           frame: Frames.isUnlocked(profile.frame) ? profile.frame : 0, size: 96)
                PhotosPicker(selection: $pickerItem, matching: .images) { Text("Escolher foto da galeria") }
                    .buttonStyle(SecondaryButtonStyle())
                if !photo.isEmpty {
                    Button("Tirar a foto") { photo = "" }
                        .font(.system(size: 13)).foregroundColor(AppColor.textMuted)
                }

                TextField("Seu nome", text: $name)
                    .padding(14).background(AppColor.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12)).foregroundColor(AppColor.text)

                SectionLabel(text: "Emoji")
                EmojiGrid(selected: avatar) { avatar = $0 }

                Toggle("Voz nas partidas", isOn: $voice)
                    .foregroundColor(AppColor.text).card()

                Button("Salvar") { save() }.buttonStyle(PrimaryButtonStyle())
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Configurações")
        .toast($message)
        .onChange(of: pickerItem) { item in
            guard let item = item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let result = PhotoUtil.fromData(data) { photo = result }
                else { message = "Não consegui abrir essa foto." }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { message = "Escreva seu nome."; return }
        profile.saveAccount(name: trimmed, avatar: avatar, photo: photo)
        profile.voiceEnabled = voice
        Backend.shared.pushLook()
        router.pop()
    }
}

// MARK: - Personalizações (cor do app, fonte, decoração, esqueleto)

struct PersonalizeView: View {
    @ObservedObject private var profile = Profile.shared
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    AvatarView(avatar: profile.avatar, photo: profile.photoImage,
                               frame: Frames.isUnlocked(profile.frame) ? profile.frame : 0, size: 70)
                    Text(profile.name).font(AppFonts.font(profile.font, size: 24)).foregroundColor(AppColor.text)
                    Spacer()
                }.card()

                SectionLabel(text: "Cor do app")
                HStack(spacing: 12) {
                    ForEach(0..<AppTheme.names.count, id: \.self) { i in
                        VStack(spacing: 4) {
                            Circle().fill(AppTheme.accent(i)).frame(width: 40, height: 40)
                                .overlay(Circle().stroke(Color.white, lineWidth: profile.appColor == i ? 3 : 0))
                            Text(AppTheme.names[i]).font(.system(size: 12)).foregroundColor(AppColor.textMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .onTapGesture { updateLook(color: i) }
                    }
                }.card()

                SectionLabel(text: "Fonte do nome")
                VStack(spacing: 6) {
                    ForEach(0..<AppFonts.count, id: \.self) { i in
                        HStack {
                            Text(profile.name.isEmpty ? AppFonts.names[i] : profile.name)
                                .font(AppFonts.font(i, size: 20)).foregroundColor(AppColor.text)
                            Spacer()
                            Text(AppFonts.names[i]).font(.system(size: 12)).foregroundColor(AppColor.textMuted)
                            if profile.font == i { Image(systemName: "checkmark").foregroundColor(AppColor.win) }
                        }
                        .padding(10)
                        .background(profile.font == i ? AppColor.surfaceAlt : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                        .onTapGesture { updateLook(font: i) }
                    }
                }.card()

                SectionLabel(text: "Decoração da foto")
                VStack(spacing: 6) {
                    ForEach(0..<Frames.names.count, id: \.self) { i in
                        let unlocked = Frames.isUnlocked(i)
                        HStack {
                            Text(Frames.names[i]).foregroundColor(unlocked ? AppColor.text : AppColor.textMuted)
                            Spacer()
                            if !unlocked { Text("🔒 " + Frames.hints[i]).font(.system(size: 12)).foregroundColor(AppColor.textMuted) }
                            else if profile.frame == i { Image(systemName: "checkmark").foregroundColor(AppColor.win) }
                        }
                        .padding(10)
                        .background(profile.frame == i ? AppColor.surfaceAlt : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if unlocked { updateLook(frame: i) } else { message = Frames.hints[i] }
                        }
                    }
                }.card()

                SectionLabel(text: "Cor do esqueleto")
                let colors = SkeletonStyle.ownedColors(profile)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 10) {
                    ForEach(colors, id: \.self) { c in
                        Circle().fill(Color(hex: c)).frame(width: 38, height: 38)
                            .overlay(Circle().stroke(Color.white, lineWidth: profile.skeletonColor == c ? 3 : 0))
                            .onTapGesture { profile.saveStyle(skeletonColor: c) }
                    }
                }.card()
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Personalizações")
        .toast($message)
    }

    /// Aplica na hora: guarda no aparelho e no servidor.
    private func updateLook(color: Int? = nil, font: Int? = nil, frame: Int? = nil) {
        profile.saveLook(appColor: color ?? profile.appColor,
                         font: font ?? profile.font,
                         frame: frame ?? profile.frame)
        Backend.shared.pushLook()
    }
}
