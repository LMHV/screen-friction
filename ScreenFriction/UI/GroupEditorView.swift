import SwiftUI

public struct GroupEditorView: View {
    private let existingGroup: AppGroup?
    private let availableApps: [AppRule]
    private let isSettingsLocked: Bool
    private let appearance: AppAppearance
    private let onSave: (AppGroup, Set<UUID>) -> Bool
    private let onDelete: ((UUID) -> Bool)?

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var isEnabled: Bool
    @State private var dailyEntryLimit: Int
    @State private var isEmergencyOnCap: Bool
    @State private var emergencyHoldSeconds: Int
    @State private var shareProgressiveFriction: Bool
    @State private var selectedAppIDs: Set<UUID>
    @State private var lockedRejectionMessage: String?

    public init(
        existingGroup: AppGroup?,
        availableApps: [AppRule],
        isSettingsLocked: Bool = false,
        appearance: AppAppearance = .system,
        onSave: @escaping (AppGroup, Set<UUID>) -> Bool,
        onDelete: ((UUID) -> Bool)? = nil
    ) {
        let normalizedExisting = existingGroup?.normalized()
        self.existingGroup = normalizedExisting
        self.availableApps = availableApps
        self.isSettingsLocked = isSettingsLocked
        self.appearance = appearance
        self.onSave = onSave
        self.onDelete = onDelete

        let cap = normalizedExisting?.capBehavior ?? .hardBlock
        let isEmergency: Bool
        let emergencySec: Int
        switch cap {
        case .hardBlock:
            isEmergency = false
            emergencySec = CapBehavior.defaultEmergencySeconds
        case let .emergencyHold(seconds):
            isEmergency = true
            emergencySec = seconds
        }

        let initialMembers: Set<UUID> = normalizedExisting.map { group in
            Set(availableApps.filter { $0.groupID == group.id }.map(\.id))
        } ?? []

        _name = State(initialValue: normalizedExisting?.name ?? "")
        _isEnabled = State(initialValue: normalizedExisting?.isEnabled ?? true)
        _dailyEntryLimit = State(initialValue: normalizedExisting?.dailyEntryLimit ?? 5)
        _isEmergencyOnCap = State(initialValue: isEmergency)
        _emergencyHoldSeconds = State(initialValue: emergencySec)
        _shareProgressiveFriction = State(initialValue: normalizedExisting?.shareProgressiveFriction ?? false)
        _selectedAppIDs = State(initialValue: initialMembers)
    }

    private var selectableApps: [AppRule] {
        if isSettingsLocked && existingGroup == nil {
            return availableApps.filter { $0.groupID == nil }
        }
        return availableApps
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                ThresholdTheme.bgCanvas.ignoresSafeArea()

                Form {
                    Section("Grupo") {
                        TextField("Nombre (ej. Redes)", text: $name)
                            .textInputAutocapitalization(.words)
                        Toggle("Grupo activo", isOn: $isEnabled)
                            .tint(ThresholdTheme.accentSage)
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Cupo diario compartido") {
                        ThresholdSliderRow(
                            title: "Máximo del grupo",
                            valueText: "\(dailyEntryLimit) \(dailyEntryLimit == 1 ? "ingreso" : "ingresos")",
                            value: $dailyEntryLimit,
                            in: 1...100,
                            step: 1
                        )

                        Picker("Al agotar el cupo", selection: $isEmergencyOnCap) {
                            Text("Bloqueo total hasta mañana").tag(false)
                            Text("Pase de emergencia").tag(true)
                        }

                        if isEmergencyOnCap {
                            ThresholdSliderRow(
                                title: "Espera de emergencia",
                                valueText: ThresholdFormatting.durationSeconds(emergencyHoldSeconds),
                                value: $emergencyHoldSeconds,
                                in: 10...600,
                                step: 5
                            )
                        }

                        Toggle("Compartir escalada de fricción", isOn: $shareProgressiveFriction)
                            .tint(ThresholdTheme.accentSage)
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section {
                        if selectableApps.isEmpty {
                            if isSettingsLocked && existingGroup == nil && !availableApps.isEmpty {
                                Text("Todas tus apps actuales ya pertenecen a otro grupo.")
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            } else {
                                Text("Agregá primero apps en la pestaña Reglas.")
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            }
                        } else {
                            ForEach(selectableApps) { app in
                                Button {
                                    if selectedAppIDs.contains(app.id) {
                                        selectedAppIDs.remove(app.id)
                                    } else {
                                        selectedAppIDs.insert(app.id)
                                    }
                                } label: {
                                    HStack {
                                        Text(app.displayName)
                                            .foregroundStyle(ThresholdTheme.inkPrimary)
                                        Spacer()
                                        Image(systemName: selectedAppIDs.contains(app.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(
                                                selectedAppIDs.contains(app.id)
                                                    ? ThresholdTheme.accentSage
                                                    : ThresholdTheme.inkMuted
                                            )
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } header: {
                        Text("Apps en este grupo")
                    } footer: {
                        if isSettingsLocked && existingGroup == nil {
                            Text("Con el bloqueo activo solo podés sumar apps sin grupo.")
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    if let existingGroup, let onDelete {
                        Section {
                            Button(role: .destructive) {
                                if onDelete(existingGroup.id) {
                                    dismiss()
                                } else {
                                    lockedRejectionMessage = "El bloqueo se activó antes de eliminar este grupo."
                                }
                            } label: {
                                Text("Eliminar grupo")
                                    .frame(maxWidth: .infinity, alignment: .center)
                            }
                        }
                        .listRowBackground(ThresholdTheme.bgCard)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(existingGroup == nil ? "Nuevo grupo" : existingGroup!.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        let cap: CapBehavior = isEmergencyOnCap
                            ? .emergencyHold(seconds: emergencyHoldSeconds)
                            : .hardBlock
                        let saved = AppGroup(
                            id: existingGroup?.id ?? UUID(),
                            name: name,
                            isEnabled: isEnabled,
                            dailyEntryLimit: dailyEntryLimit,
                            capBehavior: cap,
                            shareProgressiveFriction: shareProgressiveFriction
                        ).normalized()
                        if onSave(saved, selectedAppIDs) {
                            dismiss()
                        } else {
                            lockedRejectionMessage = existingGroup == nil
                                ? "El bloqueo se activó. Quitá las apps que ya pertenecen a otro grupo para crear este grupo."
                                : "El bloqueo se activó antes de guardar tus cambios."
                        }
                    }
                    .disabled(!canSave)
                    .foregroundStyle(canSave ? ThresholdTheme.accentSage : ThresholdTheme.inkMuted)
                }
            }
            .alert(
                "Configuración bloqueada",
                isPresented: Binding(
                    get: { lockedRejectionMessage != nil },
                    set: { if !$0 { lockedRejectionMessage = nil } }
                )
            ) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text(lockedRejectionMessage ?? "")
            }
        }
        .preferredColorScheme(appearance.colorScheme)
    }
}
