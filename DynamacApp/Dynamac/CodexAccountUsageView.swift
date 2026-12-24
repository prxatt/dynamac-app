import SwiftUI
import Defaults

/// Account allowance never substitutes for the context count on an individual agent row.
struct CodexAccountUsageView: View {
    let usage: CodexAccountUsagePayload
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Default(.dynamacGlassStyle) private var glassStyle
    @State private var shownAt = Date()
    @State private var showDetails = false
    @State private var detailPage = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { clock in
            VStack(alignment: .leading, spacing: 2) {
                if usage.isDisplayable(now: clock.date) {
                    if showDetails {
                        details
                    } else {
                        meter("5 hr", window: usage.fiveHour, now: clock.date)
                        meter("Weekly", window: usage.weekly, now: clock.date)
                        Button { detailPage = 0; showDetails = true } label: {
                            HStack(spacing: 4) {
                                Text(summary).lineLimit(1)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Codex usage details, \(summary)")
                        .accessibilityHint("Show reset and expiry dates inline")
                    }
                } else {
                    Text(statusText(now: clock.date))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }

    }

    private var summary: String {
        let resets = usage.availableResets.map { "\($0) \($0 == 1 ? "reset" : "resets")" } ?? "Resets unreported"
        let credits = usage.unlimitedCredits ? "Unlimited credits" : usage.creditBalance.map { "\($0) credits" } ?? "Credits unreported"
        return "\(resets) · \(credits)"
    }
    /// A reading that takes more than a few seconds is reported as not reported, never as endless loading.
    private func statusText(now: Date) -> String {
        switch usage.status {
        case .loading: now.timeIntervalSince(shownAt) > 4 ? "5 hr and weekly not reported" : "Checking allowance…"
        case .signInRequired: "Sign in to Codex to see allowance"
        case .ready, .unavailable: "5 hr and weekly not reported"
        }
    }

    private func meter(_ title: String, window: CodexAccountUsagePayload.Window?, now: Date) -> some View {
        let pending = window?.resetsAt.map { $0 <= now } ?? false
        let remaining = window?.remainingPercent
        let brand = glassStyle == .liquidLight ? DynamacPalette.cobalt : DynamacPalette.cobaltInkOnDark
        return LedgerRow(label: title, share: pending ? nil : window.map { $0.usedPercent / 100 },
                         value: pending ? "Refreshing" : remaining.map { "\($0.formatted(.number.precision(.fractionLength(0))))% left" } ?? "Unreported",
                         color: brand, ink: DynamacChrome.primaryLabel(for: glassStyle), secondary: DynamacChrome.secondaryLabel(for: glassStyle))
            .accessibilityLabel("Codex \(title) allowance")
            .accessibilityValue(pending ? "Waiting for reset report" : remaining.map { "\($0.formatted()) percent remaining" } ?? "Not reported")
    }

    private struct DetailRow {
        let title: String
        let date: Date?
        let value: String?
    }
    private var detailRows: [DetailRow] {
        var rows: [DetailRow] = []
        if let date = usage.fiveHour?.resetsAt { rows.append(.init(title: "5 hr resets", date: date, value: nil)) }
        if let date = usage.weekly?.resetsAt { rows.append(.init(title: "Weekly resets", date: date, value: nil)) }
        rows += usage.resetExpiries.map { .init(title: "Reset expires", date: $0, value: nil) }
        if (usage.availableResets ?? 0) > 0, usage.resetExpiries.isEmpty {
            rows.append(.init(title: "Reset expiry", date: nil, value: "Unreported"))
        }
        if usage.creditBalance != "0" && !usage.unlimitedCredits {
            rows.append(.init(title: "Credit expiry", date: nil, value: "Unreported"))
        }
        return rows
    }
    private var details: some View {
        let rows = detailRows
        let pages = max(1, (rows.count + 1) / 2)
        let page = min(detailPage, pages - 1)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Button { showDetails = false } label: {
                    Label("Allowance", systemImage: "chevron.left")
                }.accessibilityLabel("Back to Codex allowance")
                Spacer(minLength: 0)
                if pages > 1 {
                    Button { detailPage = max(0, page - 1) } label: {
                        Image(systemName: "chevron.left").frame(width: 18, height: 12)
                    }.disabled(page == 0).accessibilityLabel("Previous expiry dates")
                    Text("\(page + 1)/\(pages)").monospacedDigit()
                    Button { detailPage = min(pages - 1, page + 1) } label: {
                        Image(systemName: "chevron.right").frame(width: 18, height: 12)
                    }.disabled(page == pages - 1).accessibilityLabel("Next expiry dates")
                }
            }
            .buttonStyle(.plain)
            ForEach(Array(rows.dropFirst(page * 2).prefix(2).enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline) {
                    Text(row.title)
                    Spacer(minLength: 4)
                    if let date = row.date {
                        Text(date, format: .dateTime.month(.abbreviated).day().hour().minute()).lineLimit(1)
                    } else {
                        Text(row.value ?? "Unreported")
                    }
                }
            }
            if rows.isEmpty { Text("Expiry dates unreported") }
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
    }
}
