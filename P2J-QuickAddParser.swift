import Foundation

struct ParsedQuickAdd: Identifiable {
    let id = UUID()
    let rawInput: String
    let title: String
    let itemType: ItemType
    let date: Date?
    let time: DateComponents?
    let recurringDays: [Int]  // 1=Sun…7=Sat; empty = not recurring

    enum ItemType { case task, event }
}

extension ParsedQuickAdd {
    var dateTimeDescription: String? {
        var parts: [String] = []

        if let date {
            let cal = Calendar.current
            let today = cal.startOfDay(for: Date())
            let target = cal.startOfDay(for: date)
            let diff = cal.dateComponents([.day], from: today, to: target).day ?? 0

            switch diff {
            case 0: parts.append(String(localized: "quickadd.today"))
            case 1: parts.append(String(localized: "quickadd.tomorrow"))
            case 2: parts.append(String(localized: "quickadd.day_after_tomorrow"))
            default:
                let formatter = DateFormatter()
                formatter.locale = Locale.current
                formatter.dateStyle = .medium
                formatter.timeStyle = .none
                parts.append(formatter.string(from: date))
            }
        }

        if let time {
            let hour = time.hour ?? 0
            let minute = time.minute ?? 0
            let period = hour < 12 ? String(localized: "quickadd.am") : String(localized: "quickadd.pm")
            let displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour)
            switch AppLocale.current {
            case .english:
                // "10 AM" / "2:30 PM"
                if minute == 0 {
                    parts.append("\(displayHour) \(period)")
                } else {
                    parts.append(String(format: "%d:%02d \(period)", displayHour, minute))
                }
            case .japanese:
                // "午前10時" / "午後2時30分"
                if minute == 0 {
                    parts.append("\(period)\(displayHour)時")
                } else {
                    parts.append("\(period)\(displayHour)時\(minute)分")
                }
            case .korean:
                // "오전 10시" / "오후 2시 30분"
                if minute == 0 {
                    parts.append("\(period) \(displayHour)시")
                } else {
                    parts.append("\(period) \(displayHour)시 \(minute)분")
                }
            }
        }

        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

struct QuickAddParser {
    static func parse(_ input: String) -> ParsedQuickAdd {
        let remaining = input.trimmingCharacters(in: .whitespaces)

        // Recurring pattern takes priority — "매주 월/수" → routine task, no date binding
        let (recurringDays, afterRecurring) = extractRecurringDays(from: remaining)
        if !recurringDays.isEmpty {
            let title = afterRecurring.trimmingCharacters(in: .whitespaces)
            let finalTitle = title.isEmpty ? input.trimmingCharacters(in: .whitespaces) : title
            return ParsedQuickAdd(
                rawInput: input,
                title: finalTitle,
                itemType: .task,
                date: nil,
                time: nil,
                recurringDays: recurringDays
            )
        }

        // NSDataDetector handles all date/time expressions
        let (detectedDate, hasTime, strippedText) = detectDateTime(from: remaining)

        let title = strippedText.trimmingCharacters(in: .whitespaces)
        let finalTitle = title.isEmpty ? input.trimmingCharacters(in: .whitespaces) : title

        let cal = Calendar.current
        let date: Date? = detectedDate.map { cal.startOfDay(for: $0) }
        let time: DateComponents? = detectedDate.flatMap { d -> DateComponents? in
            guard hasTime else { return nil }
            let comps = cal.dateComponents([.hour, .minute], from: d)
            return DateComponents(hour: comps.hour, minute: comps.minute)
        }

        return ParsedQuickAdd(
            rawInput: input,
            title: finalTitle,
            itemType: .task,
            date: date,
            time: time,
            recurringDays: []
        )
    }

    // MARK: - Recurring Days Extraction

    // Parses locale-specific "every Mon/Wed" / "매주 월/수" / "毎週月曜日" patterns.
    // Weekday indices follow Calendar.weekday: 1=Sun, 2=Mon…7=Sat.
    // Returns ([], original) when no recurring trigger token is found.
    private static func extractRecurringDays(from text: String) -> ([Int], String) {
        let kw = AppLocale.current.recurringKeywords
        // English uses case-insensitive matching; CJK scripts use exact match.
        let isEnglish = AppLocale.current == .english
        let compareOptions: String.CompareOptions = isEnglish ? [.caseInsensitive] : []

        guard let triggerRange = text.range(of: kw.weekly, options: compareOptions) else {
            return ([], text)
        }

        let before = String(text[..<triggerRange.lowerBound]).trimmingCharacters(in: .whitespaces)
        let afterTrigger = String(text[triggerRange.upperBound...]).trimmingCharacters(in: .whitespaces)
        // Normalised comparison string (lowercase for EN, unchanged for KO/JA)
        let afterCompare = isEnglish ? afterTrigger.lowercased() : afterTrigger

        // Compound keywords (weekday / weekend)
        if afterCompare.hasPrefix(kw.weekday) {
            let rest = String(afterTrigger.dropFirst(kw.weekday.count)).trimmingCharacters(in: .whitespaces)
            let title = [before, rest].filter { !$0.isEmpty }.joined(separator: " ")
            return ([2, 3, 4, 5, 6], title)
        }
        if afterCompare.hasPrefix(kw.weekend) {
            let rest = String(afterTrigger.dropFirst(kw.weekend.count)).trimmingCharacters(in: .whitespaces)
            let title = [before, rest].filter { !$0.isEmpty }.joined(separator: " ")
            return ([1, 7], title)
        }

        // Individual day tokens (dayMap is ordered longest-first to avoid short-prefix collisions)
        var days: [Int] = []
        var origIdx   = afterTrigger.startIndex
        var cmpIdx    = afterCompare.startIndex

        while cmpIdx < afterCompare.endIndex {
            // Skip separators (/, space, tab)
            while cmpIdx < afterCompare.endIndex,
                  afterCompare[cmpIdx] == "/" || afterCompare[cmpIdx] == " " || afterCompare[cmpIdx] == "\t" {
                cmpIdx   = afterCompare.index(after: cmpIdx)
                origIdx  = afterTrigger.index(after: origIdx)
            }
            var matched = false
            for (word, weekday) in kw.dayMap {
                if afterCompare[cmpIdx...].hasPrefix(word) {
                    if !days.contains(weekday) { days.append(weekday) }
                    let offset = word.count
                    cmpIdx  = afterCompare.index(cmpIdx,  offsetBy: offset, limitedBy: afterCompare.endIndex)  ?? afterCompare.endIndex
                    origIdx = afterTrigger.index(origIdx, offsetBy: offset, limitedBy: afterTrigger.endIndex) ?? afterTrigger.endIndex
                    matched = true
                    break
                }
            }
            if !matched { break }
        }

        guard !days.isEmpty else { return ([], text) }

        let rest = String(afterTrigger[origIdx...]).trimmingCharacters(in: .whitespaces)
        let title = [before, rest].filter { !$0.isEmpty }.joined(separator: " ")
        return (days, title)
    }

    // MARK: - Date/Time Detection via NSDataDetector

    private static func detectDateTime(from text: String) -> (date: Date?, hasTime: Bool, remaining: String) {
        // Pass 1: relative time — "45분 뒤" / "2 hours from now" / "3時間後" (locale-aware pattern)
        let currentLocale = AppLocale.current
        let relativePattern = currentLocale.relativeTimePattern
        if let range = text.range(of: relativePattern, options: .regularExpression),
           let numRange = text[range].range(of: "[0-9]+", options: .regularExpression),
           let n = Int(text[range][numRange]) {
            let isHours = currentLocale.relativeTimeIsHours(String(text[range]))
            let interval = TimeInterval(n) * (isHours ? 3600 : 60)
            var remaining = text
            remaining.removeSubrange(range)
            remaining = remaining.trimmingCharacters(in: .whitespaces)
            return (Date.now.addingTimeInterval(interval), true, remaining)
        }

        // Pass 2: absolute date/time via NSDataDetector
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else {
            return (nil, false, text)
        }
        let nsRange = NSRange(text.startIndex..., in: text)
        guard let match = detector.firstMatch(in: text, options: [], range: nsRange),
              let matchRange = Range(match.range, in: text),
              let detectedDate = match.date else {
            return (nil, false, text)
        }

        // Midnight result means the expression was date-only (no specific time)
        let comps = Calendar.current.dateComponents([.hour, .minute], from: detectedDate)
        let hasTime = (comps.hour ?? 0) != 0 || (comps.minute ?? 0) != 0

        var remaining = text
        remaining.removeSubrange(matchRange)
        remaining = remaining.trimmingCharacters(in: .whitespaces)

        return (detectedDate, hasTime, remaining)
    }

}
