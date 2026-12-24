import SwiftUI
import Charts

struct ContentView: View {
    @EnvironmentObject private var healthStore: HealthStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedMonth = Date()
    @State private var selectedChartDay: Date?
    @State private var selectedHourlyPoint: Date?
    @State private var needsForegroundSync = false

    private let pageBackground = Color(red: 0.96, green: 0.96, blue: 0.98)
    private let cardBackground = Color.white
    private let accentGreen = Color(red: 0.15, green: 0.75, blue: 0.36)

    private var isCurrentMonth: Bool {
        Calendar.current.isDate(selectedMonth, equalTo: Date(), toGranularity: .month)
    }

    private var authorizedEmptySummary: MonthSummary? {
        guard healthStore.isAuthorized,
              let monthInterval = Calendar.current.dateInterval(of: .month, for: selectedMonth),
              let daysInMonth = Calendar.current.range(of: .day, in: .month, for: selectedMonth)?.count else {
            return nil
        }

        let calendar = Calendar.current
        let now = Date()
        let isSelectedCurrentMonth = calendar.isDate(selectedMonth, equalTo: now, toGranularity: .month)
        let daysRemaining: Int

        if isSelectedCurrentMonth {
            daysRemaining = max(daysInMonth - calendar.component(.day, from: now), 0)
        } else {
            daysRemaining = now < monthInterval.start ? daysInMonth : 0
        }

        return MonthSummary(
            month: selectedMonth,
            totalSteps: 0,
            daysInMonth: daysInMonth,
            daysCounted: isSelectedCurrentMonth ? max(daysInMonth - daysRemaining, 1) : daysInMonth,
            daysRemaining: daysRemaining,
            todaySteps: 0,
            isCurrentMonth: isSelectedCurrentMonth,
            targetAverage: 10_000
        )
    }

    private var recentWeekDays: [DailyStep] {
        let calendar = Calendar.current
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else {
            return []
        }

        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: weekStart) else {
                return nil
            }

            let recordedSteps = healthStore.dailySteps.first {
                calendar.isDate($0.date, inSameDayAs: date)
            }?.steps ?? 0

            return DailyStep(date: date, steps: recordedSteps)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    monthPage
                        .id(selectedMonth)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.2), value: selectedMonth)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 50)
                    .onEnded { value in
                        let horizontalDistance = value.translation.width
                        let verticalDistance = value.translation.height

                        guard abs(horizontalDistance) > abs(verticalDistance),
                              abs(horizontalDistance) > 50 else { return }

                        changeMonth(by: horizontalDistance < 0 ? 1 : -1)
                    }
            )
            .refreshable {
                await healthStore.load(month: selectedMonth)
                // Keep the refresh indicator visible long enough to communicate
                // that the data was refreshed, even when HealthKit responds quickly.
                try? await Task.sleep(for: .seconds(1))
            }
            .background(pageBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .environment(\.colorScheme, .light)
            .task(id: selectedMonth) {
                await healthStore.requestAccessAndLoad(month: selectedMonth)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    needsForegroundSync = true
                } else if phase == .active, needsForegroundSync {
                    needsForegroundSync = false
                    Task { await healthStore.load(month: selectedMonth) }
                }
            }
        }
    }

    private var monthPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            monthNavigator

            if let summary = healthStore.summary ?? authorizedEmptySummary {
                if summary.isCurrentMonth {
                    todayCard(summary: summary)
                    weeklyActivityCard(summary: summary)
                    hourlyActivityCard(summary: summary)
                }

                monthGoalCard(summary: summary)
                dailyActivityCard(summary: summary)
            } else {
                welcomeCard
            }

            if let errorMessage = healthStore.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if healthStore.isLoading {
                ProgressView("Updating step data…")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text((isCurrentMonth ? Date() : selectedMonth), format: .dateTime.weekday(.wide).month(.abbreviated).day())
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .textCase(.uppercase)
                    .tracking(1.2)
                    .foregroundStyle(.secondary)

                Text("PaceStep")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
            }

            Spacer()

            HStack {
#if DEBUG
                Text("DEBUG")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.orange.opacity(0.14), in: Capsule())
#endif
            }
        }
    }

    private var monthNavigator: some View {
        HStack(spacing: 12) {
            Button {
                changeMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.bold())
                    .frame(width: 28, height: 28)
            }

            Text(selectedMonth, format: .dateTime.month(.wide).year())
                .font(.subheadline.weight(.semibold))

            Button {
                changeMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .frame(width: 28, height: 28)
            }
            .disabled(isCurrentMonth)

            Spacer()
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }

    private func todayCard(summary: MonthSummary) -> some View {
        let dailyGoal = summary.targetAverage
        let balancedPace = summary.balancedPaceFromToday ?? summary.targetAverage
        let goalProgress = dailyGoal > 0 ? min(Double(summary.todaySteps) / Double(dailyGoal), 1) : 0
        let goalRemaining = max(dailyGoal - summary.todaySteps, 0)
        let monthlyPaceRemaining = summary.stepsNeededToday ?? max(balancedPace - summary.todaySteps, 0)

        return VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label("Steps today", systemImage: "figure.walk")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .foregroundStyle(.secondary)

                Spacer()

                Label("Live", systemImage: "circle.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accentGreen)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(accentGreen.opacity(0.12), in: Capsule())
            }

            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(goalRemaining.formatted())
                    .font(.system(size: 43, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                Text("remaining")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Text("to reach today’s \(dailyGoal.formatted()) goal")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ProgressView(value: goalProgress)
                .tint(goalProgress >= 1 ? accentGreen : Color.blue)
                .scaleEffect(x: 1, y: 1.7, anchor: .center)
                .padding(.vertical, 3)

            HStack {
                Text("\(summary.todaySteps.formatted()) walked")
                Spacer()
                Text("\(dailyGoal.formatted()) goal")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Divider()

            HStack {
                Text("Monthly pace")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(balancedPace.formatted()) today")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 9) {
                Image(systemName: monthlyPaceRemaining == 0 ? "checkmark.circle.fill" : "heart.circle.fill")
                    .font(.title3)
                    .foregroundStyle(monthlyPaceRemaining == 0 ? accentGreen : .blue)

                Text(monthlyPaceRemaining == 0
                     ? "On pace. Keep moving when it feels good."
                     : "\(monthlyPaceRemaining.formatted()) more steps today keeps the month on pace.")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .padding(18)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 23))
    }

    private func weeklyActivityCard(summary: MonthSummary) -> some View {
        let onPaceDays = recentWeekDays.filter { $0.steps >= summary.targetAverage }.count

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Weekly activity")
                    .font(.headline)
                Spacer()
                Text("\(onPaceDays) of \(recentWeekDays.count) days")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentGreen)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(accentGreen.opacity(0.11), in: Capsule())
            }

            HStack(spacing: 8) {
                ForEach(recentWeekDays) { day in
                    let isToday = Calendar.current.isDateInToday(day.date)
                    let isFuture = day.date > Calendar.current.startOfDay(for: Date())
                    let reachedGoal = day.steps >= summary.targetAverage

                    VStack(spacing: 7) {
                        Text(day.date, format: .dateTime.weekday(.narrow))
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        ZStack {
                            Circle()
                                .fill(reachedGoal ? accentGreen : Color.clear)
                                .overlay {
                                    Circle()
                                        .stroke(
                                            reachedGoal ? accentGreen : Color.gray.opacity(0.25),
                                            style: StrokeStyle(
                                                lineWidth: 1.5,
                                                dash: isFuture ? [2, 3] : []
                                            )
                                        )
                                }

                            if reachedGoal {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                            } else if isToday {
                                Circle()
                                    .fill(accentGreen)
                                    .frame(width: 8, height: 8)
                            } else if !isFuture {
                                Circle()
                                    .fill(Color.gray.opacity(0.35))
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .frame(width: 29, height: 29)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(18)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 23))
    }

    private func monthGoalCard(summary: MonthSummary) -> some View {
        let progress = min(Double(summary.totalSteps) / Double(max(summary.targetTotal, 1)), 1)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("\(selectedMonth.formatted(.dateTime.month(.wide)).uppercased()) GOAL")
                    .font(.caption.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentGreen)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(accentGreen.opacity(0.11), in: Capsule())
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(summary.totalSteps.formatted())
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("/ \(summary.targetTotal.formatted()) steps")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(summary.daysCounted) days counted this month")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                RingProgress(progress: progress, color: accentGreen)
            }

            HStack {
                Text("Average so far")
                Spacer()
                Text("\(summary.currentAverage.formatted()) / day")
                    .fontWeight(.semibold)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 23))
    }

    private func hourlyActivityCard(summary: MonthSummary) -> some View {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? Date()
        let selectedHour = selectedHourlyPoint.flatMap { selectedDate in
            healthStore.hourlySteps.first { hour in
                calendar.isDate(hour.date, equalTo: selectedDate, toGranularity: .hour)
            }
        }
        let highestHourlyCount = max(1, healthStore.hourlySteps.map { $0.steps }.max() ?? 0)
        let chartUpperBound = max(Double(highestHourlyCount) * 1.2, 1)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Hourly activity")
                    .font(.headline)
                Spacer()
                Text("\(summary.todaySteps.formatted()) today")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentGreen)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(accentGreen.opacity(0.11), in: Capsule())
            }

            Chart {
                ForEach(healthStore.hourlySteps) { hour in
                    AreaMark(
                        x: .value("Hour", hour.date),
                        y: .value("Steps", hour.steps)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [accentGreen.opacity(0.28), accentGreen.opacity(0.03)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Hour", hour.date),
                        y: .value("Steps", hour.steps)
                    )
                    .foregroundStyle(accentGreen)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.catmullRom)
                }

                RuleMark(x: .value("Now", Date()))
                    .foregroundStyle(Color.gray.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))

                if let selectedHourlyPoint {
                    RuleMark(x: .value("Selected hour", selectedHourlyPoint))
                        .foregroundStyle(Color.black.opacity(0.22))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.gray.opacity(0.15))
                    AxisValueLabel()
                        .font(.caption2)
                }
            }
            .chartXAxis {
                AxisMarks()
            }
            .chartXScale(domain: todayStart...tomorrow)
            .chartYScale(domain: 0...chartUpperBound)
            .chartXSelection(value: $selectedHourlyPoint)
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    if let plotFrameAnchor = proxy.plotFrame {
                        let plotFrame = geometry[plotFrameAnchor]
                        if let selectedHourlyPoint,
                           let selectedHour,
                           let xPosition = proxy.position(forX: selectedHourlyPoint) {
                            let tooltipWidth: CGFloat = 126
                            let tooltipX = min(
                                max(plotFrame.minX + xPosition, plotFrame.minX + tooltipWidth / 2),
                                plotFrame.maxX - tooltipWidth / 2
                            )

                            VStack(spacing: 2) {
                                Text(selectedHour.date, format: .dateTime.hour().minute())
                                    .font(.caption2.weight(.semibold))
                                Text("\(selectedHour.steps.formatted()) steps")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(.white)
                            .frame(width: tooltipWidth)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.84), in: RoundedRectangle(cornerRadius: 8))
                            .position(x: tooltipX, y: plotFrame.minY + 25)
                            .allowsHitTesting(false)
                        }
                    }
                }
            }
            .frame(height: 165)
        }
        .padding(18)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 23))
    }

    private func dailyActivityCard(summary: MonthSummary) -> some View {
        let selectedDay = selectedChartDay.flatMap { selectedDate in
            healthStore.dailySteps.first { day in
                Calendar.current.isDate(day.date, inSameDayAs: selectedDate)
            }
        }
        let monthInterval = Calendar.current.dateInterval(of: .month, for: summary.month)
        let monthDomain = (monthInterval?.start ?? summary.month)...(monthInterval?.end ?? summary.month)
        let highestStepCount = max(
            summary.targetAverage,
            healthStore.dailySteps.map { $0.steps }.max() ?? 0
        )
        let chartUpperBound = max(Double(highestStepCount) * 1.15, 1)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Daily activity")
                    .font(.headline)
                Spacer()
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(accentGreen)
                            .frame(width: 7, height: 7)
                        Text("Hit")
                    }

                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.gray.opacity(0.55))
                            .frame(width: 7, height: 7)
                        Text("Below")
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            }

            Chart {
                ForEach(healthStore.dailySteps) { day in
                    BarMark(
                        x: .value("Day", day.date, unit: .day),
                        y: .value("Steps", day.steps)
                    )
                    .foregroundStyle(day.steps >= summary.targetAverage ? accentGreen : Color.gray.opacity(0.48))
                    .cornerRadius(4)
                }

                RuleMark(y: .value("10K goal", summary.targetAverage))
                    .foregroundStyle(Color.gray.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.gray.opacity(0.15))
                    AxisValueLabel()
                        .font(.caption2)
                }
            }
            .chartXAxis {
                AxisMarks()
            }
            .chartXScale(domain: monthDomain)
            .chartYScale(domain: 0...chartUpperBound)
            .chartXSelection(value: $selectedChartDay)
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    if let selectedChartDay,
                       let selectedDay,
                       let xPosition = proxy.position(forX: selectedChartDay) {
                        let plotFrame = geometry[proxy.plotAreaFrame]
                        let tooltipWidth: CGFloat = 118
                        let tooltipX = min(
                            max(plotFrame.minX + xPosition, plotFrame.minX + tooltipWidth / 2),
                            plotFrame.maxX - tooltipWidth / 2
                        )

                        Rectangle()
                            .fill(Color.black.opacity(0.22))
                            .frame(width: 1, height: plotFrame.height)
                            .position(x: plotFrame.minX + xPosition, y: plotFrame.midY)

                        VStack(spacing: 2) {
                            Text(selectedDay.date, format: .dateTime.month(.abbreviated).day())
                                .font(.caption2.weight(.semibold))
                            Text("\(selectedDay.steps.formatted()) steps")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .frame(width: tooltipWidth)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.84), in: RoundedRectangle(cornerRadius: 8))
                        .position(x: tooltipX, y: plotFrame.minY + 25)
                        .allowsHitTesting(false)
                    }
                }
            }
            .frame(height: 190)
        }
        .padding(18)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 23))
    }

    private var welcomeCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "figure.walk.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(accentGreen)

            Text("Track your 10K month")
                .font(.title2.bold())

            Text("Connect Apple Health to see your pace, daily activity, and monthly goal progress.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Connect Apple Health") {
                Task { await healthStore.requestAccessAndLoad(month: selectedMonth) }
            }
            .buttonStyle(.borderedProminent)
            .tint(accentGreen)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 23))
    }

    private func changeMonth(by value: Int) {
        guard !(value > 0 && isCurrentMonth) else { return }
        guard let month = Calendar.current.date(byAdding: .month, value: value, to: selectedMonth) else { return }
        selectedMonth = month
        Task { await healthStore.load(month: month) }
    }

}

private struct RingProgress: View {
    let progress: Double
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.gray.opacity(0.18), lineWidth: 6)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 55, height: 55)
    }
}
