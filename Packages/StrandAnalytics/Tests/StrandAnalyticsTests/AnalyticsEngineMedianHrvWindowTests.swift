import XCTest
@testable import StrandAnalytics
import WhoopProtocol

/// The "Typical" HRV window: the night's HRV as the MEDIAN of its 5-min window RMSSDs instead of their
/// mean (`analyzeDay(medianHrvWindow:)`).
///
/// Pins three things: a few artefact-inflated windows lift the mean and leave the median where the night
/// was; the median keeps the mean path's #1118 rule (a refused main night is not replaced by the nap);
/// and the option is off by default, so every existing caller still gets the mean.
final class AnalyticsEngineMedianHrvWindowTests: XCTestCase {
    private let profile = UserProfile(weightKg: 75, heightCm: 178, age: 30, sex: "male")
    private let day = "2026-07-27"

    private var dayStart: Int { AnalyticsEngine.dayStartUtcSeconds(day) }
    private var nightStart: Int { dayStart - 4 * 3600 }            // 20:00 the evening before
    private var nightEnd: Int { nightStart + 600 * 60 }             // 06:00 on `day`: 120 five-minute windows
    private var noisyFrom: Int { nightStart + 500 * 60 }            // the last 20 windows, on a window edge
    private var napStart: Int { dayStart + 13 * 3600 }
    private var napEnd: Int { napStart + 40 * 60 }

    private func hr(_ start: Int, _ end: Int) -> [HRSample] {
        stride(from: start, to: end, by: 30).map { HRSample(ts: $0, bpm: 52 + ($0 / 300) % 4) }
    }

    /// One beat per second alternating around 1000 ms by `swing`: RMSSD = 2 × swing.
    private func cleanRR(_ start: Int, _ end: Int, swing: Int) -> [RRInterval] {
        (start ..< end).map { RRInterval(ts: $0, rrMs: ($0 - start) % 2 == 0 ? 1_000 - swing : 1_000 + swing) }
    }

    /// Two beats in every second: refused by the #1118 over-count gate.
    private func overCountedRR(_ start: Int, _ end: Int) -> [RRInterval] {
        (start ..< end).flatMap { [RRInterval(ts: $0, rrMs: 880), RRInterval(ts: $0, rrMs: 960)] }
    }

    /// 100 windows at RMSSD 40 and 20 windows inflated to about three times that.
    private func noisyNight() -> [RRInterval] {
        cleanRR(nightStart, noisyFrom, swing: 20) + cleanRR(noisyFrom, nightEnd, swing: 60)
    }

    private func night() -> SleepSession {
        SleepSession(start: nightStart, end: nightEnd, efficiency: 0.9,
                     stages: [StageSegment(start: nightStart, end: nightEnd, stage: "light")],
                     restingHR: nil, avgHRV: nil)
    }

    private func nap() -> SleepSession {
        SleepSession(start: napStart, end: napEnd, efficiency: 0.9,
                     stages: [StageSegment(start: napStart, end: napEnd, stage: "light")],
                     restingHR: nil, avgHRV: nil)
    }

    func testAFewNoisyWindowsMoveTheMeanButNotTheMedian() throws {
        let rr = noisyNight()
        let mean = try XCTUnwrap(AnalyticsEngine.analyzeDay(day: day, hr: hr(nightStart, nightEnd), rr: rr,
                                                            profile: profile, providedSleep: [night()]).daily.avgHrv)
        let median = try XCTUnwrap(AnalyticsEngine.analyzeDay(day: day, hr: hr(nightStart, nightEnd), rr: rr,
                                                              profile: profile, providedSleep: [night()],
                                                              medianHrvWindow: true).daily.avgHrv)
        XCTAssertEqual(median, 40, accuracy: 1e-9, "the middle window of the night is a clean one")
        XCTAssertGreaterThan(mean, 45, "precondition: the inflated windows do pull the mean up")
        // The default path is the session mean, unchanged.
        let sessionMean = try XCTUnwrap(SleepStager.sessionAvgHRV(start: nightStart, end: nightEnd,
                                                                  rr: rr.sortedByTsStable()))
        XCTAssertEqual(mean, sessionMean, accuracy: 1e-9)
    }

    /// The mean path's #1118 rule holds here too: when the gate refuses the main night, the day holds
    /// rather than reporting the nap as the night.
    func testARefusedMainNightIsNotReplacedByTheNap() {
        let rr = overCountedRR(nightStart, nightEnd) + cleanRR(napStart, napEnd, swing: 30)
        let res = AnalyticsEngine.analyzeDay(day: day, hr: hr(nightStart, nightEnd) + hr(napStart, napEnd), rr: rr,
                                             profile: profile, providedSleep: [night(), nap()],
                                             medianHrvWindow: true)
        XCTAssertNil(res.daily.avgHrv)
    }

    /// The deep-sleep window wins when both are asked for, as the settings picker can only ever send one.
    func testDeepSleepTakesPrecedence() {
        // The only stage is "light", so the deep-only pool is empty and the deep window reports nil.
        let res = AnalyticsEngine.analyzeDay(day: day, hr: hr(nightStart, nightEnd), rr: noisyNight(),
                                             profile: profile, providedSleep: [night()],
                                             deepHrvWindow: true, medianHrvWindow: true)
        XCTAssertNil(res.daily.avgHrv)
    }
}
