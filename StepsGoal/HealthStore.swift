import Foundation
import CoreMotion
import HealthKit

@MainActor
final class HealthStore: ObservableObject {
    @Published private(set) var summary: MonthSummary?
    @Published private(set) var dailySteps: [DailyStep] = []
    @Published private(set) var hourlySteps: [HourlyStep] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var isAuthorized = false

    private let healthStore = HKHealthStore()
    private let pedometer = CMPedometer()
    private let calendar = Calendar.current
    private let targetAverage = 10_000
    private var isPedometerRunning = false
    private var pedometerStartDate: Date?
    private var liveTodaySteps: Int?
    private var motionBaselineSteps: Int?
    private var healthKitTodaySteps: Int?
    private var activeMonth = Date()

    var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func requestAccessAndLoad(month: Date) async {
        guard isHealthDataAvailable else {
            errorMessage = "Health data is not available on this device."
            return
        }

        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else {
            errorMessage = "Step data is unavailable."
            return
        }

        do {
            try await healthStore.requestAuthorization(toShare: [], read: [stepType])
            isAuthorized = true
            startLivePedometerUpdates()
            await load(month: month)
        } catch {
            errorMessage = "Health access was not granted. You can enable it in Settings."
        }
    }

    func load(month: Date) async {
        activeMonth = month

        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount),
              let monthInterval = calendar.dateInterval(of: .month, for: month) else {
            errorMessage = "Could not determine the selected month."
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let now = Date()
        if calendar.isDate(month, equalTo: now, toGranularity: .month) {
            startLivePedometerUpdates()
        }
        let endDate = min(monthInterval.end, now)

        guard endDate > monthInterval.start else {
            summary = emptySummary(for: month, now: now)
            dailySteps = []
            hourlySteps = []
            return
        }

        do {
            let daysInMonth = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
            let daysRemaining = remainingDays(in: monthInterval, now: now)
            let isCurrentMonth = calendar.isDate(month, equalTo: now, toGranularity: .month)
            let daysCounted = isCurrentMonth
                ? max(daysInMonth - daysRemaining, 1)
                : daysInMonth
            var stepsByDay = try await dailyStepCounts(for: stepType, from: monthInterval.start, to: endDate)
            var total = try await totalSteps(for: stepType, from: monthInterval.start, to: endDate)

            if isCurrentMonth, endDate > calendar.startOfDay(for: now) {
                let startOfToday = calendar.startOfDay(for: now)
                hourlySteps = try await hourlyStepCounts(for: stepType, from: startOfToday, to: endDate)
                alignCurrentHourPoint(to: now)
            } else {
                hourlySteps = []
            }

            let todaySteps: Int
            if isCurrentMonth {
                let startOfToday = calendar.startOfDay(for: now)
                let statisticsToday = try await totalSteps(for: stepType, from: startOfToday, to: endDate)
                healthKitTodaySteps = Int(statisticsToday.rounded())
                motionBaselineSteps = liveTodaySteps
                todaySteps = healthKitTodaySteps ?? 0

                if let todayIndex = stepsByDay.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: now) }) {
                    stepsByDay[todayIndex] = DailyStep(date: startOfToday, steps: todaySteps)
                } else {
                    stepsByDay.append(DailyStep(date: startOfToday, steps: todaySteps))
                }
            } else {
                todaySteps = 0
            }

            dailySteps = stepsByDay

            summary = MonthSummary(
                month: month,
                totalSteps: Int(total.rounded()),
                daysInMonth: daysInMonth,
                daysCounted: daysCounted,
                daysRemaining: daysRemaining,
                todaySteps: todaySteps,
                isCurrentMonth: isCurrentMonth,
                targetAverage: targetAverage
            )
        } catch {
            if isAuthorized, let zeroSummary = emptySummary(for: month, now: now) {
                summary = zeroSummary
                dailySteps = []
                hourlySteps = []
                errorMessage = nil
            } else {
                errorMessage = "Could not read your step data. Please try again."
            }
        }
    }

    private func emptySummary(for month: Date, now: Date) -> MonthSummary? {
        guard let monthInterval = calendar.dateInterval(of: .month, for: month),
              let daysInMonth = calendar.range(of: .day, in: .month, for: month)?.count else {
            return nil
        }

        let isCurrentMonth = calendar.isDate(month, equalTo: now, toGranularity: .month)
        let daysRemaining = remainingDays(in: monthInterval, now: now)

        return MonthSummary(
            month: month,
            totalSteps: 0,
            daysInMonth: daysInMonth,
            daysCounted: isCurrentMonth ? max(daysInMonth - daysRemaining, 1) : daysInMonth,
            daysRemaining: daysRemaining,
            todaySteps: 0,
            isCurrentMonth: isCurrentMonth,
            targetAverage: targetAverage
        )
    }

    private func startLivePedometerUpdates() {
        guard CMPedometer.isStepCountingAvailable() else { return }

        let startOfToday = calendar.startOfDay(for: Date())
        if isPedometerRunning, pedometerStartDate == startOfToday {
            return
        }

        if isPedometerRunning {
            pedometer.stopUpdates()
        }

        isPedometerRunning = true
        pedometerStartDate = startOfToday
        liveTodaySteps = nil
        motionBaselineSteps = nil

        pedometer.startUpdates(from: startOfToday) { [weak self] data, error in
            guard error == nil, let data else { return }
            let steps = data.numberOfSteps.intValue

            Task { @MainActor [weak self] in
                self?.applyLiveTodaySteps(steps)
            }
        }
    }

    private func applyLiveTodaySteps(_ steps: Int) {
        liveTodaySteps = steps

        guard let currentSummary = summary, currentSummary.isCurrentMonth else { return }
        guard let healthKitTodaySteps else {
            motionBaselineSteps = steps
            return
        }

        guard let motionBaselineSteps else {
            self.motionBaselineSteps = steps
            return
        }

        let motionDelta = max(steps - motionBaselineSteps, 0)
        let provisionalTodaySteps = healthKitTodaySteps + motionDelta
        guard provisionalTodaySteps > currentSummary.todaySteps else { return }

        updateLiveHourlySteps(total: provisionalTodaySteps)

        let adjustedTotal = currentSummary.totalSteps - currentSummary.todaySteps + provisionalTodaySteps
        summary = MonthSummary(
            month: currentSummary.month,
            totalSteps: adjustedTotal,
            daysInMonth: currentSummary.daysInMonth,
            daysCounted: currentSummary.daysCounted,
            daysRemaining: currentSummary.daysRemaining,
            todaySteps: provisionalTodaySteps,
            isCurrentMonth: true,
            targetAverage: currentSummary.targetAverage
        )

        if let todayIndex = dailySteps.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: Date()) }) {
            dailySteps[todayIndex] = DailyStep(date: calendar.startOfDay(for: Date()), steps: provisionalTodaySteps)
        }
    }

    private func updateLiveHourlySteps(total: Int) {
        let now = Date()
        let currentHour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let stepsBeforeCurrentHour = hourlySteps
            .filter { $0.date < currentHour }
            .reduce(0) { $0 + $1.steps }
        let liveCurrentHourSteps = max(total - stepsBeforeCurrentHour, 0)

        if let currentHourIndex = hourlySteps.firstIndex(where: {
            calendar.isDate($0.date, equalTo: currentHour, toGranularity: .hour)
        }) {
            let existingSteps = hourlySteps[currentHourIndex].steps
            hourlySteps[currentHourIndex] = HourlyStep(
                date: now,
                steps: max(existingSteps, liveCurrentHourSteps)
            )
        } else {
            hourlySteps.append(HourlyStep(date: now, steps: liveCurrentHourSteps))
            hourlySteps.sort { $0.date < $1.date }
        }
    }

    private func alignCurrentHourPoint(to now: Date) {
        guard let currentHourIndex = hourlySteps.firstIndex(where: {
            calendar.isDate($0.date, equalTo: now, toGranularity: .hour)
        }) else { return }

        hourlySteps[currentHourIndex] = HourlyStep(
            date: now,
            steps: hourlySteps[currentHourIndex].steps
        )
    }

    private func remainingDays(in month: DateInterval, now: Date) -> Int {
        guard month.contains(now) else {
            return now < month.start ? (calendar.range(of: .day, in: .month, for: month.start)?.count ?? 0) : 0
        }

        let startOfToday = calendar.startOfDay(for: now)
        let elapsedDays = calendar.dateComponents([.day], from: month.start, to: startOfToday).day ?? 0
        let totalDays = calendar.range(of: .day, in: .month, for: month.start)?.count ?? 0
        return max(totalDays - elapsedDays - 1, 0)
    }

    private func dailyStepCounts(
        for stepType: HKQuantityType,
        from startDate: Date,
        to endDate: Date
    ) async throws -> [DailyStep] {
        try await withCheckedThrowingContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
            let query = HKStatisticsCollectionQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: calendar.startOfDay(for: startDate),
                intervalComponents: DateComponents(day: 1)
            )

            query.initialResultsHandler = { [calendar] _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                var results: [DailyStep] = []
                collection?.enumerateStatistics(from: startDate, to: endDate) { statistics, _ in
                    let day = calendar.startOfDay(for: statistics.startDate)
                    let steps = Int((statistics.sumQuantity()?.doubleValue(for: .count()) ?? 0).rounded())
                    results.append(DailyStep(date: day, steps: steps))
                }
                continuation.resume(returning: results)
            }

            healthStore.execute(query)
        }
    }

    private func hourlyStepCounts(
        for stepType: HKQuantityType,
        from startDate: Date,
        to endDate: Date
    ) async throws -> [HourlyStep] {
        try await withCheckedThrowingContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
            let query = HKStatisticsCollectionQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: startDate,
                intervalComponents: DateComponents(hour: 1)
            )

            query.initialResultsHandler = { [calendar] _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                var results: [HourlyStep] = []
                collection?.enumerateStatistics(from: startDate, to: endDate) { statistics, _ in
                    let hour = calendar.dateInterval(of: .hour, for: statistics.startDate)?.start ?? statistics.startDate
                    let steps = Int((statistics.sumQuantity()?.doubleValue(for: .count()) ?? 0).rounded())
                    results.append(HourlyStep(date: hour, steps: steps))
                }
                continuation.resume(returning: results)
            }

            healthStore.execute(query)
        }
    }

    private func totalSteps(
        for stepType: HKQuantityType,
        from startDate: Date,
        to endDate: Date
    ) async throws -> Double {
        try await withCheckedThrowingContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
            let query = HKStatisticsQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: statistics?.sumQuantity()?.doubleValue(for: .count()) ?? 0)
                }
            }

            healthStore.execute(query)
        }
    }

}
