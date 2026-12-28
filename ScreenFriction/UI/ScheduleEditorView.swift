import SwiftUI

public struct ScheduleEditorView: View {
    private let existingSchedule: ProtectedSchedule?
    private let apps: [AppRule]
    private let groups: [AppGroup]
    private let appearance: AppAppearance
    private let onSave: (ProtectedSchedule) -> Bool
    private let onDelete: ((UUID) -> Bool)?

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var isEnabled: Bool
    @State private var weekdays: Set<Int>
    @State private var startMinute: Int
    @State private var endMinute: Int
    @State private var appliesToAllApps: Bool
    @State private var selectedAppIDs: Set<UUID>
    @State private var selectedGroupIDs: Set<UUID>
    @State private var isStrictHold: Bool
    @State private var strictHoldSeconds: Int
    @State private var showModeInfo: Bool = false
    @State private var showLockedRejectionAlert: Bool = false

    private static let weekdayButtons: [(id: Int, label: String)] = [
        (2, "L"), (3, "M"), (4, "X"), (5, "J"), (6, "V"), (7, "S"), (1, "D"),
    ]

    public init(
        existingSchedule: ProtectedSchedule?,
        apps: [AppRule],
        groups: [AppGroup],
        appearance: AppAppearance = .system,
        onSave: @escaping (ProtectedSchedule) -> Bool,
        onDelete: ((UUID) -> Bool)? = nil
    ) {
        let normalizedExisting = existingSchedule?.normalized()
        self.existingSchedule = normalizedExisting
        self.apps = apps
        self.groups = groups
        self.appearance = appearance
        self.onSave = onSave
        self.onDelete = onDelete

        let target = normalizedExisting?.targetScope ?? .allApps
        let allApps: Bool
        let initApps: Set<UUID>
        let initGroups: Set<UUID>
        switch target {
        case .allApps:
            allApps = true
            initApps = []
            initGroups = []
        case let .selection(appIDs, groupIDs):
            allApps = false
            initApps = appIDs
            initGroups = groupIDs
        }

        let enforcement = normalizedExisting?.enforcement ?? .hardBlock
        let strict: Bool
        let strictSecs: Int
        switch enforcement {
        case .hardBlock:
            strict = false
            strictSecs = ScheduleEnforcement.defaultStrictHoldSeconds
        case let .strictHold(seconds):
            strict = true
            strictSecs = seconds
        }

        _name = State(initialValue: normalizedExisting?.name ?? "")
        _isEnabled = State(initialValue: normalizedExisting?.isEnabled ?? true)
        _weekdays = State(initialValue: normalizedExisting?.weekdays ?? [2, 3, 4, 5, 6])
        _startMinute = State(initialValue: normalizedExisting?.startMinuteOfDay ?? 9 * 60)
        _endMinute = State(initialValue: normalizedExisting?.endMinuteOfDay ?? 18 * 60)
        _appliesToAllApps = State(initialValue: allApps)
        _selectedAppIDs = State(initialValue: initApps)
        _selectedGroupIDs = State(initialValue: initGroups)
        _isStrictHold = State(initialValue: strict)
        _strictHoldSeconds = State(initialValue: strictSecs)
    }

    private var canSave: Bool {
        let hasName = !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasDays = !weekdays.isEmpty
        let hasTarget = appliesToAllApps || !selectedAppIDs.isEmpty || !selectedGroupIDs.isEmpty
        return hasName && hasDays && hasTarget
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                ThresholdTheme.bgCanvas.ignoresSafeArea()

                Form {
                    Section("Horario") {
                        TextField("Nombre (ej. Trabajo o Noche)", text: $name)
                            .textInputAutocapitalization(.words)
                        Toggle("Horario activo", isOn: $isEnabled)
                            .tint(ThresholdTheme.accentSage)
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Días y franja horaria") {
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

                        TimeRangeSlider(
                            startMinute: $startMinute,
                            endMinute: $endMinute,
                            defaultStartMinute: 9 * 60,
                            defaultEndMinute: 18 * 60
                        )
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Acción durante el horario") {
                        Picker("Modo", selection: $isStrictHold) {
                            Text("Bloqueo total").tag(false)
                            Text("Pausa estricta").tag(true)
                        }

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showModeInfo.toggle()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: showModeInfo ? "info.circle.fill" : "info.circle")
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(ThresholdTheme.accentSage)
                                Text("¿Qué hace cada modo?")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                                Spacer()
                                Image(systemName: showModeInfo ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(ThresholdTheme.inkMuted)
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)

                        if showModeInfo {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "hand.raised.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(ThresholdTheme.accentTerracotta)
                                        .padding(.top, 2)
                                    Text("**Bloqueo total:** impide entrar a las apps alcanzadas durante toda la franja horaria (solo muestra \"No entrar\").")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(ThresholdTheme.inkSecondary)
                                }
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "hourglass")
                                        .font(.system(size: 12))
                                        .foregroundStyle(ThresholdTheme.accentOchre)
                                        .padding(.top, 2)
                                    Text("**Pausa estricta:** exige esperar al menos el tiempo elegido antes de habilitar el ingreso (si tu fricción progresiva ya era mayor, aplica la mayor).")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(ThresholdTheme.inkSecondary)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(ThresholdTheme.bgCardElevated)
                            )
                        }

                        if isStrictHold {
                            ThresholdSliderRow(
                                title: "Espera mínima",
                                valueText: ThresholdFormatting.durationSeconds(strictHoldSeconds),
                                value: $strictHoldSeconds,
                                in: 5...600,
                                step: 5
                            )
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("A qué aplica") {
                        Toggle("Todas las apps", isOn: $appliesToAllApps)
                            .tint(ThresholdTheme.accentSage)

                        if !appliesToAllApps {
                            if !groups.isEmpty {
                                ForEach(groups) { group in
                                    selectionRow(
                                        title: "Grupo: \(group.name)",
                                        isSelected: selectedGroupIDs.contains(group.id)
                                    ) {
                                        if selectedGroupIDs.contains(group.id) {
                                            selectedGroupIDs.remove(group.id)
                                        } else {
                                            selectedGroupIDs.insert(group.id)
                                        }
                                    }
                                }
                            }

                            ForEach(apps) { app in
                                selectionRow(
                                    title: app.displayName,
                                    isSelected: selectedAppIDs.contains(app.id)
                                ) {
                                    if selectedAppIDs.contains(app.id) {
                                        selectedAppIDs.remove(app.id)
                                    } else {
                                        selectedAppIDs.insert(app.id)
                                    }
                                }
                            }
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    if let existingSchedule, let onDelete {
                        Section {
                            Button(role: .destructive) {
                                if onDelete(existingSchedule.id) {
                                    dismiss()
                                } else {
                                    showLockedRejectionAlert = true
                                }
                            } label: {
                                Text("Eliminar horario")
                                    .frame(maxWidth: .infinity, alignment: .center)
                            }
                        }
                        .listRowBackground(ThresholdTheme.bgCard)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(existingSchedule == nil ? "Nuevo horario" : existingSchedule!.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        let scope: ScheduleTarget = appliesToAllApps
                            ? .allApps
                            : .selection(appIDs: selectedAppIDs, groupIDs: selectedGroupIDs)
                        let enforcement: ScheduleEnforcement = isStrictHold
                            ? .strictHold(seconds: strictHoldSeconds)
                            : .hardBlock
                        let saved = ProtectedSchedule(
                            id: existingSchedule?.id ?? UUID(),
                            name: name,
                            isEnabled: isEnabled,
                            weekdays: weekdays,
                            startMinuteOfDay: startMinute,
                            endMinuteOfDay: endMinute,
                            targetScope: scope,
                            enforcement: enforcement
                        ).normalized()
                        if onSave(saved) {
                            dismiss()
                        } else {
                            showLockedRejectionAlert = true
                        }
                    }
                    .disabled(!canSave)
                    .foregroundStyle(canSave ? ThresholdTheme.accentSage : ThresholdTheme.inkMuted)
                }
            }
            .alert("Configuración bloqueada", isPresented: $showLockedRejectionAlert) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("El bloqueo se activó antes de guardar tus cambios.")
            }
        }
        .preferredColorScheme(appearance.colorScheme)
    }

    private func selectionRow(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .foregroundStyle(ThresholdTheme.inkPrimary)
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? ThresholdTheme.accentSage : ThresholdTheme.inkMuted)
            }
        }
        .buttonStyle(.plain)
    }
}
