import SwiftUI
import Charts

struct QuickLookStatsView: View {
    let stats: StatsStore

    @State private var week: [DailyStats] = []
    @State private var hoveredDay: DailyStats?
    @State private var isConfirmingClear = false

    var body: some View {
        VStack(spacing: 12) {
            let today = week.last
            ScoreRing(score: today?.screenScore)
            HStack(spacing: 8) {
                metric(L10n.string("Screen Time"), IdleReturnBanner.formatAway(today?.activeSeconds ?? 0))
                metric(L10n.string("Breaks"), "\(today?.restCount ?? 0)")
                    .help(L10n.format(
                        "%lld taken, %lld natural, %lld skipped, %lld postponed",
                        today?.breaksTaken ?? 0, today?.naturalBreaks ?? 0, today?.breaksSkipped ?? 0, today?.postponeCount ?? 0
                    ))
                metric(L10n.string("Longest Streak"), IdleReturnBanner.formatAway(today?.longestStreakSeconds ?? 0))
            }
            QuickLookCard { trend }
            clearControls
        }
        .onAppear(perform: reload)
    }

    private func reload() { week = stats.weeklyStats(endingOn: Date()) }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 17, weight: .semibold)).monospacedDigit()
            Text(title).font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .cardSurface()
        .accessibilityElement(children: .combine)
    }

    // MARK: - Trend

    @ViewBuilder private var trend: some View {
        HStack {
            Text(L10n.string("Screen time, last 7 days")).foregroundStyle(.secondary)
            Spacer()
            if let hoveredDay {
                Text("\(hoveredDay.date.formatted(.dateTime.weekday().locale(L10n.locale))) · \(IdleReturnBanner.formatAway(hoveredDay.activeSeconds))")
                    .monospacedDigit()
            }
        }
        .font(.caption)
        Chart(week) { day in
            BarMark(
                x: .value(L10n.string("Day"), day.date, unit: .day),
                y: .value(L10n.string("Minutes"), day.activeSeconds / 60),
                width: .ratio(0.6)
            )
            .cornerRadius(4)
            .foregroundStyle(DaydreamerTheme.accentReadable.opacity(hoveredDay == nil || hoveredDay == day ? 1 : 0.4))
            .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).locale(L10n.locale)))
            .accessibilityValue(IdleReturnBanner.formatAway(day.activeSeconds))
        }
        .chartYAxis(.hidden)
        // Keeps an hour of headroom, so a first few minutes of data don't fill the whole chart.
        .chartYScale(domain: 0...max(60, week.map { $0.activeSeconds / 60 }.max() ?? 0))
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow).locale(L10n.locale), centered: true)
            }
        }
        .chartOverlay { proxy in
            Color.clear
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    guard case .active(let location) = phase, let date: Date = proxy.value(atX: location.x) else {
                        hoveredDay = nil
                        return
                    }
                    hoveredDay = week.last { $0.date <= date }
                }
        }
        .frame(height: 80)
    }

    // MARK: - Clear

    /// Confirmed in place: a separate dialog would close the panel.
    private var clearControls: some View {
        HStack {
            if isConfirmingClear {
                Text(L10n.string("Delete all recorded stats?")).font(.caption)
                Spacer()
                Button(L10n.string("Cancel")) { isConfirmingClear = false }
                Button(L10n.string("Delete"), role: .destructive) {
                    stats.clearAllStats()
                    isConfirmingClear = false
                    reload()
                }
            } else {
                Text(L10n.string("Stored only on this Mac")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.string("Clear Stats")) { isConfirmingClear = true }
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .buttonStyle(WarmButtonStyle())
    }
}

private struct ScoreRing: View {
    /// nil until there is something to score today.
    let score: Int?

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.18), lineWidth: 9)
            Circle()
                .trim(from: 0, to: Double(score ?? 0) / 100)
                .stroke(DaydreamerTheme.accentReadable, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(score.map(String.init) ?? "–")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(score == nil ? L10n.string("No data yet") : L10n.string("Screen Score"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: 74)
            }
        }
        .frame(width: 108, height: 108)
        .padding(.vertical, 4)
        .help(L10n.string("Based on breaks taken versus skipped, and on your longest stretch without a break"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("Screen Score"))
        .accessibilityValue(score.map { L10n.format("%lld out of 100", $0) } ?? L10n.string("No data yet"))
    }
}
