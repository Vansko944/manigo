import SwiftUI

struct SetupView: View {
    @Bindable var session: LocalSession
    let onStart: () -> Void
    @State private var error: String?
    @FocusState private var focus: Int?

    var body: some View {
        Stage(color: .innocent) {
            Title("Qui joue ?")
            VStack(spacing: 10) {
                ForEach(session.names.indices, id: \.self) { i in
                    HStack {
                        NameField(text: $session.names[i], prompt: "Prénom \(i + 1)")
                            .focused($focus, equals: i)
                            .submitLabel(i + 1 < session.names.count ? .next : .done)
                            .onSubmit { focus = i + 1 < session.names.count ? i + 1 : nil }
                        if session.names.count > Rules.players.lowerBound {
                            Button { focus = nil; session.names.remove(at: i) } label: { Image(systemName: "minus.circle").font(.title3).frame(width: 44, height: 44) }
                                .accessibilityLabel("Retirer le joueur \(i + 1)")
                        }
                    }
                }
            }
            if session.names.count < Rules.players.upperBound {
                Button("Ajouter un joueur") { session.names.append(""); focus = session.names.count - 1 }.buttonStyle(QuietButton())
            }
            SettingsForm(settings: $session.settings, players: session.names.count, packs: session.catalog.packs)
        } actions: {
            if let error { Text(error).font(.callout.bold()).foregroundStyle(Color.gold) }
            Button("Lancer la soirée") { error = session.start(); if error == nil { onStart() } }.buttonStyle(GoldButton())
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

struct NameField: View {
    @Binding var text: String
    let prompt: String
    var body: some View {
        TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.ink.opacity(0.55)))
            .font(.label(19)).foregroundStyle(Color.ink).tint(.bloodInk)
            .textContentType(.givenName).autocorrectionDisabled()
            .padding(.horizontal, 18).frame(minHeight: 54)
            .paper(seed: prompt.hashValueStable)
            .onChange(of: text) { _, t in if t.count > 16 { text = String(t.prefix(16)) } }
    }
}

extension String {
    /// `hashValue` change à chaque lancement ; pas celui-ci.
    var hashValueStable: Int { unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 100_003 } }
}

struct SettingsForm: View {
    @Binding var settings: GameSettings
    /// nil : le nombre de joueurs n'est pas encore connu.
    let players: Int?
    let packs: [Pack]

    var body: some View {
        let n = players ?? Rules.players.upperBound, now = settings.clamped(players: n)
        VStack(alignment: .leading, spacing: 20) {
            choice("Saboteurs", Array(1...Rules.maxSaboteurs(n)), now.saboteurs, { "\($0)" }) { settings.saboteurs = $0 }
            choice("Manipulateurs", Array(0...Rules.maxManipulators(n, saboteurs: now.saboteurs)), now.manipulators, { "\($0)" }) { settings.manipulators = $0 }
            if players == nil { Note("Si vous êtes trop peu, le jeu réduit ces nombres tout seul.") }
            choice("Manches", [3, 5], settings.rounds, { "\($0)" }) { settings.rounds = $0 }
            choice("Tour de parole", [0, 15, 30, 60], settings.speechSeconds, { $0 == 0 ? "Aucun" : "\($0) s" }) { settings.speechSeconds = $0 }
            choice("Débat", [60, 120, 180, 300], settings.debateSeconds, { "\($0 / 60) min" }) { settings.debateSeconds = $0 }
            VStack(alignment: .leading, spacing: 8) {
                Text("Paquets").font(.label(17))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                    ForEach(packs) { pack in
                        let on = settings.packs.contains(pack.id)
                        chip(pack.name, on) {
                            if !on { settings.packs.append(pack.id) } else if settings.packs.count > 1 { settings.packs.removeAll { $0 == pack.id } }
                        }
                    }
                }
            }
            Toggle(isOn: $settings.dares) {
                Text("Gages").font(.label(17))
                Text("Pour le dernier de chaque manche").font(.footnote).opacity(0.75)
            }
            .tint(.gold)
        }
    }

    private func choice(_ title: String, _ values: [Int], _ current: Int, _ label: @escaping (Int) -> String, _ set: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.label(17))
            HStack(spacing: 8) { ForEach(values, id: \.self) { v in chip(label(v), v == current) { set(v) } } }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }

    private func chip(_ text: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Color.ink : .chalk)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Color.parchment : Color.ink.opacity(0.5), in: .rect(cornerRadius: 10))
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: on)
    }
}

struct RulesView: View {
    private let steps = [
        "Le téléphone annonce un problème et ses solutions, chacune avec son risque.",
        "Chacun découvre son rôle en secret.",
        "Chacun défend son avis, puis tout le monde débat. Un imprévu tombe à la moitié.",
        "On vote. En cas d'égalité, on ne tranche pas : c'est une solution comme les autres, et elle peut être le piège.",
        "On accuse, puis on découvre la vérité.",
    ]
    var body: some View {
        Stage(color: .innocent) {
            Title("Le but du jeu")
            Text("Votre groupe a un gros problème. Débattez et votez la meilleure solution. Mais l'un de vous veut vous faire choisir la pire.")
            VStack(alignment: .leading, spacing: 12) {
                ForEach(steps.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(i + 1)").font(.poster(22)).foregroundStyle(Color.gold).frame(width: 24)
                        Text(steps[i])
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Title("Les rôles")
            role(.innocent, "Cherche la meilleure solution et repère qui pousse trop fort vers le piège.")
            role(.saboteur, "Connaît le piège. Doit le faire voter sans se faire repérer.")
            role(.manipulateur, "Veut faire passer sa propre solution. Gagne aussi des points si on l'accuse à tort.")
            Note("Le personnage dessiné sur ta carte est tiré au hasard : il ne dit rien de ton rôle.")
            Title("Les points")
            points("Le piège est voté", [("Saboteur caché", "3"), ("Saboteur démasqué", "1"), ("Les autres", "0")])
            points("Le piège est évité", [("Saboteur caché", "1"), ("Saboteur démasqué", "0"), ("Les autres", "2"), ("Manipulateur, si sa solution passe", "+2")])
            points("À chaque fois", [("Par saboteur démasqué, pour les autres", "+1"), ("Manipulateur accusé à tort", "+2")])
        } actions: { EmptyView() }
    }

    private func role(_ kind: RoleKind, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kind.title.uppercased()).font(.poster(17)).foregroundStyle(kind.color)
                .padding(.horizontal, 18).padding(.vertical, 9).paper(seed: kind.title.count)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(kind.title). \(text)")
    }

    private func points(_ title: String, _ lines: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.label(18))
            ForEach(lines, id: \.0) { l in
                HStack(alignment: .firstTextBaseline) { Text(l.0); Spacer(); Text(l.1).font(.poster(20)) }.accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.vertical, 16).paper(seed: title.count)
    }
}
