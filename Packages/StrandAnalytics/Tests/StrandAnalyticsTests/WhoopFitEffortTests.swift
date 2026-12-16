import XCTest
@testable import StrandAnalytics
import WhoopProtocol

/// #2438: the Effort curve fitted to WHOOP's own Activity Strain (`StrainScorer.Method.whoopFit`).
///
/// The expected values come from the calibration tool, not from this implementation: `scenario()` in
/// `effort_calibration.py` (DX23876/effort-calibration f8e1304) evaluated with the same rounded constants
/// as `whoopFitA` / `whoopFitK` / `whoopFitBeta`, then mapped onto the 0–100 axis and rounded to 2 dp.
/// A test that re-derived them from the Swift would only check the Swift against itself.
final class WhoopFitEffortTests: XCTestCase {

    // Resting 60 and max 200 make the reserve 140 bpm, so every zone midpoint (55 … 95 % HRR) and every
    // below-zone intensity used here lands on a whole bpm. The weights then see exactly the intensity the
    // tool assumed, and a mismatch cannot hide inside rounding to an integer heart rate.
    private let rest = 60.0
    private let maxHR = 200.0

    private func bpm(_ pctHRR: Double) -> Int { Int((rest + (maxHR - rest) * pctHRR / 100.0).rounded()) }

    /// One reading a second, `minutes` at each intensity in turn, so N readings are N/60 minutes.
    private func series(_ blocks: [(minutes: Int, pct: Double)]) -> [HRSample] {
        var out: [HRSample] = []
        var ts = 1_700_000_000
        for block in blocks {
            for _ in 0 ..< block.minutes * 60 {
                out.append(HRSample(ts: ts, bpm: bpm(block.pct)))
                ts += 1
            }
        }
        return out
    }

    private func effort(_ blocks: [(minutes: Int, pct: Double)],
                        method: StrainScorer.Method = .whoopFit) -> Double? {
        StrainScorer.strain(series(blocks), maxHR: maxHR, restingHR: rest, method: method)
    }

    /// Both sides round to 2 dp, so a value on a rounding edge may land one step apart.
    private let twoDp = 0.010_001

    func testWorkoutsMatchTheCalibrationTool() throws {
        // (tool scenario, its 0–21 value) → Effort on 0–100
        XCTAssertEqual(try XCTUnwrap(effort([(30, 55)])), 32.15, accuracy: twoDp)                   // 30-minute brisk walk, 6.75
        XCTAssertEqual(try XCTUnwrap(effort([(20, 55), (25, 65)])), 47.50, accuracy: twoDp)         // 45-minute walk, 9.98
        XCTAssertEqual(try XCTUnwrap(effort([(60, 75)])), 71.75, accuracy: twoDp)                   // 1 h zone 3, 15.07
        XCTAssertEqual(try XCTUnwrap(effort([(60, 85)])), 83.57, accuracy: twoDp)                   // 1 h zone 4, 17.55
        XCTAssertEqual(try XCTUnwrap(effort([(20, 65), (30, 75), (30, 85), (10, 95)])), 86.52,
                       accuracy: twoDp)                                                             // 90 min intervals, 18.17
        XCTAssertEqual(try XCTUnwrap(effort([(30, 75), (150, 85), (30, 95)])), 97.33, accuracy: twoDp) // marathon 3:30, 20.44
    }

    /// The floor: time below zone 1 earns its own (small) weight above 20 % HRR and almost nothing under
    /// it, so a night asleep stays near zero while an easy walk still counts.
    func testTimeBelowZoneOneFollowsTheFloor() throws {
        XCTAssertEqual(try XCTUnwrap(effort([(60, 15)])), 1.99, accuracy: twoDp)    // 60 min stroll at 15 % HRR, 0.42
        XCTAssertEqual(try XCTUnwrap(effort([(60, 35)])), 24.37, accuracy: twoDp)   // 60 min easy walk at 35 % HRR, 5.12
        XCTAssertEqual(try XCTUnwrap(effort([(480, 10)])), 2.57, accuracy: twoDp)   // 8 h asleep at 10 % HRR, 0.54
    }

    /// What the change is for: light activity scores lower than the Edwards scale and hard work higher,
    /// which is the direction both errors against WHOOP run in.
    func testLightScoresBelowEdwardsAndHardScoresAbove() throws {
        let walk: [(minutes: Int, pct: Double)] = [(30, 55)]
        let marathon: [(minutes: Int, pct: Double)] = [(30, 75), (150, 85), (30, 95)]
        XCTAssertLessThan(try XCTUnwrap(effort(walk)), try XCTUnwrap(effort(walk, method: .edwards)))
        XCTAssertGreaterThan(try XCTUnwrap(effort(marathon)), try XCTUnwrap(effort(marathon, method: .edwards)))
    }

    /// 21 is an asymptote, as on WHOOP's own scale: no load reaches it, and none scores below zero.
    func testTheCurveStaysInsideTheScale() {
        XCTAssertEqual(StrainScorer.whoopFitStrain21(load: 0), 0)
        XCTAssertEqual(StrainScorer.whoopFitStrain21(load: -5), 0)
        // The tool's own `curve()` at these loads (same constants), approaching 21 without reaching it.
        for (load, tool) in [(1e3, 20.242457305634538), (1e6, 20.999513566697225),
                             (1e12, 20.999999177861305), (1e300, 20.999999999999996)] {
            let v = StrainScorer.whoopFitStrain21(load: load)
            XCTAssertEqual(v, tool, accuracy: 1e-12)
            XCTAssertLessThan(v, StrainScorer.whoopMaxStrain)
            XCTAssertTrue(v.isFinite)
        }
        XCTAssertLessThanOrEqual(StrainScorer.whoopFitEffort(load: 1e300), StrainScorer.maxStrain)
    }

    func testMoreLoadNeverScoresLess() {
        var previous = -1.0
        for step in 0 ... 400 {
            let v = StrainScorer.whoopFitStrain21(load: Double(step) * 2.5)
            XCTAssertGreaterThanOrEqual(v, previous)
            previous = v
        }
    }

    /// The memo is keyed on the method, so an Edwards answer is never served for the fitted curve or
    /// the other way round. Both share Edwards' denominator, which is exactly where a key built from the
    /// denominator alone would collide.
    func testTheMemoKeepsTheMethodsApart() throws {
        let hour: [(minutes: Int, pct: Double)] = [(60, 75)]
        let edwardsFirst = try XCTUnwrap(effort(hour, method: .edwards))
        let fitted = try XCTUnwrap(effort(hour))
        let edwardsAgain = try XCTUnwrap(effort(hour, method: .edwards))
        XCTAssertNotEqual(edwardsFirst, fitted)
        XCTAssertEqual(edwardsFirst, edwardsAgain)
        XCTAssertEqual(StrainScorer.logMapDenominator(method: .whoopFit, sex: "male"),
                       StrainScorer.logMapDenominator(method: .edwards, sex: "male"))
    }

    /// The method reaches the day's score through `analyzeDay`, by the route the Banister recipe takes
    /// (see `EffortMethodThreadingTests`). A flat hour at 45 % HRR earns nothing under Edwards and real
    /// credit under the fitted curve.
    func testTheMethodReachesTheDayScore() throws {
        let day = "2026-08-23"
        let start = AnalyticsEngine.dayStartUtcSeconds(day) + 10 * 3600
        let bpm45 = Int((60.0 + (190.0 - 60.0) * 0.45).rounded())
        let hour = (0 ..< 3600).map { HRSample(ts: start + $0, bpm: bpm45) }
        func score(_ method: StrainScorer.Method) -> Double? {
            AnalyticsEngine.analyzeDay(day: day, hr: hour, dayHr: hour, profile: UserProfile(age: 30, sex: "male"),
                                       maxHROverride: 190.0, effortMethod: method).strain
        }
        XCTAssertEqual(try XCTUnwrap(score(.edwards)), 0, accuracy: 1e-9)
        XCTAssertGreaterThan(try XCTUnwrap(score(.whoopFit)), 10)
    }
}
