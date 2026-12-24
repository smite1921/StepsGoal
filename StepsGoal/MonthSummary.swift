import Foundation

struct DailyStep: Identifiable {
    let date: Date
    let steps: Int

    var id: Date { date }
}

struct HourlyStep: Identifiable {
    let date: Date
    let steps: Int

    var id: Date { date }
}

struct MonthSummary {
    let month: Date
    let totalSteps: Int
    let daysInMonth: Int
    let daysCounted: Int
    let daysRemaining: Int
    let todaySteps: Int
    let isCurrentMonth: Bool
    let targetAverage: Int

    var currentAverage: Int {
        return Int((Double(totalSteps) / Double(max(daysCounted, 1))).rounded())
    }

    var targetTotal: Int {
        targetAverage * daysInMonth
    }

    var stepsRemaining: Int {
        max(targetTotal - totalSteps, 0)
    }

    /// The evenly distributed daily pace needed from today through month end.
    var balancedPaceFromToday: Int? {
        guard isCurrentMonth else { return nil }
        let daysIncludingToday = daysRemaining + 1
        let stepsBeforeToday = max(totalSteps - todaySteps, 0)
        let remainingDeficit = max(targetTotal - stepsBeforeToday, 0)
        return Int((Double(remainingDeficit) / Double(daysIncludingToday)).rounded(.up))
    }

    /// Additional steps needed before today ends when using the balanced pace.
    var stepsNeededToday: Int? {
        guard let balancedPaceFromToday else { return nil }
        return max(balancedPaceFromToday - todaySteps, 0)
    }

    var requiredDailyAverage: Int? {
        guard daysRemaining > 0 else { return nil }
        return Int((Double(stepsRemaining) / Double(daysRemaining)).rounded(.up))
    }

    var projectedTotal: Int {
        guard daysRemaining > 0, let requiredDailyAverage else { return totalSteps }
        return totalSteps + (requiredDailyAverage * daysRemaining)
    }

    var isOnTrack: Bool {
        requiredDailyAverage == nil || (requiredDailyAverage ?? 0) <= targetAverage
    }
}
