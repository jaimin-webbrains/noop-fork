import SwiftUI
import StrandDesign
import StrandAnalytics

// MARK: - Simple mode
//
// Simple mode is for someone opening NOOP for the first time, especially someone coming from the
// official WHOOP app. It adds a plain-language reading of the three daily scores under the Today hero,
// trims the More list to the screens a new wearer needs, and shows a short one-time guide. Nothing is
// removed: one switch ("Show all features", in More and in Settings) brings every screen back.
//
// Display only. No score, stored value or analytics path reads these preferences.

/// Preference keys for Simple mode.
enum SimpleModePrefs {
    /// ON shows the plain-language summary and the shorter More list. Default ON so the first launch is
    /// the simple one; the advanced screens stay one switch away.
    static let enabledKey = "noop.simpleMode"
    static let defaultEnabled = true
    /// Set once the first-run guide has been closed, so it shows once.
    static let guideSeenKey = "noop.simpleGuideSeen"
}

/// The plain-language sentence for each daily score. Pure, so the wording can be tested without a view.
///
/// The bands are the ones the app already uses: Charge's red / yellow / green cut-offs from
/// `RecoveryScorer`, Effort's light / moderate / high / all-out bands read on WHOOP's 0–21 axis and
/// mapped onto the stored 0–100 axis, and Rest's 70 / 85 sleep-performance cut-offs.
enum SimpleScoreWords {
    /// Effort band edges on the stored 0–100 axis, from WHOOP's 10 / 14 / 18.
    static let effortModerate = StrainScorer.effortValue(fromWhoopStrain: 10)
    static let effortHigh = StrainScorer.effortValue(fromWhoopStrain: 14)
    static let effortAllOut = StrainScorer.effortValue(fromWhoopStrain: 18)

    static let restGood: Double = 85
    static let restEnough: Double = 70

    static func charge(_ pct: Double?) -> String {
        guard let pct else {
            return String(localized: "Charge appears after a night's sleep with the strap on.")
        }
        if pct >= RecoveryScorer.bandYellowMax {
            return String(localized: "Well recovered. A good day to push hard.")
        }
        if pct >= RecoveryScorer.bandRedMax {
            return String(localized: "Partly recovered. Train if you like, but listen to your body.")
        }
        return String(localized: "Low recovery. Keep today easy and rest well tonight.")
    }

    /// `value` is on the stored 0–100 axis, whatever scale the wearer displays.
    static func effort(_ value: Double?) -> String {
        guard let value else {
            return String(localized: "Effort builds up through the day as your heart works.")
        }
        if value >= effortAllOut { return String(localized: "Very hard day. Make sleep a priority tonight.") }
        if value >= effortHigh { return String(localized: "Hard day. Leave time to recover.") }
        if value >= effortModerate { return String(localized: "Moderate effort so far.") }
        return String(localized: "Light day so far.")
    }

    static func rest(_ pct: Double?) -> String {
        guard let pct else {
            return String(localized: "Rest appears after you sleep with the strap on.")
        }
        if pct >= restGood { return String(localized: "You slept well.") }
        if pct >= restEnough { return String(localized: "You slept enough, but not your best.") }
        return String(localized: "Short or broken sleep. Try for an earlier night.")
    }
}

/// The Today card: one plain sentence per score, under the hero.
struct SimpleScoreSummaryCard: View {
    let charge: Double?
    /// Stored 0–100 Effort.
    let effort: Double?
    let rest: Double?
    var surfaceOpacity: Double = 1
    var onLearnMore: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("IN PLAIN WORDS")
                .font(StrandFont.overline).tracking(1.6)
                .foregroundStyle(StrandPalette.textTertiary)
            row(String(localized: "Charge"), SimpleScoreWords.charge(charge), StrandPalette.chargeColor)
            row(String(localized: "Effort"), SimpleScoreWords.effort(effort), StrandPalette.effortColor)
            row(String(localized: "Rest"), SimpleScoreWords.rest(rest), StrandPalette.restColor)
            Button(action: onLearnMore) {
                Text("How these scores work")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.accent)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NoopPanelSurface(cornerRadius: 22, surfaceOpacity: surfaceOpacity))
    }

    private func row(_ name: String, _ sentence: String, _ tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(tint).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text(sentence)
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The one-time first-run guide: what the three scores mean, where things are, and how to show every
/// feature. Shown once after the Terms, onboarding and What's New gates; reopened from Settings.
struct SimpleModeGuideView: View {
    var onClose: () -> Void
    @State private var showScoring = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Welcome to NOOP")
                        .font(StrandFont.title1)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text("Four things to know. Everything else can wait.")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)

                    step("1", String(localized: "Three daily scores"),
                         String(localized: "Charge is how recovered you are. Effort is how hard your heart worked today. Rest is how well you slept. Each runs from 0 to 100."))
                    step("2", String(localized: "Colours tell you what to do"),
                         String(localized: "Green Charge means a good day to push. Yellow means train with care. Red means rest. Today also says it in plain words under the scores."))
                    step("3", String(localized: "Where to look"),
                         String(localized: "Today for your scores, Trends for how they change over weeks, Sleep for last night. Workouts, Breathe and Alarms are under More."))
                    step("4", String(localized: "More when you want it"),
                         String(localized: "NOOP starts in Simple mode. Turn on Show all features in More or Settings to see every screen. Tap the i next to any score for its full explanation."))
                    step("!", String(localized: "Use one app at a time"),
                         String(localized: "Your strap can only send its history to one app. If the official WHOOP app also syncs it, both apps miss parts of each night and their numbers disagree."))

                    Button { showScoring = true } label: {
                        Text("How the scores are calculated")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.accent)
                    }
                    .buttonStyle(.plain)

                    Button(action: onClose) {
                        Text("Got it")
                            .font(StrandFont.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(StrandPalette.accent)
                    .foregroundStyle(StrandPalette.goldDeepText)   // label on the accent fill
                    .padding(.top, 8)
                }
                .padding(NoopMetrics.screenHPadding)
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .sheet(isPresented: $showScoring) {
                NavigationStack { ScoringGuideView(onClose: { showScoring = false }) }
            }
        }
    }

    private func step(_ mark: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(mark)
                .font(StrandFont.headline)
                .foregroundStyle(StrandPalette.accent)
                .frame(width: 28, height: 28)
                .background(Circle().fill(StrandPalette.accent.opacity(0.14)))
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text(body)
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NoopPanelSurface(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}
