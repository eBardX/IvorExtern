// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import Testing

struct DynamicShapeLevelTests {
}

// MARK: -

extension DynamicShapeLevelTests {
    @Test
    func init_afterTheSameName_repeatsOnlyAnExactLevel() throws {
        #expect(try DynamicShape.Level(#require(Dynamic(plain: "0.41")), after: "p").name == nil)
        #expect(try DynamicShape.Level(#require(Dynamic(plain: "0.41")), after: "f").name == "p")
        #expect(DynamicShape.Level(.p, after: "p").name == "p")
    }

    // 0.45 is halfway from p to mp, but sounds nearer to mp.
    @Test(arguments: [("0.4", "p", true),
                      ("0.41", "p", false),
                      ("0.45", "mp", false),
                      ("0.97", "ffff", false),
                      ("0.02", "pppp", false),
                      ("0", "pppp", false)])
    func init_namesTheNearestLevel(dynamic: String,
                                   name: String,
                                   isExact: Bool) throws {
        let level = try DynamicShape.Level(#require(Dynamic(plain: dynamic)))

        #expect(level.name == name)
        #expect(level.isExact == isExact)
    }
}
