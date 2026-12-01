// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct BalanceFunctionsTests {
}

// MARK: -

extension BalanceFunctionsTests {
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
}
