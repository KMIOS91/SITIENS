//
//  HydrationDashboard.swift
//  SITIENS
//
//  Contenu de l'écran Hydratation : quantité bue, goutte, boutons et réglages du profil.
//  Sans dépendance à l'historique : WaterQuantityView l'y ajoute.
//

import SwiftUI

/// Suivi de l'eau bue dans la journée. Toute la logique est dans `WaterTracker`.
/// À placer dans une `NavigationStack` (titre et barre d'outils).
struct HydrationDashboard: View {
    @Bindable var tracker: WaterTracker

    @State private var isSettingsPresented = false
    /// Quantités « +500 ml » en train de s'envoler au-dessus du bouton.
    @State private var floatingAmounts: [FloatingAmountItem] = []

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        // En paysage, la goutte et les boutons se placent côte à côte.
        let layout = verticalSizeClass == .compact
            ? AnyLayout(HStackLayout(spacing: 48))
            : AnyLayout(VStackLayout(spacing: 28))

        layout {
            VStack(spacing: 24) {
                header
                WaterDrop(level: tracker.progress)
                    .frame(maxHeight: verticalSizeClass == .compact ? 220 : 280)
            }

            VStack(spacing: 20) {
                controls
                glassGoal
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { AppBackground() }
        .navigationTitle("Hydratation")
        .toolbar { toolbarContent }
        .sheet(isPresented: $isSettingsPresented) {
            UserSettingsView(profil: $tracker.profile, glace: $tracker.container, extraNeeds: $tracker.extraNeeds)
        }
        .onAppear { tracker.refresh() }
        .onChange(of: scenePhase) {
            // L'app peut rester ouverte en arrière-plan pendant la nuit.
            if scenePhase == .active { tracker.refresh() }
        }
    }

    // MARK: - Affichage

    /// Litres bus et objectif, au-dessus de la goutte.
    private var header: some View {
        VStack(spacing: 4) {
            Text(liters(tracker.drunkLiters))
                .font(.system(size: 56, weight: .light, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: tracker.drunkLiters)

            Text(tracker.isConfigured
                 ? "sur \(liters(tracker.targetLiters)) aujourd'hui"
                 : "Choisissez un profil et un récipient")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var controls: some View {
        HStack(spacing: 32) {
            RoundIconButton(systemImage: "arrow.counterclockwise") {
                withAnimation { tracker.reset() }
            }
            .disabled(tracker.glassesToday == 0)
            .accessibilityLabel("Réinitialiser le suivi")
            .accessibilityHint("Remet le niveau d'eau à zéro")

            RoundIconButton(systemImage: tracker.isGoalReached ? "checkmark" : "plus", prominence: .primary) {
                addButtonTapped()
            }
            // Avant : grisé tant qu'aucun profil n'était choisi, sans dire pourquoi.
            // Maintenant il reste actif et ouvre les réglages ; il ne se grise qu'une fois l'objectif atteint.
            .disabled(tracker.isGoalReached)
            .overlay(alignment: .bottom) {
                // Ce que fait le bouton, écrit juste en dessous : « +500 ml », « Choisir un profil »…
                Text(addButtonCaption)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .contentTransition(.numericText())
                    .offset(y: 26)
                    .accessibilityHidden(true)
            }
            .overlay {
                ZStack {
                    ForEach(floatingAmounts) { item in
                        FloatingAmount(milliliters: item.milliliters)
                    }
                }
                .allowsHitTesting(false)
            }
            .accessibilityLabel(addButtonAccessibilityLabel)
            .accessibilityHint(tracker.isConfigured
                               ? "Ajoute la quantité d'eau choisie au suivi du jour"
                               : "Ouvre les réglages du profil")
        }
        // Place pour la légende sous le bouton principal.
        .padding(.bottom, 24)
        .animation(.snappy, value: tracker.isGoalReached)
        // Vibration qui « monte » à chaque verre ajouté…
        .sensoryFeedback(.increase, trigger: tracker.glassesToday)
        // … et vibration de réussite au moment où l'objectif est atteint.
        .sensoryFeedback(.success, trigger: tracker.isGoalReached) { wasReached, isReached in
            !wasReached && isReached
        }
    }

    // MARK: - Bouton principal

    private func addButtonTapped() {
        // Sans profil ni récipient, on ne peut rien ajouter : on ouvre les réglages au lieu de ne rien faire.
        guard tracker.isConfigured else {
            isSettingsPresented = true
            return
        }

        let milliliters = tracker.containerMilliliters
        withAnimation { tracker.addGlass() }

        // « +500 ml » qui s'envole au-dessus du bouton, puis disparaît.
        let item = FloatingAmountItem(milliliters: milliliters)
        floatingAmounts.append(item)
        Task {
            try? await Task.sleep(for: .seconds(1))
            floatingAmounts.removeAll { $0.id == item.id }
        }
    }

    private var addButtonCaption: String {
        if !tracker.isConfigured { return "Choisir un profil" }
        if tracker.isGoalReached { return "Objectif atteint" }
        return "+\(tracker.containerMilliliters) ml"
    }

    private var addButtonAccessibilityLabel: String {
        if !tracker.isConfigured { return "Choisir un profil et un récipient" }
        if tracker.isGoalReached { return "Objectif du jour atteint" }
        return "Ajouter un verre de \(tracker.containerMilliliters) millilitres"
    }

    /// Rappel de l'objectif en verres : « 6 verres de 500 ml ».
    @ViewBuilder
    private var glassGoal: some View {
        if tracker.isConfigured, let container = tracker.container {
            Label {
                Text("\(tracker.glassesPerDay) verres de \(container.milliliters) ml")
            } icon: {
                Image(container.imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassEffect(.regular, in: .capsule)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Profil", systemImage: "person.crop.circle") {
                isSettingsPresented = true
            }
            .disabled(!tracker.canChangeSettings)
        }
    }

    /// « 1,2 L », avec la virgule de la langue de l'appareil.
    private func liters(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1)))) L"
    }
}

// MARK: - Quantité qui s'envole

private struct FloatingAmountItem: Identifiable {
    let id = UUID()
    let milliliters: Int
}

/// « +500 ml » qui monte au-dessus du bouton en s'effaçant.
private struct FloatingAmount: View {
    let milliliters: Int
    @State private var isFlying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text("+\(milliliters) ml")
            .font(.headline.weight(.bold))
            .foregroundStyle(Theme.water)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: .capsule)
            .fixedSize()
            // Avec « Réduire les animations », le texte s'efface sur place sans monter.
            .offset(y: isFlying && !reduceMotion ? -110 : -60)
            .opacity(isFlying ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 0.9)) { isFlying = true }
            }
            .accessibilityHidden(true)
    }
}

#Preview {
    NavigationStack {
        HydrationDashboard(tracker: WaterTracker(goals: NoGoalRecording(), widget: NoWidgetPublishing()))
    }
}
