import Charts
import SwiftUI

public struct MetricsView: View {
    public let router: FrictionRouter

    @State private var period: MetricsPeriod = .week
    @State private var windowOffset: Int = 0
    @State private var showResetConfirmAlert: Bool = false
    @State private var showResetBlockedAlert: Bool = false

    private struct ChartBarEntry: Identifiable {
        let id: String
        let date: Date
        let category: String
        let count: Int
    }

    public init(router: FrictionRouter = .shared) {
        self.router = router
    }

    private var anchorDate: Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        guard windowOffset < 0 else { return today }
        return cal.date(byAdding: .day, value: windowOffset * period.dayCount, to: today) ?? today
    }

    public var body: some View {
        let _ = router.metricsRevision
        let _ = router.configRevision
        let config = router.currentConfig()
        let summary = router.metricsSummary(period: period, anchorDate: anchorDate)

        NavigationStack {
            ZStack {
                ThresholdBackdrop()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        periodHeader(summary: summary)
                        summaryTicket(summary: summary)
                        dailyChartCard(summary: summary)
                        perAppSection(rows: summary.perAppBreakdown)
                    }
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Métricas")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if config.settingsLock.isEnabled {
                        TimelineView(.periodic(from: .now, by: 1.0)) { context in
                            let canReset = SettingsLockEngine.state(
                                for: config.settingsLock,
                                at: context.date
                            ).isModificationAllowed
                            resetToolbarButton(canReset: canReset)
                        }
                    } else {
                        resetToolbarButton(canReset: true)
                    }
                }
            }
            .onChange(of: period) { _, _ in
                windowOffset = 0
            }
            .alert("¿Restablecer datos?", isPresented: $showResetConfirmAlert) {
                Button("Cancelar", role: .cancel) {}
                Button("Borrar datos", role: .destructive) {
                    if !router.resetStoredActivityData() {
                        showResetBlockedAlert = true
                    }
                }
            } message: {
                Text("Se borrará todo el historial de métricas y se revocarán los pases activos. Tus apps, grupos, horarios y configuración quedan intactos.")
            }
            .alert("Configuración bloqueada", isPresented: $showResetBlockedAlert) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("El bloqueo se activó antes de restablecer los datos.")
            }
        }
    }

    private func resetToolbarButton(canReset: Bool) -> some View {
        Button {
            guard canReset else { return }
            showResetConfirmAlert = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: canReset ? "arrow.counterclockwise" : "lock.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                Text("Restablecer")
                    .font(.system(size: 13.5, weight: .medium))
            }
            .foregroundStyle(canReset ? ThresholdTheme.accentTerracotta : ThresholdTheme.inkMuted)
        }
        .disabled(!canReset)
    }

    private func periodHeader(summary: MetricsSummary) -> some View {
        VStack(spacing: 12) {
            Picker("Período", selection: $period) {
                ForEach(MetricsPeriod.allCases) { option in
                    Text("\(option.label) (\(option.dayCount)d)").tag(option)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Button {
                    windowOffset -= 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkPrimary)
                        .frame(width: 34, height: 34)
                        .background(
                            Circle()
                                .fill(ThresholdTheme.bgCard)
                        )
                }
                .buttonStyle(.plain)

                Spacer()

                Text(formattedRange(start: summary.startDate, end: summary.endDate))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(ThresholdTheme.inkSecondary)

                Spacer()

                Button {
                    if windowOffset < 0 {
                        windowOffset += 1
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(windowOffset < 0 ? ThresholdTheme.inkPrimary : ThresholdTheme.inkMuted)
                        .frame(width: 34, height: 34)
                        .background(
                            Circle()
                                .fill(ThresholdTheme.bgCard)
                        )
                }
                .disabled(windowOffset >= 0)
                .buttonStyle(.plain)
            }
        }
    }

    private func summaryTicket(summary: MetricsSummary) -> some View {
        TicketCard {
            VStack(spacing: 18) {
                HStack {
                    Text(period == .week ? "RESUMEN SEMANAL" : "RESUMEN MENSUAL")
                        .font(ThresholdTheme.microLabelFont())
                        .tracking(1.4)
                        .foregroundStyle(ThresholdTheme.accentSage)
                    Spacer()
                    if summary.emergencyCount > 0 {
                        ThresholdPill("\(summary.emergencyCount) emerg.", tint: ThresholdTheme.accentTerracotta)
                    }
                }

                HStack(spacing: 12) {
                    metricBox(
                        value: "\(summary.resistedCount)",
                        label: "Frenados",
                        tint: ThresholdTheme.accentSage
                    )
                    metricBox(
                        value: "\(summary.enteredCount)",
                        label: "Ingresos",
                        tint: ThresholdTheme.accentTerracotta
                    )
                }
            }
        } bottom: {
            HStack(spacing: 10) {
                let rateLabel = summary.resistanceRate.map { "\(Int(round($0 * 100)))%" } ?? "—"
                compactFooterStat(value: rateLabel, label: "Resistencia")
                compactFooterStat(
                    value: summary.activeDaysCount > 0
                        ? "\(summary.daysWithinLimits)/\(summary.activeDaysCount)"
                        : "—",
                    label: "Días en límite"
                )
                compactFooterStat(value: "\(summary.estimatedMinutesUsed) min", label: "Estimado")
            }
        }
    }

    private func metricBox(value: String, label: String, tint: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 38, weight: .regular, design: .serif))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(ThresholdTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ThresholdTheme.bgCardElevated)
        )
    }

    private func compactFooterStat(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(ThresholdTheme.inkPrimary)
            Text(label)
                .font(.system(size: 11))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(ThresholdTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func dailyChartCard(summary: MetricsSummary) -> some View {
        let entries: [ChartBarEntry] = summary.dailySeries.flatMap { point in
            [
                ChartBarEntry(id: "\(point.dayKey)-r", date: point.date, category: "Frenados", count: point.resisted),
                ChartBarEntry(id: "\(point.dayKey)-e", date: point.date, category: "Ingresos", count: point.entered),
            ]
        }

        return ThresholdCardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("ACTIVIDAD DIARIA")
                        .font(ThresholdTheme.microLabelFont())
                        .tracking(1.4)
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                    Spacer()
                    HStack(spacing: 12) {
                        legendDot("Frenados", color: ThresholdTheme.accentSage)
                        legendDot("Ingresos", color: ThresholdTheme.accentTerracotta)
                    }
                }

                if summary.resistedCount == 0 && summary.enteredCount == 0 {
                    Text("Todavía no hay actividad registrada en este período.")
                        .font(.system(size: 14))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: 140, alignment: .center)
                } else {
                    Chart(entries) { entry in
                        BarMark(
                            x: .value("Día", entry.date, unit: .day),
                            y: .value("Eventos", entry.count)
                        )
                        .foregroundStyle(by: .value("Tipo", entry.category))
                        .cornerRadius(3)
                    }
                    .chartForegroundStyleScale([
                        "Frenados": ThresholdTheme.accentSage,
                        "Ingresos": ThresholdTheme.accentTerracotta,
                    ])
                    .chartLegend(.hidden)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day, count: period == .week ? 1 : 5)) { value in
                            AxisValueLabel {
                                if let date = value.as(Date.self) {
                                    Text(shortAxisDate(date))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(ThresholdTheme.inkSecondary)
                                }
                            }
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(ThresholdTheme.borderHairline)
                            AxisValueLabel()
                                .font(.system(size: 10.5))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        }
                    }
                    .frame(height: 180)
                }
            }
        }
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(ThresholdTheme.inkSecondary)
        }
    }

    private func perAppSection(rows: [AppMetricRow]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader("Por aplicación")

            if rows.isEmpty {
                ThresholdCardSurface {
                    Text("Cuando uses tus apps protegidas vas a ver acá el desglose por app.")
                        .font(.system(size: 14))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(rows) { row in
                        ThresholdCardSurface {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(row.appName)
                                        .font(.system(size: 15.5, weight: .semibold))
                                        .foregroundStyle(ThresholdTheme.inkPrimary)

                                    Text("\(row.resisted) frenados · \(row.entered) ingresos · \(row.estimatedMinutesUsed) min")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(ThresholdTheme.inkSecondary)
                                }

                                Spacer()

                                let pct = row.resistanceRate.map { "\(Int(round($0 * 100)))%" } ?? "—"
                                ThresholdPill(pct, tint: ThresholdTheme.accentSage)
                            }
                        }
                    }
                }
            }
        }
    }

    private func formattedRange(start: Date, end: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_AR")
        formatter.dateFormat = "d MMM"
        return "\(formatter.string(from: start)) – \(formatter.string(from: end))"
    }

    private func shortAxisDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_AR")
        formatter.dateFormat = period == .week ? "EE" : "d/M"
        return formatter.string(from: date)
    }
}
