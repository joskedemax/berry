import Foundation
import RadarCore

/// Looks the school holidays of Flanders up at OpenHolidays, a public list of holidays.
/// It asks for a region and a stretch of time. Nothing about you or your calendar goes along.
enum SchoolSearch {
    static func flanders(from now: Date = Date(), calendar: Calendar = .current) async -> [SchoolBreak]? {
        let stamp = DateFormatter()
        stamp.calendar = Calendar(identifier: .gregorian)
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = calendar.timeZone
        stamp.dateFormat = "yyyy-MM-dd"
        // What is left of this school year, and all of the next.
        let until = calendar.date(from: DateComponents(year: SchoolYear.start(of: now, calendar: calendar) + 2, month: 8, day: 31)) ?? now
        var parts = URLComponents(string: "https://openholidaysapi.org/SchoolHolidays")
        parts?.queryItems = [
            URLQueryItem(name: "countryIsoCode", value: "BE"), URLQueryItem(name: "groupCode", value: "BE-NL"),
            URLQueryItem(name: "languageIsoCode", value: "NL"),
            URLQueryItem(name: "validFrom", value: stamp.string(from: now)), URLQueryItem(name: "validTo", value: stamp.string(from: until)),
        ]
        guard let url = parts?.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, answer) = try? await URLSession.shared.data(for: request), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return SchoolYear.found(in: data, calendar: calendar)
    }
}
