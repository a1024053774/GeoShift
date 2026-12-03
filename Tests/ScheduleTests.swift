import Foundation

private var failures = 0

private func check(_ condition: Bool, _ message: String) {
    if !condition {
        failures += 1
        fputs("FAIL \(message)\n", stderr)
    }
}

private func date(timeZone: TimeZone, _ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar.date(from: DateComponents(
        year: year, month: month, day: day, hour: hour, minute: minute, second: second
    ))!
}

private func chinaParts(_ date: Date) -> DateComponents {
    ChinaClock.chinaCalendar().dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: date)
}

private func sanFranciscoParts(_ date: Date) -> DateComponents {
    ChinaClock.calendar(ChinaClock.sanFrancisco).dateComponents([.year, .month, .day, .hour, .minute], from: date)
}

private func clockSeconds(_ date: Date, timeZone: TimeZone) -> Int {
    let parts = ChinaClock.calendar(timeZone).dateComponents([.hour, .minute, .second], from: date)
    return (parts.hour ?? 0) * 3600 + (parts.minute ?? 0) * 60 + (parts.second ?? 0)
}

private func chinaSeconds(_ date: Date) -> Int {
    clockSeconds(date, timeZone: ChinaClock.china)
}

private func sanFranciscoSeconds(_ date: Date) -> Int {
    clockSeconds(date, timeZone: ChinaClock.sanFrancisco)
}

@main
private struct ScheduleTestMain {
    static func main() {
        runAll()
    }
}

private func runAll() {
let schedule = DaySchedule.default
let winter = date(timeZone: ChinaClock.sanFrancisco, 2026, 1, 15, 12)
let summer = date(timeZone: ChinaClock.sanFrancisco, 2026, 7, 15, 12)
let tuesdayNight = date(timeZone: ChinaClock.sanFrancisco, 2026, 9, 22, 22, 6)

check(ChinaClock.sanFranciscoLag(at: winter) == (16, 0), "January lag should be 16 hours, got \(ChinaClock.sanFranciscoLag(at: winter))")
check(!ChinaClock.sanFranciscoUsesDaylightSaving(at: winter), "January should be Pacific Standard Time")
check(ChinaClock.menuBarTitle(at: winter) == "1月16日 周五 04:00", "winter title was \(ChinaClock.menuBarTitle(at: winter))")
check(ChinaClock.appearance(at: winter, schedule: schedule) == .dark, "04:00 China should be dark")

check(ChinaClock.sanFranciscoLag(at: summer) == (15, 0), "July lag should be 15 hours, got \(ChinaClock.sanFranciscoLag(at: summer))")
check(ChinaClock.sanFranciscoUsesDaylightSaving(at: summer), "July should be Pacific Daylight Time")
check(ChinaClock.menuBarTitle(at: summer) == "7月16日 周四 03:00", "summer title was \(ChinaClock.menuBarTitle(at: summer))")

check(ChinaClock.sanFranciscoLag(at: tuesdayNight) == (15, 0), "September lag should be 15 hours")
check(ChinaClock.menuBarTitle(at: tuesdayNight) == "9月23日 周三 13:06", "Tuesday night title was \(ChinaClock.menuBarTitle(at: tuesdayNight))")
check(ChinaClock.zoneLine(at: tuesdayNight, timeZone: ChinaClock.sanFrancisco) == "9月22日 周二 22:06", "SF line was \(ChinaClock.zoneLine(at: tuesdayNight, timeZone: ChinaClock.sanFrancisco))")
check(ChinaClock.appearance(at: tuesdayNight, schedule: schedule) == .light, "13:06 China should be light")
check(ChinaClock.offsetSummary(at: tuesdayNight).contains("夏令时间"), "offset summary should use the daylight name: \(ChinaClock.offsetSummary(at: tuesdayNight))")
check(ChinaClock.offsetSummary(at: winter).contains("标准时间"), "offset summary should use the standard name: \(ChinaClock.offsetSummary(at: winter))")
check(!ChinaClock.offsetSummary(at: tuesdayNight).contains("16"), "daylight summary must not say 16 hours")
check(!ChinaClock.offsetSummary(at: winter).contains("15"), "standard summary must not say 15 hours")

let spring = ChinaClock.nextSanFranciscoDaylightSavingTransition(after: winter)
check(spring != nil, "system should report the next Pacific daylight transition")
if let spring {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    let parts = utc.dateComponents([.year, .month, .day, .hour, .minute], from: spring)
    check(parts.year == 2026 && parts.month == 3 && parts.day == 8 && parts.hour == 10 && parts.minute == 0, "spring transition was \(spring)")
    let before = spring.addingTimeInterval(-1)
    let after = spring.addingTimeInterval(1)
    check(!ChinaClock.sanFranciscoUsesDaylightSaving(at: before) && ChinaClock.sanFranciscoUsesDaylightSaving(at: after), "daylight flag should flip at the system transition")
    check(ChinaClock.sanFranciscoLag(at: before).hours == 16 && ChinaClock.sanFranciscoLag(at: after).hours == 15, "lag should follow the system transition")
    let chinaDelta = chinaSeconds(after) - chinaSeconds(before)
    let sanFranciscoDelta = sanFranciscoSeconds(after) - sanFranciscoSeconds(before)
    check(chinaDelta == 2, "China clock should advance 2 seconds across the transition, advanced \(chinaDelta)")
    check(sanFranciscoDelta == 3602, "San Francisco clock should spring forward one hour, advanced \(sanFranciscoDelta)")
}

let autumn = ChinaClock.nextSanFranciscoDaylightSavingTransition(after: summer)
check(autumn != nil, "system should report the autumn transition")
if let autumn {
    let before = autumn.addingTimeInterval(-1)
    let after = autumn.addingTimeInterval(1)
    check(ChinaClock.sanFranciscoUsesDaylightSaving(at: before) && !ChinaClock.sanFranciscoUsesDaylightSaving(at: after), "autumn transition should leave daylight saving")
    check(ChinaClock.sanFranciscoLag(at: before).hours == 15 && ChinaClock.sanFranciscoLag(at: after).hours == 16, "lag should become 16 after the autumn transition")
    check(ChinaClock.china.nextDaylightSavingTimeTransition(after: autumn) == nil, "China has no daylight-saving transition in the system database")
    check(ChinaClock.china.secondsFromGMT(for: autumn) == 8 * 3600, "China offset should stay 8 hours")
}

let septemberNext = ChinaClock.nextTransition(after: tuesdayNight, schedule: schedule)
check(septemberNext?.appearance == .dark, "next change after Tuesday night should be dark")
if let septemberNext {
    let china = chinaParts(septemberNext.date)
    let local = sanFranciscoParts(septemberNext.date)
    check(china.month == 9 && china.day == 23 && china.hour == 19 && china.minute == 0, "China switch was \(china)")
    check(local.month == 9 && local.day == 23 && local.hour == 4 && local.minute == 0, "SF switch during PDT was \(local)")
    check(ChinaClock.nextChangeDescription(after: tuesdayNight, schedule: schedule) == "今天 19:00 切换为深色", "description was \(ChinaClock.nextChangeDescription(after: tuesdayNight, schedule: schedule))")
}

let chinaNoon = date(timeZone: ChinaClock.china, 2026, 1, 16, 12)
let winterNext = ChinaClock.nextTransition(after: chinaNoon, schedule: schedule)
if let winterNext {
    let local = sanFranciscoParts(winterNext.date)
    check(winterNext.appearance == .dark, "noon China next change is dark")
    check(local.hour == 3 && local.day == 16, "19:00 China is 03:00 SF during standard time, got \(local)")
}

for (hour, minute, expected) in [(6, 59, DayAppearance.dark), (7, 0, .light), (18, 59, .light), (19, 0, .dark), (0, 0, .dark), (23, 59, .dark)] {
    let sample = date(timeZone: ChinaClock.china, 2026, 1, 16, hour, minute)
    check(ChinaClock.appearance(at: sample, schedule: schedule) == expected, "\(hour):\(minute) expected \(expected)")
}

let atSeven = date(timeZone: ChinaClock.china, 2026, 1, 16, 7)
let fromSeven = ChinaClock.nextTransition(after: atSeven, schedule: schedule)
check(fromSeven?.appearance == .dark && chinaParts(fromSeven!.date).hour == 19, "07:00 next should be 19:00 dark")

let atNineteen = date(timeZone: ChinaClock.china, 2026, 1, 16, 19)
let fromNineteen = ChinaClock.nextTransition(after: atNineteen, schedule: schedule)
let nineteenParts = chinaParts(fromNineteen!.date)
check(fromNineteen?.appearance == .light && nineteenParts.day == 17 && nineteenParts.hour == 7, "19:00 next should be next morning")

let wrapped = DaySchedule(lightMinutes: 22 * 60, darkMinutes: 6 * 60)
for (hour, minute, expected) in [(23, 0, DayAppearance.light), (5, 59, .light), (6, 0, .dark), (12, 0, .dark), (21, 59, .dark), (22, 0, .light)] {
    let sample = date(timeZone: ChinaClock.china, 2026, 1, 16, hour, minute)
    check(wrapped.appearance(atMinutes: hour * 60 + minute) == expected, "wrapped \(hour):\(minute)")
    _ = sample
}

let nineOhFive = date(timeZone: ChinaClock.china, 2026, 9, 23, 9, 5)
check(ChinaClock.menuBarTitle(at: nineOhFive) == "9月23日 周三 09:05", "padding was \(ChinaClock.menuBarTitle(at: nineOhFive))")

let boundary = date(timeZone: ChinaClock.china, 2026, 9, 23, 13, 6, 0)
let justAfter = date(timeZone: ChinaClock.china, 2026, 9, 23, 13, 6, 59)
check(ChinaClock.nextMinute(after: boundary) == date(timeZone: ChinaClock.china, 2026, 9, 23, 13, 7), "exact minute should schedule the following minute")
check(ChinaClock.nextMinute(after: justAfter) == date(timeZone: ChinaClock.china, 2026, 9, 23, 13, 7), "late second should still target the next minute")
check(ChinaClock.nextMinute(after: boundary).timeIntervalSince(boundary) == 60, "full minute interval")
check(ChinaClock.nextMinute(after: justAfter).timeIntervalSince(justAfter) == 1, "one second until the next displayed minute")

let newYorkSummer = date(timeZone: TimeZone(identifier: "America/New_York")!, 2026, 9, 26, 12)
let newYorkWinter = date(timeZone: TimeZone(identifier: "America/New_York")!, 2026, 1, 15, 12)
let zoneGroups = ZoneCatalog.groups(at: newYorkSummer)
let america = zoneGroups.first { $0.key == "America" }
let asia = zoneGroups.first { $0.key == "Asia" }
check(america?.title == "美洲", "America group title was \(america?.title ?? "missing")")
check(asia?.title == "亚洲", "Asia group title was \(asia?.title ?? "missing")")
check(america?.zones.contains { $0.identifier == "America/New_York" && $0.title == "New York (UTC-4)" } == true, "New York summer title was \(ZoneCatalog.title(for: "America/New_York", at: newYorkSummer))")
check(ZoneCatalog.title(for: "America/New_York", at: newYorkWinter) == "New York (UTC-5)", "New York winter title was \(ZoneCatalog.title(for: "America/New_York", at: newYorkWinter))")
check(asia?.zones.contains { $0.identifier == "Asia/Shanghai" && $0.title == "Shanghai (UTC+8)" } == true, "Shanghai was not grouped under Asia")
check(zoneGroups.contains { $0.key == "America/New_York" } == false, "New York must not be a top-level timezone list")
check(zoneGroups.map(\.key).firstIndex(of: "Asia")! < zoneGroups.map(\.key).firstIndex(of: "America")!, "continents should stay in a fixed order")
check(ZoneCatalog.title(for: "Asia/Kolkata", at: newYorkSummer) == "Kolkata (UTC+5:30)", "half-hour offset was \(ZoneCatalog.title(for: "Asia/Kolkata", at: newYorkSummer))")
check(ZoneCatalog.title(for: "America/Argentina/Buenos_Aires", at: newYorkSummer).hasPrefix("Argentina/Buenos Aires (UTC"), "region should stay visible")
let command = ZoneCatalog.administratorScript(identifier: "America/New_York")
check(command?.contains("/usr/sbin/systemsetup -settimezone America/New_York") == true, "timezone command was \(command ?? "nil")")
check(ZoneCatalog.administratorScript(identifier: "America/New_York; reboot") == nil, "shell metacharacters must be rejected")

let taipei = TimeZone(identifier: "Asia/Taipei")!
let newYork = TimeZone(identifier: "America/New_York")!
let noonInNewYork = date(timeZone: newYork, 2026, 9, 26, 12, 42)
check(ZoneLocation.parse("+2503+12130")?.latitude == 25.05, "Taipei latitude was \(String(describing: ZoneLocation.parse("+2503+12130")))")
check(abs((ZoneLocation.parse("+404251-0740023")?.longitude ?? 0) + 74.0064) < 0.01, "New York longitude")
let taipeiCoordinate = ZoneLocation.coordinate(for: "Asia/Taipei")
check(taipeiCoordinate != nil, "system zone table should include Taipei")
let taipeiPlace = taipeiCoordinate ?? ZoneCoordinate(latitude: 25.05, longitude: 121.5)
check(SolarDay.appearance(at: noonInNewYork, timeZone: taipei, coordinate: taipeiPlace) == .dark, "Taipei should be night while New York is afternoon")
check(ChinaClock.zoneLine(at: noonInNewYork, timeZone: taipei) == "9月27日 周日 00:42", "Taipei clock was \(ChinaClock.zoneLine(at: noonInNewYork, timeZone: taipei))")
check(ChinaClock.lagSummary(actual: taipei, disguise: newYork, at: noonInNewYork) == "伪装时区比实际时区慢 12 小时", "lag was \(ChinaClock.lagSummary(actual: taipei, disguise: newYork, at: noonInNewYork))")
let taipeiNoon = date(timeZone: taipei, 2026, 9, 26, 12)
check(SolarDay.appearance(at: taipeiNoon, timeZone: taipei, coordinate: taipeiPlace) == .light, "Taipei noon should be light")
let sunrise = SolarDay.nextChangeDescription(after: noonInNewYork, timeZone: taipei, coordinate: taipeiPlace)
check(sunrise.contains("切换为浅色"), "next Taipei change was \(sunrise)")

// Menu bar text. 2026-12-02 21:54 in New York (UTC-5) is 2026-12-03 10:54 (Thursday) in Taipei.
let shanghai = TimeZone(identifier: "Asia/Shanghai")!
let crossDay = date(timeZone: newYork, 2026, 12, 2, 21, 54)
let compactTaipei = ChinaClock.menuBarText(style: .compact, at: crossDay, actual: taipei, system: newYork)
check(compactTaipei == MenuBarText(time: "10:54", dayBadge: "+1", caption: nil), "compact cross-day was \(compactTaipei)")
let compactNewYork = ChinaClock.menuBarText(style: .compact, at: crossDay, actual: newYork, system: taipei)
check(compactNewYork == MenuBarText(time: "21:54", dayBadge: "\u{2212}1", caption: nil), "compact behind was \(compactNewYork)")
let compactSameDay = ChinaClock.menuBarText(style: .compact, at: crossDay, actual: taipei, system: shanghai)
check(compactSameDay.dayBadge == nil && compactSameDay.time == "10:54", "same-date zones must not show a badge: \(compactSameDay)")
let taipeiAfternoon = date(timeZone: taipei, 2026, 12, 3, 14, 0)
check(ChinaClock.menuBarText(style: .compact, at: taipeiAfternoon, actual: taipei, system: newYork).dayBadge == nil,
    "Taipei 14:00 is New York 01:00 on the same date, so no badge")
let taipeiMorning = date(timeZone: taipei, 2026, 12, 3, 7, 0)
check(ChinaClock.menuBarText(style: .compact, at: taipeiMorning, actual: taipei, system: newYork).dayBadge == "+1",
    "Taipei 07:00 is New York 18:00 the day before")
let twoLine = ChinaClock.menuBarText(style: .twoLine, at: crossDay, actual: taipei, system: newYork)
check(twoLine == MenuBarText(time: "10:54", dayBadge: nil, caption: "12/3 周四"), "two-line was \(twoLine)")
let full = ChinaClock.menuBarText(style: .full, at: crossDay, actual: taipei, system: newYork)
check(full == MenuBarText(time: "12月3日 周四 10:54", dayBadge: nil, caption: nil), "full was \(full)")
let iconOnly = ChinaClock.menuBarText(style: .iconOnly, at: crossDay, actual: taipei, system: newYork)
check(iconOnly == MenuBarText(time: "", dayBadge: nil, caption: nil), "icon-only was \(iconOnly)")
let utc = TimeZone(secondsFromGMT: 0)!
let farApart = date(timeZone: utc, 2026, 12, 3, 10, 30)
let kiritimati = TimeZone(identifier: "Pacific/Kiritimati")!
let pagoPago = TimeZone(identifier: "Pacific/Pago_Pago")!
check(ChinaClock.dayShift(at: farApart, shown: kiritimati, reference: pagoPago) == 2, "UTC+14 vs UTC-11 can be two dates apart")
check(ChinaClock.dayBadge(2) == "+2" && ChinaClock.dayBadge(-2) == "\u{2212}2" && ChinaClock.dayBadge(0) == nil, "badge text")

let styleSuite = "geoshift-tests-\(UUID().uuidString)"
if let styleDefaults = UserDefaults(suiteName: styleSuite) {
    check(MenuBarStyle.load(styleDefaults) == .compact, "an unset style should default to compact")
    styleDefaults.set("full", forKey: MenuBarStyle.defaultsKey)
    check(MenuBarStyle.load(styleDefaults) == .full, "a saved style should load")
    styleDefaults.set("wide", forKey: MenuBarStyle.defaultsKey)
    check(MenuBarStyle.load(styleDefaults) == .compact, "an unknown style should fall back to compact")
    styleDefaults.removePersistentDomain(forName: styleSuite)
}

check(ChinaClock.lagText(actual: taipei, disguise: newYork, at: crossDay) == "慢 13 小时", "December Taipei/New York lag")
let kolkata = TimeZone(identifier: "Asia/Kolkata")!
check(ChinaClock.lagText(actual: taipei, disguise: kolkata, at: crossDay) == "慢 2 小时 30 分", "half-hour lag behind")
check(ChinaClock.lagText(actual: kolkata, disguise: taipei, at: crossDay) == "快 2 小时 30 分", "half-hour lag ahead")
check(ChinaClock.lagText(actual: taipei, disguise: taipei, at: crossDay) == nil, "same zone has no lag")

// Day timeline. Taipei in early December: sunrise about 06:25, sunset about 17:05.
let taipeiTimeline = SolarDay.timeline(on: crossDay, timeZone: taipei, coordinate: taipeiPlace)
check(taipeiTimeline.segments.map(\.appearance) == [.dark, .light, .dark], "Taipei day should be night, day, night: \(taipeiTimeline.segments)")
check(taipeiTimeline.marks.map(\.appearance) == [.light, .dark], "Taipei marks should be sunrise then sunset")
if taipeiTimeline.marks.count == 2 {
    let rise = ChinaClock.calendar(taipei).dateComponents([.hour, .minute], from: taipeiTimeline.marks[0].date)
    let set = ChinaClock.calendar(taipei).dateComponents([.hour, .minute], from: taipeiTimeline.marks[1].date)
    let riseMinutes = (rise.hour ?? 0) * 60 + (rise.minute ?? 0)
    let setMinutes = (set.hour ?? 0) * 60 + (set.minute ?? 0)
    check((6 * 60 + 10...6 * 60 + 45).contains(riseMinutes), "Taipei December sunrise was \(rise)")
    check((16 * 60 + 50...17 * 60 + 20).contains(setMinutes), "Taipei December sunset was \(set)")
    let firstSwitch = SolarDay.nextTransition(after: taipeiTimeline.day.start, timeZone: taipei, coordinate: taipeiPlace)
    check(firstSwitch?.date == taipeiTimeline.marks[0].date, "timeline must use the same switch time the app acts on")
}
let covered = zip(taipeiTimeline.segments, taipeiTimeline.segments.dropFirst()).allSatisfy { $0.end == $1.start }
check(covered && taipeiTimeline.segments.first?.start == 0 && taipeiTimeline.segments.last?.end == 1, "segments must cover the whole day")
check(abs(taipeiTimeline.fraction(of: date(timeZone: taipei, 2026, 12, 3, 12)) - 0.5) < 0.0001, "noon is half the day")
let springForward = SolarDay.timeline(on: date(timeZone: newYork, 2026, 3, 8, 12), timeZone: newYork, coordinate: ZoneCoordinate(latitude: 40.71, longitude: -74.0))
check(abs(springForward.fraction(of: date(timeZone: newYork, 2026, 3, 8, 12)) - 11.0 / 23.0) < 0.0001, "noon on a 23-hour day is 11/23 of it")
let polarNight = SolarDay.timeline(on: date(timeZone: utc, 2026, 12, 21, 12), timeZone: TimeZone(identifier: "Arctic/Longyearbyen")!,
    coordinate: ZoneCoordinate(latitude: 78.22, longitude: 15.65))
check(polarNight.marks.isEmpty && polarNight.segments == [DayTimeline.Segment(start: 0, end: 1, appearance: .dark)], "polar night should be one dark span: \(polarNight)")

// Zone search accepts English places and Chinese names from the system.
let decemberGroups = ZoneCatalog.groups(at: crossDay)
let newYorkChoice = ZoneCatalog.choice(identifier: "America/New_York", at: crossDay)
check(newYorkChoice.offset == "UTC-5" && newYorkChoice.title == "New York (UTC-5)", "New York choice was \(newYorkChoice)")
check(ZoneCatalog.matches(newYorkChoice, query: "纽约"), "纽约 should find New York")
check(ZoneCatalog.matches(newYorkChoice, query: " york "), "york should find New York")
check(ZoneCatalog.matches(newYorkChoice, query: "北美东部"), "region name should find New York")
check(!ZoneCatalog.matches(newYorkChoice, query: "Shanghai"), "Shanghai must not match New York")
check(ZoneCatalog.matches(ZoneCatalog.choice(identifier: "Asia/Taipei", at: crossDay), query: "台北"), "台北 should find Taipei")
let found = ZoneCatalog.filter(decemberGroups, query: "纽约")
check(found.map(\.key) == ["America"] && found.first?.zones.map(\.identifier) == ["America/New_York"], "纽约 filter was \(found.map { ($0.key, $0.zones.map(\.identifier)) })")
check(ZoneCatalog.filter(decemberGroups, query: "") == decemberGroups, "an empty query keeps every zone")
check(ZoneCatalog.filter(decemberGroups, query: "qqqqzz").isEmpty, "a nonsense query finds nothing")

// Exemplar city names: Foundation gives Tokyo only as 日本时间 and Shanghai as 中国大陆时间.
check(ZoneCatalog.matches(ZoneCatalog.choice(identifier: "Asia/Tokyo", at: crossDay), query: "东京"), "东京 should find Tokyo")
check(ZoneCatalog.matches(ZoneCatalog.choice(identifier: "Europe/London", at: crossDay), query: "伦敦"), "伦敦 should find London")
let shanghaiFound = ZoneCatalog.filter(decemberGroups, query: "上海").flatMap(\.zones).map(\.identifier)
check(shanghaiFound == ["Asia/Shanghai"], "上海 should find Shanghai alone, not its aliases: \(shanghaiFound)")
check(ZoneCatalog.filter(decemberGroups, query: "未知").isEmpty, "the bare GMT zone has no city and must not match 未知地点")

// Solar events near the date line and after local midnight.
// Kiritimati (1.87N, 157.33W, UTC+14): solar noon about 12:30, an almost 12-hour day.
let kiritimatiPlace = ZoneCoordinate(latitude: 1.8667, longitude: -157.3333)
let kiritimatiNoon = date(timeZone: kiritimati, 2026, 6, 21, 12)
check(SolarDay.appearance(at: kiritimatiNoon, timeZone: kiritimati, coordinate: kiritimatiPlace) == .light, "Kiritimati noon must be light")
let kiritimatiDay = SolarDay.timeline(on: kiritimatiNoon, timeZone: kiritimati, coordinate: kiritimatiPlace)
check(kiritimatiDay.segments.map(\.appearance) == [.dark, .light, .dark], "Kiritimati day was \(kiritimatiDay.segments)")
if kiritimatiDay.marks.count == 2 {
    let rise = clockSeconds(kiritimatiDay.marks[0].date, timeZone: kiritimati) / 60
    let set = clockSeconds(kiritimatiDay.marks[1].date, timeZone: kiritimati) / 60
    check((6 * 60 + 10...6 * 60 + 45).contains(rise), "Kiritimati sunrise was \(rise / 60):\(rise % 60)")
    check((18 * 60 + 15...18 * 60 + 50).contains(set), "Kiritimati sunset was \(set / 60):\(set % 60)")
}
// Nome (64.5N, 165.4W, UTC-8 in summer): solar noon about 15:04 and a 21.5-hour day, so the
// sun of June 20 sets at about 01:48 on June 21.
let nome = TimeZone(identifier: "America/Nome")!
let nomePlace = ZoneCoordinate(latitude: 64.5011, longitude: -165.4064)
let nomeAfterMidnight = date(timeZone: nome, 2026, 6, 21, 0, 30)
check(SolarDay.appearance(at: nomeAfterMidnight, timeZone: nome, coordinate: nomePlace) == .light, "Nome 00:30 in June is before sunset")
let nomeSunset = SolarDay.nextTransition(after: nomeAfterMidnight, timeZone: nome, coordinate: nomePlace)
let nomeSunsetMinutes = nomeSunset.map { clockSeconds($0.date, timeZone: nome) / 60 } ?? -1
check(nomeSunset?.appearance == .dark && (80...135).contains(nomeSunsetMinutes), "Nome next change was \(String(describing: nomeSunset))")
let nomeDay = SolarDay.timeline(on: nomeAfterMidnight, timeZone: nome, coordinate: nomePlace)
check(nomeDay.segments.map(\.appearance) == [.light, .dark, .light], "Nome June day was \(nomeDay.segments)")

// Hour ticks follow the clock: March 8 has 23 hours in New York, November 1 has 25.
let tickFractions = { (timeline: DayTimeline) in Dictionary(uniqueKeysWithValues: timeline.ticks.map { ($0.hour, $0.fraction) }) }
let springTicks = tickFractions(springForward)
check(springTicks.keys.sorted() == [0, 6, 12, 18, 24], "tick hours were \(springTicks.keys.sorted())")
for (hour, expected) in [(0, 0.0), (6, 5.0 / 23), (12, 11.0 / 23), (18, 17.0 / 23), (24, 1.0)] {
    check(abs((springTicks[hour] ?? -1) - expected) < 0.0001, "spring-forward \(hour):00 was \(springTicks[hour] ?? -1), expected \(expected)")
}
let fallBack = SolarDay.timeline(on: date(timeZone: newYork, 2026, 11, 1, 12), timeZone: newYork, coordinate: ZoneCoordinate(latitude: 40.71, longitude: -74.0))
check(abs((tickFractions(fallBack)[12] ?? -1) - 13.0 / 25) < 0.0001, "fall-back noon tick was \(tickFractions(fallBack)[12] ?? -1)")
check(abs((tickFractions(taipeiTimeline)[18] ?? -1) - 0.75) < 0.0001, "an ordinary day keeps 18:00 at three quarters")
// Cuba starts daylight saving at 00:00 on the second Sunday of March, so 2026-03-08 begins at 01:00.
let havana = TimeZone(identifier: "America/Havana")!
let havanaDay = SolarDay.timeline(on: date(timeZone: havana, 2026, 3, 8, 12), timeZone: havana, coordinate: ZoneCoordinate(latitude: 23.13, longitude: -82.36))
check(havanaDay.ticks.first == DayTimeline.Tick(hour: 1, fraction: 0), "Havana's first tick should read 1:00 at the left edge: \(havanaDay.ticks)")

// Polar day and night start and end as announced changes. Around each boundary, every change
// seen 10 minutes later must be the change nextTransition reported. Coordinates are from zone.tab.
func checkAnnounced(_ zone: TimeZone, _ place: ZoneCoordinate, from start: Date, days: Int) {
    var moment = start
    var current = SolarDay.appearance(at: moment, timeZone: zone, coordinate: place)
    for _ in 0..<(days * 144) {
        let next = SolarDay.nextTransition(after: moment, timeZone: zone, coordinate: place)
        let later = moment.addingTimeInterval(600)
        let seen = SolarDay.appearance(at: later, timeZone: zone, coordinate: place)
        if seen != current && !(next.map { $0.date <= later && $0.appearance == seen } ?? false) {
            check(false, "\(zone.identifier): \(current) became \(seen) by \(later) without an announced change (next \(String(describing: next)))")
            return
        }
        moment = later
        current = seen
    }
}
let longyearbyen = TimeZone(identifier: "Arctic/Longyearbyen")!
let longyearbyenPlace = ZoneCoordinate(latitude: 78.0, longitude: 16.0)
let mcmurdo = TimeZone(identifier: "Antarctica/McMurdo")!
let mcmurdoPlace = ZoneCoordinate(latitude: -77.8333, longitude: 166.6)
checkAnnounced(longyearbyen, longyearbyenPlace, from: date(timeZone: longyearbyen, 2026, 4, 15, 0), days: 10)
checkAnnounced(longyearbyen, longyearbyenPlace, from: date(timeZone: longyearbyen, 2026, 8, 18, 0), days: 10)
checkAnnounced(mcmurdo, mcmurdoPlace, from: date(timeZone: mcmurdo, 2026, 2, 13, 0), days: 10)
checkAnnounced(mcmurdo, mcmurdoPlace, from: date(timeZone: mcmurdo, 2026, 10, 21, 0), days: 10)
// Almanac for Longyearbyen: midnight sun from April 20 to August 23, polar night until February 15.
// Days just inside those spans must be one colour all day.
for (month, day, expected) in [(4, 21, DayAppearance.light), (4, 22, .light), (8, 22, .light), (2, 14, .dark)] {
    let whole = SolarDay.timeline(on: date(timeZone: longyearbyen, 2026, month, day, 12), timeZone: longyearbyen, coordinate: longyearbyenPlace)
    check(whole.segments == [DayTimeline.Segment(start: 0, end: 1, appearance: expected)], "Longyearbyen \(month)/\(day) should be \(expected) all day: \(whole.segments)")
}

check(DaySchedule(lightMinutes: 7 * 60, darkMinutes: 7 * 60).normalized() == nil, "equal boundaries are rejected")
check(DaySchedule(lightMinutes: -1, darkMinutes: 19 * 60).normalized() == nil, "out of range boundaries are rejected")

if failures == 0 {
    print("ok")
    exit(0)
}
fputs("\(failures) failed\n", stderr)
exit(1)
}
