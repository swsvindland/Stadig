import BridgeSupport
import Foundation
import Testing

extension LiftCoreSuites {
    /// A share as either app writes it in percent (`Int(percent:)`), beside the iPhone's own formatter.
    @Suite("Whole percents") struct WholePercentTests {
        private func iOS(_ share: Double) -> String {
            share.formatted(.percent.precision(.fractionLength(0)).grouping(.never).locale(Locale(identifier: "en_US")))
        }

        /// 23 of 40 is 57.5%, which is 58 on iOS, and a hair less when it's multiplied out.
        @Test func aPartOfACountReadsAsIOSWritesIt() {
            for planned in 1...80 {
                for done in 0...planned {
                    let share = Double(done) / Double(planned)
                    #expect("\(Int(percent: share))%" == iOS(share), "\(done) of \(planned)")
                }
            }
        }

        /// Shares of a day's calories, those over all of it, and falls.
        @Test func everyThousandthReadsAsIOSWritesIt() {
            for thousandth in -1_500...1_500 {
                let share = Double(thousandth) / 1_000
                #expect("\(Int(percent: share))%" == iOS(share).replacing("-0%", with: "0%"), "\(share)")
            }
        }

        @Test func whatIsNoNumberIsNone() { #expect(Int(percent: .nan) == 0 && Int(percent: .infinity) == Int(Int32.max)) }
    }
}
