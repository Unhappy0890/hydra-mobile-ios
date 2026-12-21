import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let displayNameLength = 3...50
/// Pictures bigger than this aren't read for cropping.
private let cropSourceBytes = 40 * 1024 * 1024

extension ProfileImageTarget {
    var byteLimit: Int {
        switch self {
        case .avatar: ProfileImageLimits.avatarBytes
        case .banner: ProfileImageLimits.bannerBytes
        }
    }

    var cropSpec: CropSpec { self == .avatar ? .avatar : .banner }
    var cropTitle: String { self == .avatar ? String(localized: "Adjust profile picture", bundle: #bundle) : String(localized: "Adjust banner", bundle: #bundle) }
}

/// A picked picture waiting for its crop.
struct PendingCrop: Identifiable {
    let id = UUID()
    let target: ProfileImageTarget
    let image: CGImage
}

/// What became of a picked picture: upload it as is (a GIF), crop it, or tell why it can't be used.
enum PickedImage {
    case upload(Data, mimeType: String)
    case crop(CGImage)
    case failed(ProfileEditResult)
}

/// Android's pick flow: GIFs upload untouched if they fit, anything else is decoded for the crop.
/// `mimeType` nil means the picker couldn't say what the file is.
func preparePicked(_ data: Data?, mimeType: String?, target: ProfileImageTarget) -> PickedImage {
    let gif = mimeType == UTType.gif.preferredMIMEType
    let readLimit = gif ? target.byteLimit : cropSourceBytes
    guard let data, let mimeType else { return .failed(.unreadable) }
    if data.count > readLimit { return .failed(.tooLarge) }
    if gif { return .upload(data, mimeType: mimeType) }
    return decodeForCrop(data).map(PickedImage.crop) ?? .failed(.unreadable)
}

/// Your display name, profile picture and banner. Who can see the profile lives in Settings.
struct EditProfileSheet: View {
    let model: ProfileViewModel
    let profile: UserProfile
    let onPrivacyClick: @MainActor () -> Void

    @State private var name: String
    @State private var picking: ProfileImageTarget?
    @State private var pickerTarget = ProfileImageTarget.avatar
    @State private var pickerShown = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var pendingCrop: PendingCrop?
    /// Reading the picked picture; stopped if the sheet closes first, as Android's sheet scope is.
    @State private var loading: Task<Void, Never>?
    @FocusState private var nameFocused: Bool
    @Environment(\.hydraAPIURL) private var apiURL

    init(model: ProfileViewModel, profile: UserProfile, onPrivacyClick: @escaping @MainActor () -> Void) {
        self.model = model
        self.profile = profile
        self.onPrivacyClick = onPrivacyClick
        _name = State(initialValue: profile.user.displayName)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var nameValid: Bool { displayNameLength.contains(trimmed.utf16Length) }
    private var nameChange: String? { trimmed == profile.user.displayName ? nil : trimmed }
    private var nameError: Bool { !name.isEmpty && !nameValid }
    private var saving: Bool { model.profileSaving }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Edit profile", bundle: #bundle)
                        .font(HydraFont.titleLarge)
                        .foregroundStyle(HydraColors.muted)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if saving { SheetSpinner() }
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 8)
                nameForm
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                SheetActionItem(String(localized: "Change profile picture", bundle: #bundle), systemImage: "person", action: { pick(.avatar) }) {
                    if picking == .avatar {
                        SheetSpinner()
                    } else {
                        // The generated avatar when there's no picture, as Android's `avatarImageUrl`.
                        CurrentImage(url: profile.user.avatarImageUrl(apiURL: apiURL)).frame(width: 36, height: 36)
                    }
                }
                SheetActionItem(String(localized: "Change banner", bundle: #bundle), systemImage: "photo", action: { pick(.banner) }) {
                    if picking == .banner {
                        SheetSpinner()
                    } else if !profile.user.isCloudSubscriber {
                        Text("Hydra Cloud", bundle: #bundle)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                    } else if let url = profile.backgroundUrl {
                        CurrentImage(url: url).frame(width: 64, height: 36)
                    }
                }
                if profile.backgroundUrl != nil {
                    SheetActionItem(String(localized: "Remove banner", bundle: #bundle), systemImage: "trash", destructive: true) {
                        if !saving { model.removeBanner() }
                    }
                }
                Spacer().frame(height: 16)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .photosPicker(isPresented: $pickerShown, selection: $pickedItem, matching: .images, preferredItemEncoding: .current)
        .onChange(of: pickerShown) { _, shown in
            if !shown && pickedItem == nil { picking = nil }
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            loading?.cancel()
            let target = pickerTarget
            loading = Task { await load(item, target: target) }
        }
        .onDisappear { loading?.cancel() }
        .fullScreenCover(item: $pendingCrop) { crop in
            ImageCropView(
                image: crop.image,
                spec: crop.target.cropSpec,
                title: crop.target.cropTitle,
                onApply: { image in
                    pendingCrop = nil
                    if image.bytes.count > crop.target.byteLimit {
                        model.reportPickFailure(.tooLarge)
                    } else {
                        model.uploadProfileImage(crop.target, bytes: image.bytes, mimeType: image.mimeType)
                    }
                },
                onFailed: {
                    pendingCrop = nil
                    model.reportPickFailure(.unreadable)
                },
                onDismiss: { pendingCrop = nil }
            )
        }
        #if DEBUG
        .task { openDebugCrop() }
        #endif
    }

    private var nameLengthHint: String {
        String(localized: "Use \(displayNameLength.lowerBound) to \(displayNameLength.upperBound) characters", bundle: #bundle)
    }

    private var nameForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Display name", bundle: #bundle)
                .font(HydraFont.labelMedium)
                .foregroundStyle(HydraColors.body)
            let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
            TextField("", text: $name)
                .font(HydraFont.bodyLarge)
                .foregroundStyle(HydraColors.muted)
                .tint(HydraColors.muted)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($nameFocused)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(HydraColors.surfaceLow, in: shape)
                .overlay(shape.strokeBorder(nameError ? HydraColors.errorText : HydraColors.border, lineWidth: 1))
                .onChange(of: name) { _, value in
                    let clamped = value.prefix(utf16Units: displayNameLength.upperBound)
                    if clamped != value { name = clamped }
                }
                .accessibilityLabel(String(localized: "Display name", bundle: #bundle))
                .accessibilityHint(nameError ? nameLengthHint : "")
            HStack(alignment: .top, spacing: 8) {
                Group {
                    if nameError {
                        Text(nameLengthHint)
                            .foregroundStyle(HydraColors.errorText)
                    } else {
                        privacyHint
                    }
                }
                .font(HydraFont.bodySmall)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "\(name.utf16Length)/\(displayNameLength.upperBound)")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .monospacedDigit()
            }
            Button {
                if let nameChange {
                    nameFocused = false
                    model.saveDisplayName(nameChange)
                }
            } label: {
                Text("Save", bundle: #bundle).frame(maxWidth: .infinity)
            }
            .hydraButton(.primary)
            .disabled(!nameValid || nameChange == nil || saving)
            .padding(.top, 10)
        }
    }

    /// "Who can see your profile is set in Settings", Settings drawn as Android's link. The whole
    /// line is the button: a link inside a `Text` gets no frame of its own, so VoiceOver and Voice
    /// Control couldn't reach it, and one word is too small to tap.
    private var privacyHint: some View {
        Button(action: onPrivacyClick) {
            Text("Who can see your profile is set in \(Text("Settings", bundle: #bundle).fontWeight(.semibold).foregroundStyle(HydraColors.muted))", bundle: #bundle)
                .foregroundStyle(HydraColors.secondary)
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "Opens Settings", bundle: #bundle))
        .accessibilityIdentifier("profile.edit.settingsLink")
    }

    private func pick(_ target: ProfileImageTarget) {
        guard !saving, picking == nil else { return }
        picking = target
        pickerTarget = target
        pickerShown = true
    }

    private func load(_ item: PhotosPickerItem, target: ProfileImageTarget) async {
        // The picker can close before it hands over the item; the row spins until it's read.
        picking = target
        defer { picking = nil }
        let mimeType = item.supportedContentTypes.first?.preferredMIMEType
        let data = try? await item.loadTransferable(type: Data.self)
        let picked = await Task.detached(priority: .userInitiated) { preparePicked(data, mimeType: mimeType, target: target) }.value
        guard !Task.isCancelled else { return }
        switch picked {
        case let .upload(bytes, mimeType): model.uploadProfileImage(target, bytes: bytes, mimeType: mimeType)
        case let .crop(image): pendingCrop = PendingCrop(target: target, image: image)
        case let .failed(result): model.reportPickFailure(result)
        }
    }

    #if DEBUG
    /// `-HydraOpen profile.crop`: the banner crop with a drawn picture, since the simulator's
    /// photo library can't be driven from the command line.
    private func openDebugCrop() {
        guard ProfileDebug.openState == "crop", pendingCrop == nil, let image = ProfileDebug.cropSample() else { return }
        pendingCrop = PendingCrop(target: .banner, image: image)
    }
    #endif
}

private struct SheetSpinner: View {
    var body: some View {
        ProgressView()
            .controlSize(.small)
            .tint(HydraColors.muted)
            .frame(width: 20, height: 20)
    }
}

private struct CurrentImage: View {
    let url: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
        RemoteImage(url)
            .clipShape(shape)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
    }
}

#Preview("Edit profile") {
    @Previewable @State var shown = true
    let dependencies = HydraDependencies.fake()
    let model = ProfileViewModel(userId: FakeData.me.id, displayName: nil, avatarURL: nil, isCloudSubscriber: true, souvenirId: nil, dependencies: dependencies)
    Color.clear
        .sheet(isPresented: $shown) {
            EditProfileSheet(model: model, profile: FakeData.profile(for: FakeData.me, relation: .myself)) {}
        }
        .preferredColorScheme(.dark)
}
