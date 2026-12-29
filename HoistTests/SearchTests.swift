import XCTest
@testable import Hoist

final class SearchTests: XCTestCase {
    private func on(_ text: String) -> Set<String> { Set(FlagSearch.shared.find(text).showing.map(\.country.code)) }
    private func named(_ text: String) -> [String] { FlagSearch.shared.find(text).named.map(\.code) }
    private func why(_ text: String, _ code: String) -> [String]? {
        FlagSearch.shared.find(text).showing.first { $0.country.code == code }?.why
    }

    func testBirdFindsEveryBirdAndOnlyBirds() {
        XCTAssertEqual(on("bird"), ["al", "bo", "dm", "ec", "eg", "fj", "gt", "kz", "ki", "mx", "md", "me", "pg", "rs", "ug", "zm", "zw"])
        XCTAssertEqual(
            on("eagle"), ["al", "eg", "kz", "mx", "md", "me", "rs", "zm"], "eagles in the text of Poland and Kosovo are not on their flags")
        XCTAssertTrue(on("animal").isSuperset(of: on("bird").union(["bt", "lk", "ad", "hr", "pe"])))
        XCTAssertEqual(why("bird", "mx"), ["Brown eagle"])
        XCTAssertEqual(named("bird"), [])
    }

    func testColoursBelongToTheThingTheyDescribe() {
        XCTAssertEqual(on("green star"), ["dm", "ma", "sn"])
        XCTAssertEqual(on("red crescent"), ["bn", "dz", "tn"])
        XCTAssertEqual(on("gold star"), on("yellow star"))
        XCTAssertTrue(on("red flag with a star").contains("vn"), "the star need not be red")
        XCTAssertTrue(on("red white blue").isSuperset(of: ["fr", "nl", "us", "ru", "gb"]))
        XCTAssertTrue(
            on("red white blue").isDisjoint(with: ["it", "ad"]), "a tiny white mitre does not make Andorra a red, white and blue flag")
        XCTAssertTrue(on("red white blue").contains("kh"), "but a large white temple counts")
        XCTAssertFalse(on("black").contains("sm"), "outlines are not colours of the flag")
        XCTAssertEqual(on("red, white and blue"), on("blue white red"))
        XCTAssertEqual(on("maroon"), on("dark red"))
        XCTAssertTrue(on("maroon").isSuperset(of: ["qa", "lv"]))
        XCTAssertTrue(on("light blue").contains("ar"))
        XCTAssertFalse(on("light blue").contains("fr"))
        XCTAssertEqual(on("purple"), ["dm", "es"], "no flag is mainly purple, so small things count")
        XCTAssertEqual(on("purple star"), ["dm"], "no star is purple, so offer the flag that has both")
        XCTAssertEqual(why("red white blue", "fr"), [])
    }

    func testOrdinaryWordsNumbersAndPluralsWork() {
        for (a, b) in [
            ("moons", "moon"), ("birds", "bird"), ("crosses", "cross"), ("volcanoes", "volcano"), ("leaves", "leaf"), ("gun", "rifle"),
            ("snake", "serpent"), ("3 stars", "three stars"), ("Stars", "star"), ("6-pointed star", "six pointed star"),
            ("STAR  and CRESCENT", "crescent star")
        ] {
            XCTAssertEqual(on(a), on(b), a)
            XCTAssertFalse(on(a).isEmpty, a)
        }
        XCTAssertEqual(on("moon").isSuperset(of: ["tr", "pw", "la", "np"]), true)
        XCTAssertTrue(on("weapon").isSuperset(of: ["sa", "mz", "ke", "om", "lk", "ao", "bb", "gt"]))
        XCTAssertEqual(on("fifty stars"), ["us"])
        XCTAssertEqual(on("union jack"), ["au", "fj", "gb", "nz", "tv"])
        XCTAssertEqual(on("nordic cross"), ["dk", "fi", "is", "no", "se"])
        XCTAssertEqual(on("map"), ["cy", "xk"])
        XCTAssertEqual(on("dragon"), ["bt", "mt"])
    }

    func testTypingMistakesAreForgiven() {
        for (typed, meant) in [
            ("egle", "eagle"), ("eagel", "eagle"), ("brids", "bird"), ("cresent", "crescent"), ("yelow", "yellow"),
            ("traingle", "triangle"),
            ("dragn", "dragon"), ("gren star", "green star"), ("kross", "cross"), ("elehpant", "")
        ] {
            let r = FlagSearch.shared.find(typed)
            XCTAssertEqual(Set(r.showing.map(\.country.code)), meant.isEmpty ? [] : on(meant), typed)
            XCTAssertEqual(r.insteadOf, meant.isEmpty ? nil : meant, typed)
        }
        XCTAssertEqual(named("columbia"), ["co"])
        XCTAssertEqual(named("phillipines"), ["ph"])
        XCTAssertEqual(named("Turkey"), ["tr"])
        XCTAssertNil(FlagSearch.shared.find("bird").insteadOf)
        XCTAssertTrue(FlagSearch.shared.find("qwxz").isEmpty)
        XCTAssertTrue(FlagSearch.shared.find("  ").isEmpty)
    }

    func testTheWaySomeoneTypesNeverGoesBlank() {
        for word in ["bird", "crescent", "coat of arms", "palm tree", "green star", "union jack"] {
            for n in 3...word.count {
                XCTAssertFalse(FlagSearch.shared.find(String(word.prefix(n))).isEmpty, String(word.prefix(n)))
            }
        }
    }

    func testEveryCountryIsStillFoundByNameAndCapital() {
        for c in Atlas.shared.countries {
            for t in [
                c.name, c.spokenName, c.capital, c.name.folding(options: .diacriticInsensitive, locale: nil), String(c.name.prefix(3))
            ] {
                XCTAssertTrue(named(t).contains(c.code), "\(t) should find \(c.name)")
            }
        }
        XCTAssertEqual(on("key"), ["va"])
        XCTAssertEqual(named("key"), [], "not Reykjavík")
        XCTAssertTrue(Set(named("stan")).isSuperset(of: ["pk", "kz", "uz"]))
    }

    func testEveryFlagHasColoursAndEveryThingFindsItsFlag() {
        for c in Atlas.shared.countries {
            XCTAssertTrue(c.elements.contains { $0.names.isEmpty }, "\(c.name) has no colours")
            XCTAssertTrue(c.elements.contains { !$0.names.isEmpty }, "\(c.name) has nothing on it")
            for e in c.elements { XCTAssertTrue(on(e.name).contains(c.code), "\(e.name) should find \(c.name)") }
        }
    }

    func testSearchingKeepsUpWithTyping() {
        _ = FlagSearch.shared
        let start = Date()
        for t in ["b", "bi", "bird", "green star", "red white blue", "zzzzzz", "phillipines", "traingel"] { _ = FlagSearch.shared.find(t) }
        XCTAssertLessThan(Date().timeIntervalSince(start) / 8, 0.03)
    }
}
