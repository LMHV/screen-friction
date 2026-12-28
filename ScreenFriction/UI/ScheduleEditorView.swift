import SwiftUI

public struct ScheduleEditorView: View {
    private let existingSchedule: ProtectedSchedule?
    private let apps: [AppRule]
    private let groups: [AppGroup]
    private let onSave: (ProtectedSchedule) -> Bool
    private let onDelete: ((UUID) -> Bool)?

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var isEnabled: Bool
    @State private var weekdays: Set<Int>
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var appliesToAllApps: Bool
    @State private var selectedAppIDs: Set<UUID>
    @State private var selectedGroupIDs: Set<UUID>
    @State private var isStrictHold: Bool
    @State private var strictHoldSeconds: Int
    @State private var showLockedRejectionAlert: Bool = false

    private static let weekdayButtons: [(id: Int, label: String)] = [
        (2, "L"), (3, "M"), (4, "X"), (5, "J"), (6, "V"), (7, "S"), (1, "D"),
    ]

    public init(
        existingSchedule: ProtectedSchedule?,
        apps: [AppRule],
        groups: [AppGroup],
        onSave: @escaping (ProtectedSchedule) -> Bool,
        onDelete: ((UUID) -> Bool)? = nil
    ) {
        self.existingSchedule = existingSchedule
        self.apps = apps
        self.groups = groups
        self.onSave = onSave
        self.onDelete = onDelete

        let target = existingSchedule?.targetScope ?? .allApps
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

        let enforcement = existingSchedule?.enforcement ?? .hardBlock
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

        _name = State(initialValue: existingSchedule?.name ?? "")
        _isEnabled = State(initialValue: existingSchedule?.isEnabled ?? true)
        _weekdays = State(initialValue: existingSchedule?.weekdays ?? [2, 3, 4, 5, 6])
        _startDate = State(initialValue: ThresholdFormatting.minuteDate(existingSchedule?.startMinuteOfDay ?? 9 * 60))
        _endDate = State(initialValue: ThresholdFormatting.minuteDate(existingSchedule?.endMinuteOfDay ?? 18 * 60))
        _appliesToAllApps = State(initialValue: allApps)
        _selectedAppIDs = State(initialValue: initApps)
        _selectedGroupIDs = State(initialValue: initGroups)
        _isStrictHold = State(initialValue: strict)
        _strictHoldSeconds = State(initialValue: strictSecs)
    }

    private var startMinute: Int {
        ThresholdFormatting.minuteOfDay(from: startDate)
    }

    private var endMinute: Int {
        ThresholdFormatting.minuteOfDay(from: endDate)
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

                        DatePicker("Desde", selection: $startDate, displayedComponents: .hourAndMinute)
                        DatePicker("Hasta", selection: $endDate, displayedComponents: .hourAndMinute)

                        if startMinute > endMinute {
                            HStack(spacing: 8) {
                                Image(systemName: "moon.stars")
                                    .foregroundStyle(ThresholdTheme.accentOchre)
                                Text("Cruza medianoche (se extiende hasta la mañana siguiente)")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            }
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Acción durante el horario") {
                        Picker("Modo", selection: $isStrictHold) {
                            Text("Bloqueo total").tag(false)
                            Text("Pausa estricta").tag(true)
                        }

                        if isStrictHold {
                            Stepper("Espera mínima: \(strictHoldSeconds) s", value: $strictHoldSeconds, in: 5...180, step: 5)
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
        .preferredColorScheme(.dark)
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
