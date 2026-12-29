import Foundation

/// Pairs that even flag fans mix up, with the detail that tells them apart.
struct LookAlike: Identifiable, Sendable {
    let a: String, b: String
    let tell: String
    /// Hard to tell apart even for someone who knows both. These are the ones in The Gauntlet.
    var close = false
    var id: String { a + b }

    /// So close that Flaggle never deals both in one round.
    static let twins: [Set<String>] = [["td", "ro"], ["id", "mc"]]

    static let all: [LookAlike] = [
        .init(a: "td", b: "ro", tell: "Chad's blue is slightly darker, close to indigo. That is the only difference.", close: true),
        .init(
            a: "id", b: "mc",
            tell: "Same colours in the same order. Indonesia's flag is longer, at 2:3. Monaco's is nearly square, at 4:5.", close: true),
        .init(a: "pl", b: "id", tell: "Poland is white over red. Indonesia is red over white.", close: true),
        .init(
            a: "ie", b: "ci", tell: "Ireland has green at the hoist. Côte d'Ivoire has orange. Ireland's flag is also longer.", close: true),
        .init(a: "nl", b: "lu", tell: "Luxembourg's blue is a light sky blue. The Dutch blue is much darker.", close: true),
        .init(
            a: "au", b: "nz",
            tell: "New Zealand has four red stars. Australia has six white ones, including the big star under the Union Jack.", close: true),
        .init(a: "no", b: "is", tell: "Norway is a red flag with a blue cross. Iceland is a blue flag with a red cross.", close: true),
        .init(a: "ml", b: "gn", tell: "Mirror images. Mali begins with green at the hoist, Guinea with red.", close: true),
        .init(a: "sn", b: "ml", tell: "Senegal has a green star in the yellow band. Mali's is plain.", close: true),
        .init(
            a: "si", b: "sk",
            tell: "Slovakia's shield is large and shows a double cross. Slovenia's is small, sits high and shows a mountain.", close: true),
        .init(a: "ru", b: "si", tell: "The same three stripes, but Slovenia adds a shield near the hoist.", close: true),
        .init(
            a: "co", b: "ec", tell: "Both have a yellow stripe half the height of the flag. Ecuador has the coat of arms in the centre.",
            close: true),
        .init(
            a: "ve", b: "co", tell: "Venezuela's stripes are equal and carry an arc of eight stars. Colombia's yellow is twice as tall.",
            close: true),
        .init(
            a: "sv", b: "ni",
            tell: "Nicaragua's emblem is a triangle in a circle. El Salvador's is ringed by a green laurel wreath with flags.", close: true),
        .init(a: "hn", b: "ar", tell: "Honduras has five blue stars. Argentina has a sun, and a paler blue."),
        .init(a: "qa", b: "bh", tell: "Qatar is maroon with nine points. Bahrain is red with five.", close: true),
        .init(a: "in", b: "ne", tell: "India has a blue wheel with 24 spokes. Niger has a plain orange disc.", close: true),
        .init(a: "us", b: "lr", tell: "Liberia has one star and 11 stripes. The United States has 50 stars and 13 stripes."),
        .init(a: "my", b: "us", tell: "Malaysia's canton holds a yellow crescent and star."),
        .init(a: "jo", b: "ps", tell: "Jordan has a white star in the red triangle. Palestine's is plain.", close: true),
        .init(a: "sd", b: "ps", tell: "Sudan's triangle is green, and its stripes run red, white, black.", close: true),
        .init(a: "ae", b: "kw", tell: "The Emirates have a red vertical band. Kuwait has a black trapezium."),
        .init(a: "eg", b: "iq", tell: "Egypt has a gold eagle. Iraq has green script.", close: true),
        .init(a: "ye", b: "eg", tell: "The same stripes, but Yemen's white band is empty."),
        .init(a: "bd", b: "jp", tell: "The same disc. Bangladesh has a green field, and its disc is shifted towards the hoist."),
        .init(a: "pw", b: "bd", tell: "Palau is a yellow moon on light blue. Bangladesh is a red sun on green."),
        .init(
            a: "at", b: "lv", tell: "Austria is bright red with equal stripes. Latvia is dark carmine with a narrow white band.",
            close: true),
        .init(a: "hu", b: "it", tell: "The same colours turned on their side. Hungary's stripes are horizontal."),
        .init(a: "bg", b: "hu", tell: "Bulgaria runs white, green, red. Hungary runs red, white, green.", close: true),
        .init(a: "mx", b: "it", tell: "Mexico has an eagle in the centre, a darker green and a longer shape."),
        .init(
            a: "be", b: "de",
            tell: "Belgium's bars are vertical and run black, yellow, red. Germany's are horizontal and run black, red, gold."),
        .init(a: "bo", b: "gh", tell: "Ghana has a black star. Bolivia has a coat of arms."),
        .init(a: "et", b: "bo", tell: "Bolivia has red on top. Ethiopia has green on top, and a blue disc.", close: true),
        .init(
            a: "cm", b: "sn", tell: "Cameroon's middle band is red with a yellow star. Senegal's is yellow with a green star.", close: true),
        .init(a: "cu", b: "cz", tell: "Both have a triangle at the hoist. Cuba's is red with a star over five stripes. Czechia's is blue."),
        .init(a: "th", b: "cr", tell: "Opposites. Thailand has blue in the middle, Costa Rica has red.", close: true),
        .init(a: "tr", b: "tn", tell: "Tunisia's crescent and star are red inside a white disc. Türkiye's are white on red."),
        .init(a: "ke", b: "ss", tell: "South Sudan has a blue triangle with a yellow star. Kenya has a shield and spears."),
        .init(a: "fi", b: "gr", tell: "Finland's cross spans the whole flag. Greece's is a small cross in the canton beside nine stripes."),
        .init(a: "sg", b: "mc", tell: "Singapore has a crescent and five stars in the red half.")
    ]

    static let close = all.filter(\.close)

    static func involving(_ code: String) -> [LookAlike] { all.filter { $0.a == code || $0.b == code } }
    /// How to tell two flags apart, if they are a pair that people mix up.
    static func tell(_ a: String, _ b: String) -> String? { involving(a).first { $0.a == b || $0.b == b }?.tell }
}
