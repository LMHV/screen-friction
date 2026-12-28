import SwiftUI

public struct MonthlyCalendarCard: View {
    public let calendarData: MonthlyCalendarData
    public let streak: StreakSummary
    public let canGoForward: Bool
    public let onPreviousMonth: () -> Void
    public let onNextMonth: () -> Void

    @State private var selectedDayKey: String?

    private static let weekdayLabels = ["L", "M", "X", "J", "V", "S", "D"]
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    private static let esARLocale = Locale(identifier: "es_AR")
    private static let monthTitleFormat = Date.FormatStyle(locale: esARLocale).month(.wide).year()
    private static let shortDayFormat = Date.FormatStyle(locale: esARLocale).day().month(.abbreviated)

    public init(
        calendarData: MonthlyCalendarData,
        streak: StreakSummary,
        canGoForward: Bool,
        onPreviousMonth: @escaping () -> Void,
        onNextMonth: @escaping () -> Void
    ) {
        self.calendarData = calendarData
        self.streak = streak
        self.canGoForward = canGoForward
        self.onPreviousMonth = onPreviousMonth
        self.onNextMonth = onNextMonth
    }

    private var selectedDay: MonthlyCalendarDay? {
        guard let selectedDayKey else { return nil }
        return calendarData.days.first(where: { $0.dayKey == selectedDayKey })
    }

    public var body: some View {
        ThresholdCardSurface {
            VStack(alignment: .leading, spacing: 16) {
                headerRow
                streakStrip
                weekdayRow
                calendarGrid

                if let day = selectedDay {
                    selectedDayBanner(day)
                }

                legendRow
            }
        }
        .onChange(of: calendarData.monthStart) { _, _ in
            selectedDayKey = nil
        }
    }

    private var headerRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("RACHAS Y CALENDARIO")
                    .font(ThresholdTheme.microLabelFont())
                    .tracking(1.4)
                    .foregroundStyle(ThresholdTheme.inkSecondary)

                Text(formattedMonthTitle(calendarData.monthStart))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ThresholdTheme.inkPrimary)
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Button(action: onPreviousMonth) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkPrimary)
                        .frame(width: 30, height: 30)
                        .background(
                            Circle()
                                .fill(ThresholdTheme.bgCardElevated)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mes anterior")

                Button(action: onNextMonth) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(canGoForward ? ThresholdTheme.inkPrimary : ThresholdTheme.inkMuted)
                        .frame(width: 30, height: 30)
                        .background(
                            Circle()
                                .fill(ThresholdTheme.bgCardElevated)
                        )
                }
                .disabled(!canGoForward)
                .buttonStyle(.plain)
                .accessibilityLabel("Mes siguiente")
            }
        }
    }

    private var streakStrip: some View {
        HStack(spacing: 10) {
            streakTile(
                icon: "flame.fill",
                value: formattedDays(streak.currentStreakDays),
                label: "Racha actual",
                tint: streak.currentStreakDays > 0 ? ThresholdTheme.accentSage : ThresholdTheme.inkMuted
            )
            streakTile(
                icon: "medal.fill",
                value: formattedDays(streak.bestStreakDays),
                label: "Mejor racha",
                tint: streak.bestStreakDays > 0 ? ThresholdTheme.accentOchre : ThresholdTheme.inkMuted
            )
        }
    }

    private func streakTile(
        icon: String,
        value: String,
        label: String,
        tint: Color
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(ThresholdTheme.inkPrimary)

                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(ThresholdTheme.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ThresholdTheme.bgCardElevated)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }

    private var weekdayRow: some View {
        LazyVGrid(columns: Self.columns, spacing: 6) {
            ForEach(Self.weekdayLabels, id: \.self) { label in
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ThresholdTheme.inkMuted)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private var calendarGrid: some View {
        LazyVGrid(columns: Self.columns, spacing: 6) {
            ForEach(0..<calendarData.leadingEmptySlots, id: \.self) { _ in
                Color.clear
                    .frame(height: 36)
            }

            ForEach(calendarData.days) { day in
                dayCell(day)
            }
        }
    }

    private func dayCell(_ day: MonthlyCalendarDay) -> some View {
        let isSelected = selectedDayKey == day.dayKey
        let isInteractive = day.status != .future

        return Button {
            guard isInteractive else { return }
            selectedDayKey = isSelected ? nil : day.dayKey
        } label: {
            VStack(spacing: 2) {
                Text("\(day.dayNumber)")
                    .font(.system(size: 13, weight: day.isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(dayTextColor(for: day))

                Circle()
                    .fill(day.isToday ? todayDotColor(for: day.status) : .clear)
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(dayFillColor(for: day.status))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        isSelected
                            ? ThresholdTheme.inkPrimary
                            : dayStrokeColor(for: day),
                        lineWidth: isSelected ? 1.8 : (day.isToday ? 1.4 : 1.0)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isInteractive)
        .accessibilityLabel(accessibilityLabel(for: day))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(isInteractive ? "Tocá para ver el detalle del día." : "")
    }

    private func selectedDayBanner(_ day: MonthlyCalendarDay) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(statusDotColor(for: day.status))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(formattedShortDay(day.date))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(ThresholdTheme.inkPrimary)

                Text(dayDetailText(for: day))
                    .font(.system(size: 12))
                    .foregroundStyle(ThresholdTheme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(ThresholdTheme.bgCardElevated)
        )
    }

    private var legendRow: some View {
        HStack(spacing: 14) {
            legendItem("Limpio", color: ThresholdTheme.accentSage)
            legendItem("En límite", color: ThresholdTheme.accentOchre)
            legendItem("Emergencia", color: ThresholdTheme.accentTerracotta)
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    private func legendItem(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(ThresholdTheme.inkSecondary)
                .lineLimit(1)
        }
    }

    // MARK: - Helpers

    private func dayFillColor(for status: CalendarDayStatus) -> Color {
        switch status {
        case .future:
            return .clear
        case .noData:
            return ThresholdTheme.bgCardElevated.opacity(0.55)
        case .clean:
            return ThresholdTheme.accentSage.opacity(0.24)
        case .balanced:
            return ThresholdTheme.accentOchre.opacity(0.22)
        case .exceeded:
            return ThresholdTheme.accentTerracotta.opacity(0.26)
        }
    }

    private func dayStrokeColor(for day: MonthlyCalendarDay) -> Color {
        if day.isToday {
            return todayDotColor(for: day.status).opacity(0.85)
        }
        switch day.status {
        case .future:
            return .clear
        case .noData:
            return ThresholdTheme.borderHairline
        case .clean:
            return ThresholdTheme.accentSage.opacity(0.45)
        case .balanced:
            return ThresholdTheme.accentOchre.opacity(0.42)
        case .exceeded:
            return ThresholdTheme.accentTerracotta.opacity(0.50)
        }
    }

    private func dayTextColor(for day: MonthlyCalendarDay) -> Color {
        switch day.status {
        case .future:
            return ThresholdTheme.inkMuted.opacity(0.42)
        case .noData:
            return ThresholdTheme.inkMuted
        case .clean, .balanced, .exceeded:
            return ThresholdTheme.inkPrimary
        }
    }

    private func statusDotColor(for status: CalendarDayStatus) -> Color {
        switch status {
        case .clean: return ThresholdTheme.accentSage
        case .balanced: return ThresholdTheme.accentOchre
        case .exceeded: return ThresholdTheme.accentTerracotta
        case .noData, .future: return ThresholdTheme.inkMuted
        }
    }

    private func todayDotColor(for status: CalendarDayStatus) -> Color {
        switch status {
        case .clean: return ThresholdTheme.accentSage
        case .balanced: return ThresholdTheme.accentOchre
        case .exceeded: return ThresholdTheme.accentTerracotta
        case .noData, .future: return ThresholdTheme.inkPrimary
        }
    }

    private func dayDetailText(for day: MonthlyCalendarDay) -> String {
        switch day.status {
        case .noData, .future:
            return "Sin registros previos en esta fecha."
        case .clean:
            if day.resisted == 0 && day.entered == 0 {
                return "Sin aperturas registradas · día limpio"
            }
            return "\(day.resisted) frenados · \(day.entered) ingresos · \(day.estimatedMinutesUsed) min"
        case .balanced:
            return "\(day.resisted) frenados · \(day.entered) ingresos · \(day.estimatedMinutesUsed) min (en límite)"
        case .exceeded:
            let emergLabel = day.emergencyCount == 1 ? "1 emergencia" : "\(day.emergencyCount) emergencias"
            return "\(day.resisted) frenados · \(day.entered) ingresos · \(emergLabel)"
        }
    }

    private func accessibilityLabel(for day: MonthlyCalendarDay) -> String {
        "\(formattedShortDay(day.date)): \(dayDetailText(for: day))"
    }

    private func formattedDays(_ count: Int) -> String {
        count == 1 ? "1 día" : "\(count) días"
    }

    private func formattedMonthTitle(_ date: Date) -> String {
        let raw = date.formatted(Self.monthTitleFormat)
        guard let first = raw.first else { return raw }
        return String(first).uppercased(with: Self.esARLocale) + raw.dropFirst()
    }

    private func formattedShortDay(_ date: Date) -> String {
        date.formatted(Self.shortDayFormat)
    }
}
