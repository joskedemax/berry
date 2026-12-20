import Foundation
import RadarCore

/// Looks school holidays up at OpenHolidays, a public list of holidays.
/// It asks for a country and a stretch of time. Nothing about you or your calendar goes along.
enum SchoolSearch {
    /// The languages of the phone, the way the list names them: "NL", "EN".
    static var languages: [String] {
        var out: [String] = []
        for one in Locale.preferredLanguages {
            let code = String(one.prefix(2)).uppercased()
            if !out.contains(code) { out.append(code) }
        }
        return out
    }

    private static func ask(_ what: String, _ query: [String: String]) async -> Data? {
        var parts = URLComponents(string: "https://openholidaysapi.org/" + what)
        parts?.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts?.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, answer) = try? await URLSession.shared.data(for: request), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    /// Every school holiday of a country: what is left of this school year, and all of the next.
    private static func holidays(_ country: String, _ now: Date, _ calendar: Calendar) async -> Data? {
        let stamp = DateFormatter()
        stamp.calendar = Calendar(identifier: .gregorian)
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = calendar.timeZone
        stamp.dateFormat = "yyyy-MM-dd"
        let until = calendar.date(from: DateComponents(year: SchoolYear.start(of: now, calendar: calendar) + 2, month: 8, day: 31)) ?? now
        return await ask("SchoolHolidays", ["countryIsoCode": country, "validFrom": stamp.string(from: now), "validTo": stamp.string(from: until)])
    }

    /// The school holidays of one place in a country. Nothing: nobody answered, or the list has none for it.
    static func breaks(country: String, place: String, from now: Date = Date(), calendar: Calendar = .current) async -> [SchoolBreak]? {
        guard let data = await holidays(country, now, calendar) else { return nil }
        return SchoolYear.found(in: data, for: place, languages: languages, calendar: calendar)
    }

    /// The places of a country to pick from. No places: the whole country has one calendar, or `any` is false
    /// and the list has no school holidays for it at all. Nothing: nobody answered.
    static func places(country: String, from now: Date = Date(), calendar: Calendar = .current) async -> (places: [SchoolPlace], any: Bool)? {
        async let asked = holidays(country, now, calendar)
        async let parts = ask("Subdivisions", ["countryIsoCode": country])
        async let sorts = ask("Groups", ["countryIsoCode": country])
        guard let holidays = await asked, let regions = await parts, let kinds = await sorts,
              let places = SchoolYear.places(holidays: holidays, regions: regions, kinds: kinds, languages: languages) else { return nil }
        return (places, SchoolYear.found(in: holidays, calendar: calendar) != nil)
    }
}
