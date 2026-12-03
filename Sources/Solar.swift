import Foundation

struct ZoneCoordinate: Equatable {
    var latitude: Double
    var longitude: Double
}

enum ZoneLocation {
    static func coordinate(for identifier: String) -> ZoneCoordinate? {
        coordinate(for: identifier, in: systemTable())
    }

    static func coordinate(for identifier: String, in table: String) -> ZoneCoordinate? {
        for line in table.split(whereSeparator: \.isNewline) {
            if line.isEmpty || line.hasPrefix("#") { continue }
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= 3, fields[2] == Substring(identifier) else { continue }
            return parse(String(fields[1]))
        }
        return nil
    }

    static func resolved(for timeZone: TimeZone, at date: Date) -> ZoneCoordinate {
        if let known = coordinate(for: timeZone.identifier) {
            return known
        }
        let hours = Double(timeZone.secondsFromGMT(for: date)) / 3600
        return ZoneCoordinate(latitude: 25, longitude: hours * 15)
    }

    static func parse(_ raw: String) -> ZoneCoordinate? {
        let body = raw.dropFirst()
        guard let split = body.firstIndex(where: { $0 == "+" || $0 == "-" }) else { return nil }
        let latitude = String(raw[..<split])
        let longitude = String(raw[split...])
        guard let lat = component(latitude, degreeDigits: 2),
              let lon = component(longitude, degreeDigits: 3) else {
            return nil
        }
        return ZoneCoordinate(latitude: lat, longitude: lon)
    }

    private static func systemTable() -> String {
        let paths = [
            "/var/db/timezone/zoneinfo/zone.tab",
            "/usr/share/zoneinfo/zone.tab",
        ]
        for path in paths {
            if let text = try? String(contentsOfFile: path, encoding: .utf8) {
                return text
            }
        }
        return ""
    }

    private static func component(_ raw: String, degreeDigits: Int) -> Double? {
        guard let sign = raw.first, sign == "+" || sign == "-" else { return nil }
        let digits = raw.dropFirst()
        let expected = [degreeDigits + 2, degreeDigits + 4]
        guard expected.contains(digits.count), digits.allSatisfy(\.isNumber) else { return nil }
        let degreeEnd = digits.index(digits.startIndex, offsetBy: degreeDigits)
        let minuteEnd = digits.index(degreeEnd, offsetBy: 2)
        guard let degrees = Double(digits[..<degreeEnd]),
              let minutes = Double(digits[degreeEnd..<minuteEnd]) else {
            return nil
        }
        let seconds = minuteEnd < digits.endIndex ? Double(digits[minuteEnd...]) ?? 0 : 0
        let value = degrees + minutes / 60 + seconds / 3600
        return sign == "-" ? -value : value
    }
}

/// One local day split into light and dark spans, as fractions of the day (0...1).
struct DayTimeline: Equatable {
    struct Segment: Equatable {
        var start: Double
        var end: Double
        var appearance: DayAppearance
    }

    struct Mark: Equatable {
        var date: Date
        var fraction: Double
        var appearance: DayAppearance
    }

    /// A clock hour on the bar. On a 23- or 25-hour day the hours are not evenly spaced.
    struct Tick: Equatable {
        var hour: Int
        var fraction: Double
    }

    var day: DateInterval
    var segments: [Segment]
    var marks: [Mark]
    var ticks: [Tick]

    func fraction(of date: Date) -> Double {
        guard day.duration > 0 else { return 0 }
        return min(max(date.timeIntervalSince(day.start) / day.duration, 0), 1)
    }
}

enum SolarDay {
    /// Built from `nextTransition`, so the bar shows the same switch times the app acts on.
    static func timeline(on date: Date, timeZone: TimeZone, coordinate: ZoneCoordinate) -> DayTimeline {
        let calendar = ChinaClock.calendar(timeZone)
        guard let day = calendar.dateInterval(of: .day, for: date), day.duration > 0 else {
            return DayTimeline(day: DateInterval(start: date, duration: 0), segments: [], marks: [], ticks: [])
        }
        var marks: [DayTimeline.Mark] = []
        var cursor = day.start
        while marks.count < 4,
              let next = nextTransition(after: cursor, timeZone: timeZone, coordinate: coordinate),
              next.date < day.end {
            let fraction = next.date.timeIntervalSince(day.start) / day.duration
            marks.append(DayTimeline.Mark(date: next.date, fraction: fraction, appearance: next.appearance))
            cursor = next.date
        }
        var segments: [DayTimeline.Segment] = []
        var start = 0.0
        var current = appearance(at: day.start, timeZone: timeZone, coordinate: coordinate)
        for mark in marks {
            if mark.fraction > start {
                segments.append(DayTimeline.Segment(start: start, end: mark.fraction, appearance: current))
            }
            start = mark.fraction
            current = mark.appearance
        }
        segments.append(DayTimeline.Segment(start: start, end: 1, appearance: current))
        var timeline = DayTimeline(day: day, segments: segments, marks: marks, ticks: [])
        timeline.ticks = [0, 6, 12, 18].compactMap { hour in
            // A skipped hour (America/Havana starts DST at midnight) resolves to the next real one; label that.
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day.start)
                .map { DayTimeline.Tick(hour: calendar.component(.hour, from: $0), fraction: timeline.fraction(of: $0)) }
        } + [DayTimeline.Tick(hour: 24, fraction: 1)]
        return timeline
    }

    static func appearance(at date: Date, timeZone: TimeZone, coordinate: ZoneCoordinate) -> DayAppearance {
        // The first change sits at the start of a solar day two UTC dates back, so one always precedes `date`.
        changes(around: date, coordinate: coordinate).last { $0.date <= date }?.appearance ?? .dark
    }

    static func nextChangeDescription(after date: Date, timeZone: TimeZone, coordinate: ZoneCoordinate) -> String {
        guard let next = nextTransition(after: date, timeZone: timeZone, coordinate: coordinate) else {
            return appearance(at: date, timeZone: timeZone, coordinate: coordinate) == .light ? "全天浅色" : "全天深色"
        }
        let calendar = ChinaClock.calendar(timeZone)
        let time = clockTime(next.date, timeZone: timeZone)
        let when: String
        if calendar.isDate(next.date, inSameDayAs: date) {
            when = "今天 \(time)"
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: date),
                  calendar.isDate(next.date, inSameDayAs: tomorrow) {
            when = "明天 \(time)"
        } else {
            let parts = calendar.dateComponents([.month, .day], from: next.date)
            when = String(format: "%d月%d日 %@", parts.month ?? 0, parts.day ?? 0, time)
        }
        return "\(when) 切换为\(next.appearance.label)"
    }

    static func nextTransition(
        after date: Date,
        timeZone: TimeZone,
        coordinate: ZoneCoordinate
    ) -> (date: Date, appearance: DayAppearance)? {
        changes(around: date, coordinate: coordinate)
            .first { $0.date > date }
            .map { ($0.date, $0.appearance) }
    }

    private struct Change {
        var date: Date
        var appearance: DayAppearance
    }

    /// The moments the appearance changes, in time order, over the solar days of the UTC dates
    /// from two before `date` to two after. A solar day runs from 12 hours before its solar noon
    /// to the next solar day's start: light throughout in polar day, dark throughout in polar
    /// night, otherwise light from sunrise to sunset. Neighbouring entries always differ.
    ///
    /// Working by solar day, not by local date, keeps a local day that starts 14 hours before
    /// UTC midnight (Pacific/Kiritimati) and a sunset after local midnight (America/Nome in June)
    /// on the right day, and makes the start and end of polar day and night a reported change.
    private static func changes(around date: Date, coordinate: ZoneCoordinate) -> [Change] {
        let days = (-2...2).compactMap { sunTimes(on: date.addingTimeInterval(Double($0) * 86_400), coordinate: coordinate) }
        var changes: [Change] = []
        func begin(_ moment: Date, _ appearance: DayAppearance) {
            // A sunset that falls after the next solar day's start (a day just short of polar day) yields to it.
            if let last = changes.last, last.date >= moment { changes.removeLast() }
            if changes.last?.appearance != appearance { changes.append(Change(date: moment, appearance: appearance)) }
        }
        for day in days {
            if let sunrise = day.sunrise, let sunset = day.sunset {
                begin(day.start, .dark)
                begin(sunrise, .light)
                begin(sunset, .dark)
            } else {
                begin(day.start, day.polarDay ? .light : .dark)
            }
        }
        return changes
    }

    private struct SunTimes {
        /// 12 hours before solar noon.
        var start: Date
        var sunrise: Date?
        var sunset: Date?
        var polarDay: Bool
    }

    /// Sunrise and sunset around solar noon of the UTC date that contains `day`.
    private static func sunTimes(on day: Date, coordinate: ZoneCoordinate) -> SunTimes? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        guard let year = parts.year, let month = parts.month, let dayNumber = parts.day,
              let ordinal = calendar.ordinality(of: .day, in: .year, for: day) else {
            return nil
        }
        let gamma = 2 * Double.pi / 365 * Double(ordinal - 1)
        let equationOfTime = 229.18 * (
            0.000075
                + 0.001868 * cos(gamma)
                - 0.032077 * sin(gamma)
                - 0.014615 * cos(2 * gamma)
                - 0.040849 * sin(2 * gamma)
        )
        let declination = 0.006918
            - 0.399912 * cos(gamma)
            + 0.070257 * sin(gamma)
            - 0.006758 * cos(2 * gamma)
            + 0.000907 * sin(2 * gamma)
            - 0.002697 * cos(3 * gamma)
            + 0.00148 * sin(3 * gamma)
        guard let start = utcMinutes(-4 * coordinate.longitude - equationOfTime, year: year, month: month, day: dayNumber) else {
            return nil
        }
        let latitude = coordinate.latitude * .pi / 180
        let zenith = 90.833 * .pi / 180
        let cosineHourAngle = cos(zenith) / (cos(latitude) * cos(declination)) - tan(latitude) * tan(declination)
        if cosineHourAngle > 1 {
            return SunTimes(start: start, sunrise: nil, sunset: nil, polarDay: false)
        }
        if cosineHourAngle < -1 {
            return SunTimes(start: start, sunrise: nil, sunset: nil, polarDay: true)
        }
        let hourAngle = acos(cosineHourAngle) * 180 / .pi
        let sunriseUTC = 720 - 4 * (coordinate.longitude + hourAngle) - equationOfTime
        let sunsetUTC = 720 - 4 * (coordinate.longitude - hourAngle) - equationOfTime
        return SunTimes(
            start: start,
            sunrise: utcMinutes(sunriseUTC, year: year, month: month, day: dayNumber),
            sunset: utcMinutes(sunsetUTC, year: year, month: month, day: dayNumber),
            polarDay: false
        )
    }

    private static func utcMinutes(_ minutes: Double, year: Int, month: Int, day: Int) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let midnight = calendar.date(from: DateComponents(year: year, month: month, day: day)) else {
            return nil
        }
        return midnight.addingTimeInterval(minutes * 60)
    }

    private static func clockTime(_ date: Date, timeZone: TimeZone) -> String {
        let parts = ChinaClock.calendar(timeZone).dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
