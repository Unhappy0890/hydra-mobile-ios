import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let reportDetailsMax = 255

/// "Report for cheating": who, where they rank, and optional details for a moderator.
/// Android's `ReportCheaterSheet`.
struct ReportCheaterSheet: View {
    let entry: LeaderboardEntry
    let metric: LeaderboardMetric
    let period: LeaderboardPeriod
    let onReport: (String) -> Void
    let onDismiss: () -> Void
    @State private var details = ""

    var body: some View {
        let value = metricValue(metric, entry.value)
        let name = entry.user.displayName
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        UserAvatar(user: entry.user.toSummary(), size: 40)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(name).font(HydraFont.body.weight(.bold)).foregroundStyle(HydraColors.muted)
                            Text("\(metricTitle(metric)) · \(periodLabel(period)) · #\(entry.rank) · \(value)")
                                .font(HydraFont.labelSmall.weight(.regular))
                                .foregroundStyle(HydraColors.body)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(HydraColors.surfaceLowest, in: .rect(cornerRadius: 4))
                    Text("\(name) will be reported for cheating on this ranking (#\(entry.rank), \(value)). A moderator will review it.", bundle: #bundle)
                        .font(HydraFont.body)
                        .foregroundStyle(HydraColors.body)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Details (optional)", bundle: #bundle).font(HydraFont.labelSmall.weight(.regular)).foregroundStyle(HydraColors.body)
                        TextField("", text: $details, prompt: Text("What looks wrong about this record?", bundle: #bundle).foregroundStyle(HydraColors.placeholder), axis: .vertical)
                            .lineLimit(3...6)
                            .font(HydraFont.body)
                            .foregroundStyle(HydraColors.muted)
                            .textInputAutocapitalization(.sentences)
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .background(HydraColors.background, in: .rect(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(HydraColors.borderStrong, lineWidth: 1))
                            .onChange(of: details) { if details.count > reportDetailsMax { details = String(details.prefix(reportDetailsMax)) } }
                            .accessibilityLabel(String(localized: "Details (optional)", bundle: #bundle))
                        Text("\(details.count)/\(reportDetailsMax)")
                            .font(HydraFont.labelSmall.weight(.regular))
                            .foregroundStyle(HydraColors.placeholder)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(String(localized: "Report for cheating", bundle: #bundle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: #bundle), action: onDismiss) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Report", bundle: #bundle), systemImage: "flag") { onReport(details) }
                }
            }
        }
    }
}

#Preview("Report sheet") {
    let user = FakeLeaderboardsRepository.leaderboardUser(FakeData.ana)
    ReportCheaterSheet(
        entry: LeaderboardEntry(rank: 2, value: 86_400, user: user),
        metric: LeaderboardMetric(id: LeaderboardMetric.playtime, label: "Playtime", kind: .duration),
        period: .week, onReport: { _ in }, onDismiss: {}
    )
    .preferredColorScheme(.dark)
}
