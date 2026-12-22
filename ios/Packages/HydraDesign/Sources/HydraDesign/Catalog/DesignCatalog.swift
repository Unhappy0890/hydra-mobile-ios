import SwiftUI

/// Every HydraDesign component in every state, on Hydra's background. A preview, and a screen a
/// debug build can push to check the system at a glance (Dynamic Type, VoiceOver, Reduce Motion).
public struct DesignCatalog: View {
    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(CatalogSection.allCases) { section in
                        SectionHeader(section.title)
                        section.content
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                    }
                }
                .padding(.bottom, 32)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .background(HydraColors.background)
            .navigationTitle("HydraDesign")
            .navigationSubtitle("\(CatalogSection.allCases.count) sections")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Search", systemImage: "magnifyingglass") {}
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HydraTopBarButton("Notifications", systemImage: "bell", badge: 3) {}
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .foregroundStyle(HydraColors.muted)
        .tint(HydraColors.muted)
        .preferredColorScheme(.dark)
    }
}

/// The catalog's sections, separately renderable for snapshots.
enum CatalogSection: String, CaseIterable, Identifiable {
    case colors, type, buttons, iconButtons, inputs, segmented, tabs, chips, layout, cards, avatars, brand, icons, images, hero, offline

    var id: String { rawValue }

    var title: String {
        switch self {
        case .colors: "Colours"
        case .type: "Type"
        case .buttons: "Buttons"
        case .iconButtons: "Icon & favourite buttons"
        case .inputs: "Inputs"
        case .segmented: "Segmented"
        case .tabs: "Tabs"
        case .chips: "Chips & badges"
        case .layout: "Headers, rows & progress"
        case .cards: "Cards & empty states"
        case .avatars: "Avatars & presence"
        case .brand: "Brand glyphs"
        case .icons: "Icons"
        case .images: "Remote images"
        case .hero: "Hero scroll"
        case .offline: "Offline banner"
        }
    }

    @MainActor @ViewBuilder
    var content: some View {
        switch self {
        case .colors: ColorsSample()
        case .type: TypeSample()
        case .buttons: ButtonsSample()
        case .iconButtons: IconButtonsSample()
        case .inputs: InputsSample()
        case .segmented: SegmentedSample()
        case .tabs: TabsSample()
        case .chips: ChipsSample()
        case .layout: LayoutSample()
        case .cards: CardsSample()
        case .avatars: AvatarsSample()
        case .brand: BrandSample()
        case .icons: IconsSample()
        case .images: ImagesSample()
        case .hero: HeroSample()
        case .offline: OfflineBanner(isVisible: true).frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Samples

private struct ColorsSample: View {
    private let swatches: [(String, Color)] = [
        ("background", HydraColors.background), ("surfaceLowest", HydraColors.surfaceLowest),
        ("surfaceLow", HydraColors.surfaceLow), ("surfaceHigh", HydraColors.surfaceHigh),
        ("surfaceHighest", HydraColors.surfaceHighest), ("muted", HydraColors.muted),
        ("body", HydraColors.body), ("secondary", HydraColors.secondary),
        ("placeholder", HydraColors.placeholder), ("disabled", HydraColors.disabled),
        ("brandTeal", HydraColors.brandTeal), ("brandBlue", HydraColors.brandBlue),
        ("success", HydraColors.success), ("error", HydraColors.error),
        ("errorText", HydraColors.errorText), ("warning", HydraColors.warning),
        ("favorite", HydraColors.favorite), ("cloudEnd", HydraColors.cloudEnd),
        ("platinum", HydraColors.platinum), ("rare", HydraColors.rare),
    ]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 8)], spacing: 8) {
            ForEach(swatches, id: \.0) { name, color in
                VStack(alignment: .leading, spacing: 4) {
                    RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
                        .fill(color)
                        .overlay(RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous).strokeBorder(HydraColors.border))
                        .frame(height: 36)
                    Text(name).font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary).lineLimit(1)
                }
            }
        }
    }
}

private struct TypeSample: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Display 1.2M").font(HydraFont.display)
            Text("Headline").font(HydraFont.headline).tracking(HydraFont.Tracking.headline)
            Text("Title large").font(HydraFont.titleLarge).tracking(HydraFont.Tracking.title)
            Text("Title medium").font(HydraFont.titleMedium)
            Text("Title small").font(HydraFont.titleSmall)
            Text("Body large").font(HydraFont.bodyLarge)
            Text("Body, the default for running text.").font(HydraFont.body).foregroundStyle(HydraColors.body)
            Text("Body small").font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
            Text("Label large · medium · small").font(HydraFont.labelLarge)
            Overline("Overline · Recently played")
            Text("HYDRA-4F2K").font(HydraFont.mono)
        }
    }
}

private struct ButtonsSample: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Flow(spacing: 10) {
                Button("Retry") {}.hydraButton(.primary)
                Button("Retry") {}.hydraButton(.primary).disabled(true)
            }
            Button("Add to library", systemImage: "plus") {}.hydraButton(.primary(accent: Color(hex: 0xB0527A)))
            Flow(spacing: 10) {
                Button("Back") {}.hydraButton(.outline)
                Button("Delete", role: .destructive) {}.hydraButton(.danger)
            }
            Button("Choose folder", systemImage: "folder") {}.hydraButton(.outline(accent: HydraColors.warning))
            Button("Get Hydra Cloud") {}.hydraButton(.cloud)
            Button("In your library", systemImage: "checkmark") {}.hydraButton(.success)
            Flow(spacing: 10) {
                Button("See all", systemImage: "chevron.right") {}.labelStyle(.trailingIcon).hydraButton(.text)
                Button("Manage") {}.hydraButton(.text)
                Button("Cancel") {}.hydraButton(.text).disabled(true)
            }
            Button("Small primary", systemImage: "arrow.clockwise") {}.hydraButton(.primary, size: .small)
        }
    }
}

private struct IconButtonsSample: View {
    @State private var favorite = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Flow(spacing: 12) {
                Button("Search", systemImage: "magnifyingglass") {}.labelStyle(.iconOnly).hydraIconButton()
                Button("In library", systemImage: "checkmark") {}.labelStyle(.iconOnly).hydraIconButton(.success)
                Button("Back", systemImage: "chevron.left") {}.labelStyle(.iconOnly).hydraIconButton(.plain)
                Button("More options", systemImage: "ellipsis") {}.labelStyle(.iconOnly).hydraIconButton().disabled(true)
                Button("Close", systemImage: "xmark") {}.labelStyle(.iconOnly).hydraIconButton(size: .small)
            }
            Flow(spacing: 12) {
                HydraFavoriteButton(favorite: favorite, accessibilityLabel: "Favorite") { favorite.toggle() }
                HydraFavoriteButton(favorite: true, accessibilityLabel: "Favorite") {}
                HydraFavoriteButton(favorite: false, accessibilityLabel: "Favorite", isEnabled: false) {}
            }
            // On artwork, where these buttons live on the game page.
            Flow(spacing: 10) {
                Button("Add to library", systemImage: "plus") {}.hydraButton(.primary(accent: Color(hex: 0xC2513A)))
                HydraFavoriteButton(favorite: favorite, accessibilityLabel: "Favorite") { favorite.toggle() }
            }
            .padding(16)
            .background { PreviewArt(top: Color(hex: 0x5A2F4A), bottom: Color(hex: 0x2A1A3A)) }
            .clipShape(.hydraRounded(HydraRadius.large))
        }
    }
}

private struct InputsSample: View {
    @State private var empty = ""
    @State private var filled = "hades"
    @State private var privateProfile = true
    @State private var mature = false

    var body: some View {
        VStack(spacing: 12) {
            HydraSearchField(text: $empty, prompt: "Search library")
            HydraSearchField(text: $filled, prompt: "Search library")
            HydraSearchLauncher(prompt: "Search games") {}
            VStack(spacing: 0) {
                HydraSwitch("Private profile", isOn: $privateProfile).padding(.horizontal, 16).frame(minHeight: 52)
                HydraDivider()
                HydraSwitch("Show mature content", isOn: $mature).padding(.horizontal, 16).frame(minHeight: 52)
                HydraDivider()
                HydraSwitch("Disabled", isOn: .constant(true)).padding(.horizontal, 16).frame(minHeight: 52).disabled(true)
            }
            .background(HydraColors.surfaceLow, in: .hydraRounded(HydraRadius.large))
        }
    }
}

private enum SamplePeriod: String, CaseIterable { case week = "Week", allTime = "All time" }
private enum SampleScope: String, CaseIterable { case global = "Global", friends = "Friends" }
private enum SampleMode: String, CaseIterable { case games = "Games", recomps = "Recompilations" }

private struct SegmentedSample: View {
    @State private var period = SamplePeriod.week
    @State private var scope = SampleScope.global
    @State private var mode = SampleMode.games

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SideBySideOrStacked(spacing: 8) {
                HydraSegmented(selection: $scope, label: \.rawValue)
                HydraSegmented(selection: $period, label: \.rawValue)
            }
            HydraSegmented(selection: $period, title: "Period", label: \.rawValue)
            HydraSegmented(selection: $mode, label: \.rawValue) { $0 == .games ? "gamecontroller" : "display" }
        }
    }
}

private struct TabsSample: View {
    @State private var filter = 0
    @State private var sort = 1
    @State private var ascending = false
    @State private var profile = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HydraTabRow(tabs: [HydraTab("All", count: 64), HydraTab("Unlocked", count: 12), HydraTab("Locked", count: 52)], selectedIndex: filter) { filter = $0 }
            HydraTabRow(
                tabs: [
                    HydraTab("Most voted"),
                    HydraTab("Newest", systemImage: "arrow.down", iconRotation: .degrees(ascending ? 180 : 0)),
                    HydraTab("Highest score", systemImage: "arrow.down"),
                ],
                selectedIndex: sort
            ) { index in
                if index == sort { ascending.toggle() } else { sort = index }
            }
            HydraTabRow(tabs: [HydraTab("Library"), HydraTab("Reviews", count: 8), HydraTab("Gallery", count: 31)], selectedIndex: profile, scrollable: true) { profile = $0 }
        }
        .padding(.horizontal, -16)
    }
}

private struct ChipsSample: View {
    @State private var selected = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    HydraChip("All", isSelected: selected == 0, count: 934) { selected = 0 }
                    HydraChip("Favorites", isSelected: selected == 1, systemImage: "heart") { selected = 1 }
                    HydraChip("Recomps", isSelected: selected == 2, systemImage: "display") { selected = 2 }
                    Menu {
                        Button("Newest") {}
                        Button("Oldest") {}
                    } label: {
                        HydraChipLabel("Newest", trailingSystemImage: "chevron.down")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.hydraChip())
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .padding(.horizontal, -16)
            Flow(spacing: 8) {
                HydraTag("Action")
                HydraTag("Metroidvania")
                StatusBadge("Rare", tone: HydraColors.rare, systemImage: "star.fill")
                StatusBadge("Online", tone: HydraColors.success, textColor: HydraColors.successText)
            }
            Flow(spacing: 8) {
                CountBadge(4)
                CountBadge(CountBadge.max)
                CountBadge(12, fill: HydraColors.badgeFill, ink: HydraColors.secondary)
                OverlayPill("32 h", systemImage: "clock")
                OverlayPill("1.2K", systemImage: "heart.fill")
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { PreviewArt() }
            .clipShape(.hydraRounded(HydraRadius.medium))
        }
    }
}

private struct LayoutSample: View {
    @State private var expanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader("Recently played", count: "12") {
                Button("See all", systemImage: "chevron.right") {}.labelStyle(.trailingIcon).hydraButton(.text)
            }
            .padding(.horizontal, -16)
            Overline("Online · 3")
            ExpandableSectionHeader("Online", isExpanded: expanded, onToggle: { expanded.toggle() }) {
                StatusDot(HydraColors.success)
            } badge: {
                CountBadge(3, fill: HydraColors.badgeFill, ink: HydraColors.secondary)
            }
            .padding(.horizontal, -16)
            ExpandableSectionHeader("Offline", isExpanded: false, onToggle: {}) {
                StatusDot(HydraColors.offline)
            }
            .padding(.horizontal, -16)
            HydraProgressBar(0.62)
            HydraProgressBar(0.3, height: 6, color: HydraColors.platinum)
            HydraDivider().padding(.vertical, 8)
            SheetActionItem("Share", systemImage: "square.and.arrow.up") {}
                .padding(.horizontal, -16)
            SheetActionItem("Pinned", systemImage: "pin", action: {}) {
                Image(systemName: "checkmark").foregroundStyle(HydraColors.brandTeal)
            }
            .padding(.horizontal, -16)
            SheetActionItem("Remove from library", systemImage: "trash", destructive: true) {}
                .padding(.horizontal, -16)
            HydraTitleView("Hades II", subtitle: "Achievements", overline: "Supergiant Games") {
                Avatar(name: "Hades", background: Color(hex: 0x7A2A1C), size: 32)
            }
        }
    }
}

private struct CardsSample: View {
    var body: some View {
        VStack(spacing: 12) {
            StatsCard([
                StatItem(label: "Games", value: "934", systemImage: "gamecontroller"),
                StatItem(label: "Playtime", value: "1,204 h", systemImage: "clock"),
                StatItem(label: "Friends", value: "48", systemImage: "person.2"),
            ])
            HydraCard(padding: 16, action: {}, accessibilityHint: "Open review") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tappable card").font(HydraFont.titleSmall)
                    Text("Highlights while pressed, like a grouped row.").font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HydraCard {
                EmptyState(icon: .wifiOff, title: "No connection", message: "You're offline. Try again once you're connected.") {
                    Button("Retry") {}.hydraButton(.primary, size: .regular)
                }
            }
        }
    }
}

private struct AvatarsSample: View {
    var body: some View {
        Flow(spacing: 16) {
            Avatar(name: "marrow", background: Color(hex: 0x8A4B2A)).withPresence(true)
            Avatar(name: "Rafael", background: HydraColors.brandBlue, size: 56).withPresence(false)
            Avatar(name: "light", background: Color(hex: 0xE9E2C8), size: 56)
            Avatar(name: "", background: HydraColors.surfaceHigh, size: 36, cornerRadius: 18)
            CloudLogoTile(subscribed: true)
            CloudLogoTile(subscribed: false)
        }
    }
}

private struct BrandSample: View {
    var body: some View {
        Flow(spacing: 24) {
            HydraLogoShape().frame(width: 55, height: 49)
            SteamLogoShape().frame(width: 32, height: 32)
            EpicShieldShape().frame(width: 32, height: 32)
            EpicLogoShape().frame(width: 32, height: 32)
            CloudLogoTile(subscribed: true, size: 64)
        }
        .foregroundStyle(HydraColors.muted)
    }
}

private struct IconsSample: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 8)], spacing: 14) {
            ForEach(HydraIcon.allCases, id: \.self) { icon in
                HydraIconImage(icon)
                    .font(.body)
                    .frame(width: 40, height: 28)
                    .accessibilityLabel(icon.rawValue)
            }
        }
        .foregroundStyle(HydraColors.muted)
    }
}

private struct ImagesSample: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                RemoteImage(nil as String?)
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .clipShape(.hydraRounded(HydraRadius.medium))
                Text("Placeholder").font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                RemoteImage(nil as String?) {
                    HydraColors.surfaceHigh
                } failure: {
                    Image(systemName: "photo").foregroundStyle(HydraColors.secondary)
                }
                .aspectRatio(2 / 3, contentMode: .fit)
                .clipShape(.hydraRounded(HydraRadius.medium))
                Text("Failure").font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                RemoteImage(PreviewAnimation.gifURL())
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .clipShape(.hydraRounded(HydraRadius.medium))
                Text("Animated").font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("A banner row")
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 90, alignment: .bottomLeading)
                    .background { PreviewArt(top: Color(hex: 0x3555A8), bottom: Color(hex: 0x12305C)) }
                    .background { BannerBackground(nil, scrim: HydraColors.scrim) }
                    .clipShape(.hydraRounded(HydraRadius.medium))
                Text("Banner").font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary)
            }
        }
    }
}

private struct HeroSample: View {
    var body: some View {
        HStack(spacing: 8) {
            ForEach([0, 60, 140], id: \.self) { scrolled in
                VStack(spacing: 6) {
                    // The page has scrolled the hero up by `scrolled`; the artwork stays put and fades.
                    PreviewArt(top: Color(hex: 0x3F6F63), bottom: Color(hex: 0x0D2A33))
                        .frame(height: 120)
                        .heroScrollFade(scrolled: CGFloat(scrolled), fadeDistance: 120)
                        .offset(y: -CGFloat(scrolled))
                        .frame(height: 120, alignment: .top)
                        .clipShape(.hydraRounded(HydraRadius.medium))
                        .background(HydraColors.surfaceLowest, in: .hydraRounded(HydraRadius.medium))
                    Text("scrolled \(scrolled)").font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary)
                }
            }
        }
    }
}

/// Lays samples out in rows that wrap, so the catalog stays on screen at accessibility text sizes.
private struct Flow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width.map { min($0, width) } ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

#Preview("Design catalog") {
    DesignCatalog()
}
