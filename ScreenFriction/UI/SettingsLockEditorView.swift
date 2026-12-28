import SwiftUI

enum SettingsLockFormatting {
    private static let weekdayShortNames: [Int: String] = [
        1: "Dom",
        2: "Lun",
        3: "Mar",
        4: "Mié",
        5: "Jue",
        6: "Vie",
        7: "Sáb",
    ]

    static func durationMinutes(_ minutes: Int) -> String {
        let clamped = max(1, minutes)
        let hours = clamped / 60
        let remMinutes = clamped % 60
        if hours == 0 {
            return "\(remMinutes) min"
        }
        if remMinutes == 0 {
            return "\(hours) h"
        }
        return "\(hours) h \(remMinutes) min"
    }

    static func countdown(_ interval: TimeInterval) -> String {
        let total = max(0, Int(ceil(interval)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours >= 24 {
            let days = hours / 24
            let remHours = hours % 24
            return "\(days)d \(remHours)h \(minutes)m"
        }
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func timeOfDay(_ date: Date, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        return String(format: "%02d:%02d", hour, minute)
    }

    static func nextWindow(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let time = timeOfDay(date, calendar: calendar)
        if calendar.isDate(date, inSameDayAs: now) {
            return "Hoy \(time)"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow)
        {
            return "Mañana \(time)"
        }
        let weekday = calendar.component(.weekday, from: date)
        let dayLabel = weekdayShortNames[weekday] ?? ""
        return "\(dayLabel) \(time)"
    }
}

public struct SettingsLockEditorView: View {
    private let onSave: (SettingsLockConfig) -> Bool

    @Environment(\.dismiss) private var dismiss

    @State private var isEnabled: Bool
    @State private var mode: SettingsLockMode
    @State private var weekdays: Set<Int>
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var cooldownDelayMinutes: Int
    @State private var unlockWindowMinutes: Int
    @State private var showImmediateLockAlert: Bool = false
    @State private var showLockedRejectionAlert: Bool = false

    private static let weekdayButtons: [(id: Int, label: String)] = [
        (2, "L"), (3, "M"), (4, "X"), (5, "J"), (6, "V"), (7, "S"), (1, "D"),
    ]

    private static let cooldownPresets: [(minutes: Int, label: String)] = [
        (15, "15 min"),
        (60, "1 h"),
        (360, "6 h"),
        (1440, "24 h"),
    ]

    public init(
        initialLock: SettingsLockConfig,
        onSave: @escaping (SettingsLockConfig) -> Bool
    ) {
        self.onSave = onSave
        let norm = initialLock.normalized()
        _isEnabled = State(initialValue: norm.isEnabled)
        _mode = State(initialValue: norm.mode)
        _weekdays = State(initialValue: norm.weekdays)
        _startDate = State(initialValue: ThresholdFormatting.minuteDate(norm.startMinuteOfDay))
        _endDate = State(initialValue: ThresholdFormatting.minuteDate(norm.endMinuteOfDay))
        _cooldownDelayMinutes = State(initialValue: norm.cooldownDelayMinutes)
        _unlockWindowMinutes = State(initialValue: norm.unlockWindowMinutes)
    }

    private var startMinute: Int {
        ThresholdFormatting.minuteOfDay(from: startDate)
    }

    private var endMinute: Int {
        ThresholdFormatting.minuteOfDay(from: endDate)
    }

    private var candidateLock: SettingsLockConfig {
        SettingsLockConfig(
            isEnabled: isEnabled,
            mode: mode,
            weekdays: weekdays,
            startMinuteOfDay: startMinute,
            endMinuteOfDay: endMinute,
            cooldownDelayMinutes: cooldownDelayMinutes,
            unlockWindowMinutes: unlockWindowMinutes,
            pendingUnlockAt: nil,
            unlockedUntil: nil
        ).normalized()
    }

    private var modeExplanation: String {
        switch mode {
        case .scheduledWindow:
            return "Solo podés modificar o borrar reglas existentes durante la ventana semanal elegida."
        case .cooldown:
            return "Para editar reglas existentes, pedís desbloqueo y esperás el tiempo configurado."
        case .windowOrCooldown:
            return "Editás libremente en tu ventana semanal, o mediante espera diferida fuera de ella."
        }
    }

    private var summaryText: String {
        guard isEnabled else {
            return "Con el bloqueo desactivado podés editar todas tus reglas en cualquier momento."
        }
        let lock = candidateLock
        var parts: [String] = []
        if lock.supportsScheduledWindow {
            let days = ThresholdFormatting.weekdaySummary(lock.weekdays)
            if lock.startMinuteOfDay == lock.endMinuteOfDay {
                parts.append("Ventana: \(days) (24 h)")
            } else {
                let span = "\(ThresholdFormatting.minuteOfDay(lock.startMinuteOfDay)) – \(ThresholdFormatting.minuteOfDay(lock.endMinuteOfDay))"
                let overnightSuffix = lock.isOvernight ? " (cruza medianoche)" : ""
                parts.append("Ventana: \(days) · \(span)\(overnightSuffix)")
            }
        }
        if lock.supportsCooldown {
            let delay = SettingsLockFormatting.durationMinutes(lock.cooldownDelayMinutes)
            parts.append("Espera: \(delay) (edición por \(lock.unlockWindowMinutes) min)")
        }
        return parts.joined(separator: "\n")
            + "\nMientras esté bloqueado igual podés agregar apps, grupos y horarios nuevos."
    }

    private var immediateLockAlertMessage: String {
        let now = Date()
        let lock = candidateLock
        let state = SettingsLockEngine.state(for: lock, at: now)
        let delayText = SettingsLockFormatting.durationMinutes(lock.cooldownDelayMinutes)

        if case let .locked(nextWindow, _) = state {
            switch lock.mode {
            case .scheduledWindow:
                if let nextWindow {
                    let when = SettingsLockFormatting.nextWindow(nextWindow, now: now)
                    return "No vas a poder editar ni borrar reglas existentes hasta \(when). Sí vas a poder agregar reglas nuevas."
                }
                return "Las reglas existentes quedarán bloqueadas hasta tu próxima ventana programada."
            case .cooldown:
                return "Las reglas existentes quedarán bloqueadas de inmediato. Para editarlas vas a tener que pedir desbloqueo y esperar \(delayText)."
            case .windowOrCooldown:
                if let nextWindow {
                    let when = SettingsLockFormatting.nextWindow(nextWindow, now: now)
                    return "Las reglas existentes quedarán bloqueadas hasta \(when), o tras pedir desbloqueo y esperar \(delayText)."
                }
                return "Las reglas existentes quedarán bloqueadas de inmediato hasta la próxima ventana o espera de \(delayText)."
            }
        }
        return "Las reglas existentes quedarán bloqueadas de inmediato."
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                ThresholdTheme.bgCanvas.ignoresSafeArea()

                Form {
                    Section {
                        Toggle("Activar bloqueo de configuración", isOn: $isEnabled)
                            .tint(ThresholdTheme.accentSage)
                    } header: {
                        Text("Modo estricto")
                    } footer: {
                        Text("Evita cambiar o relajar tus límites por impulso.")
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    if isEnabled {
                        Section {
                            Picker("Condición de edición", selection: $mode) {
                                ForEach(SettingsLockMode.allCases) { option in
                                    Text(option.label).tag(option)
                                }
                            }
                            .pickerStyle(.segmented)

                            Text(modeExplanation)
                                .font(.system(size: 12.5))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        } header: {
                            Text("Cuándo permitir cambios")
                        }
                        .listRowBackground(ThresholdTheme.bgCard)

                        if mode == .scheduledWindow || mode == .windowOrCooldown {
                            scheduledWindowSection
                        }

                        if mode == .cooldown || mode == .windowOrCooldown {
                            cooldownSection
                        }
                    }

                    Section {
                        Text(summaryText)
                            .font(.system(size: 13))
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    } header: {
                        Text("Resumen")
                    }
                    .listRowBackground(ThresholdTheme.bgCard)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Bloqueo de configuración")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        let lock = candidateLock
                        let previewState = SettingsLockEngine.state(for: lock, at: Date())
                        if lock.isEnabled, !previewState.isModificationAllowed {
                            showImmediateLockAlert = true
                        } else if onSave(lock) {
                            dismiss()
                        } else {
                            showLockedRejectionAlert = true
                        }
                    }
                    .foregroundStyle(ThresholdTheme.accentSage)
                }
            }
            .alert("¿Activar bloqueo ahora?", isPresented: $showImmediateLockAlert) {
                Button("Cancelar", role: .cancel) {}
                Button("Activar bloqueo") {
                    if onSave(candidateLock) {
                        dismiss()
                    } else {
                        showLockedRejectionAlert = true
                    }
                }
            } message: {
                Text(immediateLockAlertMessage)
            }
            .alert("Configuración bloqueada", isPresented: $showLockedRejectionAlert) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("El bloqueo se activó antes de guardar tus cambios.")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var scheduledWindowSection: some View {
        Section("Ventana semanal de edición") {
            HStack(spacing: 6) {
                ForEach(Self.weekdayButtons, id: \.id) { day in
                    let active = weekdays.contains(day.id)
                    Button {
                        if active {
                            if weekdays.count > 1 { weekdays.remove(day.id) }
                        } else {
                            weekdays.insert(day.id)
                        }
                    } label: {
                        Text(day.label)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(active ? ThresholdTheme.accentSageInk : ThresholdTheme.inkSecondary)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(active ? ThresholdTheme.accentSage : ThresholdTheme.bgCardElevated)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)

            DatePicker("Desde", selection: $startDate, displayedComponents: .hourAndMinute)
            DatePicker("Hasta", selection: $endDate, displayedComponents: .hourAndMinute)

            if startMinute > endMinute {
                HStack(spacing: 8) {
                    Image(systemName: "moon.stars")
                        .foregroundStyle(ThresholdTheme.accentOchre)
                    Text("Cruza medianoche (continúa hasta la mañana siguiente)")
                        .font(.system(size: 12.5))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
            } else if startMinute == endMinute {
                HStack(spacing: 8) {
                    Image(systemName: "sun.max")
                        .foregroundStyle(ThresholdTheme.accentSage)
                    Text("Ventana de 24 horas en los días seleccionados")
                        .font(.system(size: 12.5))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
            }
        }
        .listRowBackground(ThresholdTheme.bgCard)
    }

    private var cooldownSection: some View {
        Section("Espera diferida") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.cooldownPresets, id: \.minutes) { preset in
                        let selected = cooldownDelayMinutes == preset.minutes
                        Button {
                            cooldownDelayMinutes = preset.minutes
                        } label: {
                            Text(preset.label)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(selected ? ThresholdTheme.accentSageInk : ThresholdTheme.inkPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule()
                                        .fill(selected ? ThresholdTheme.accentSage : ThresholdTheme.bgCardElevated)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }

            Stepper {
                Text("Tiempo de espera: \(SettingsLockFormatting.durationMinutes(cooldownDelayMinutes))")
            } onIncrement: {
                let step = cooldownDelayMinutes < 60 ? 5 : (cooldownDelayMinutes < 360 ? 15 : 60)
                cooldownDelayMinutes = min(SettingsLockConfig.maxCooldownMinutes, cooldownDelayMinutes + step)
            } onDecrement: {
                let step = cooldownDelayMinutes <= 60 ? 5 : (cooldownDelayMinutes <= 360 ? 15 : 60)
                cooldownDelayMinutes = max(SettingsLockConfig.minCooldownMinutes, cooldownDelayMinutes - step)
            }

            Stepper(
                "Ventana al desbloquear: \(unlockWindowMinutes) min",
                value: $unlockWindowMinutes,
                in: SettingsLockConfig.minUnlockWindowMinutes...SettingsLockConfig.maxUnlockWindowMinutes,
                step: 5
            )
        }
        .listRowBackground(ThresholdTheme.bgCard)
    }
}
