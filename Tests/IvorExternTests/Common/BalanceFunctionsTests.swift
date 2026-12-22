// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct BalanceFunctionsTests {
}

// MARK: -

extension BalanceFunctionsTests {
    @Test(arguments: [(100, 100, 0), (50, 100, -12), (127, 100, 4), (71, 100, -6), (1, 100, -80)])
    func balance_followsTheVelocityCurve(volume: Double,
                                         reference: Double,
                                         expected: Int) {
        #expect(balance(volume: volume, reference: reference) == expected)
    }

    @Test(arguments: [(0, 100), (-1, 100), (100, 0), (100, -1)])
    func balance_notPositive_isNil(volume: Double,
                                   reference: Double) {
        #expect(balance(volume: volume, reference: reference) == nil)
    }

    @Test
    func balanceFactor_minus12_aboutHalves() {
        #expect(abs(balanceFactor(-12) - 0.501) < 0.001)
    }

    @Test
    func balanceFactor_minus40_isOneTenth() {
        #expect(abs(balanceFactor(-40) - 0.1) < 1e-12)
    }

    @Test
    func balanceFactor_oppositeBalances_cancel() {
        for balance in [1, 6, 12, 25, 40] {
            #expect(abs(balanceFactor(balance) * balanceFactor(-balance) - 1) < 1e-12)
        }
    }

    @Test
    func balanceFactor_plus12_aboutDoubles() {
        #expect(abs(balanceFactor(12) - 1.995) < 0.001)
    }

    @Test
    func balanceFactor_plus40_isTen() {
        #expect(abs(balanceFactor(40) - 10) < 1e-12)
    }

    @Test
    func balanceFactor_rises_withBalance() {
        #expect(balanceFactor(-1) < balanceFactor(0))
        #expect(balanceFactor(0) < balanceFactor(1))
    }

    @Test
    func balanceFactor_zero_isOne() {
        #expect(balanceFactor(0) == 1)
    }

    @Test(arguments: [(100, 0, false),
                      (50, -12, false),
                      (49, -12, false),
                      (20, -12, true),
                      (0, -12, true),
                      (1_000, 12, false)])
    func importedBalance_staysInRange_reportingOnlyARaise(volume: Double,
                                                          expected: Int,
                                                          isClamped: Bool) {
        let result = importedBalance(volume: volume, reference: 100)

        #expect(result.balance == expected)
        #expect(result.isClamped == isClamped)
    }

    @Test
    func importedBalance_undoesBalanceFactor() {
        for balance in -12...12 {
            #expect(importedBalance(volume: 100 * balanceFactor(balance), reference: 100) == (balance, false))
        }
    }
}
