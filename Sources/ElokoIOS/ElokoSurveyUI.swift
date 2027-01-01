#if canImport(SwiftUI) && canImport(UIKit)
import Eloko
import Foundation
import SwiftUI

/// Textes de la vue. `forLocale` couvre fr, en et ar ; les autres langues retombent sur fr.
public struct ElokoSurveyStrings {
    public var next, submit, close, thanks, required, consent, placeholder, sending, error: String
    public var rightToLeft: Bool

    public static func forLocale(_ locale: String?) -> ElokoSurveyStrings {
        switch locale?.prefix(2).lowercased() {
        case "en":
            return ElokoSurveyStrings(
                next: "Next", submit: "Send", close: "Close", thanks: "Thanks for your answer!",
                required: "This question is required.",
                consent: "I agree that my answer may be used to improve the product.",
                placeholder: "Your answer…", sending: "Sending…", error: "Sending failed. Please try again.",
                rightToLeft: false
            )
        case "ar":
            return ElokoSurveyStrings(
                next: "التالي", submit: "إرسال", close: "إغلاق", thanks: "شكرًا على إجابتك!",
                required: "هذا السؤال إلزامي.", consent: "أوافق على استخدام إجابتي لتحسين المنتج.",
                placeholder: "إجابتك…", sending: "جارٍ الإرسال…", error: "فشل الإرسال. حاول مرة أخرى.",
                rightToLeft: true
            )
        default:
            return ElokoSurveyStrings(
                next: "Suivant", submit: "Envoyer", close: "Fermer", thanks: "Merci pour votre réponse !",
                required: "Cette question est obligatoire.",
                consent: "J'accepte que ma réponse soit utilisée pour améliorer le produit.",
                placeholder: "Votre réponse…", sending: "Envoi…", error: "L'envoi a échoué. Réessayez.",
                rightToLeft: false
            )
        }
    }
}

/// Relie le moteur de questionnaires à SwiftUI : publie le questionnaire à afficher sur le thread principal.
public final class ElokoSurveyModel: ObservableObject {
    @Published public private(set) var prompt: SurveyPrompt?
    public let surveys: ElokoSurveys
    public let strings: ElokoSurveyStrings
    private var unsubscribe: (() -> Void)?

    public init(surveys: ElokoSurveys, locale: String? = nil) {
        self.surveys = surveys
        self.strings = ElokoSurveyStrings.forLocale(locale)
        unsubscribe = surveys.onSurvey { [weak self] prompt in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.prompt == nil {
                    self.prompt = prompt
                } else {
                    DispatchQueue.global(qos: .utility).async { prompt.dismiss() }
                }
            }
        }
    }

    deinit {
        unsubscribe?()
    }

    /// Ferme la feuille. `dismissed` = fermée sans réponse (compte une fermeture côté serveur).
    public func close(dismissed: Bool) {
        guard let current = prompt else { return }
        prompt = nil
        if dismissed { DispatchQueue.global(qos: .utility).async { current.dismiss() } }
    }
}

public extension View {
    /// Présente les questionnaires Eloko en feuille au-dessus de cette vue (à poser une fois, à la racine).
    func elokoSurveys(_ model: ElokoSurveyModel) -> some View {
        modifier(ElokoSurveyHost(model: model))
    }

    /// Déclare l'écran courant, comparé aux motifs « pages » de la diffusion.
    func elokoScreen(_ name: String, surveys: ElokoSurveys) -> some View {
        onAppear { surveys.setScreen(name) }
    }
}

public struct ElokoSurveyHost: ViewModifier {
    @ObservedObject var model: ElokoSurveyModel

    public init(model: ElokoSurveyModel) {
        self.model = model
    }

    public func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { model.prompt != nil },
            set: { presented in if !presented { model.close(dismissed: true) } }
        )) {
            if let prompt = model.prompt {
                ElokoSurveyView(prompt: prompt, strings: model.strings) { answered in
                    model.close(dismissed: !answered)
                }
            }
        }
    }
}

/// Vue d'un questionnaire : une question par étape, consentement à la dernière étape si demandé.
public struct ElokoSurveyView: View {
    let prompt: SurveyPrompt
    let strings: ElokoSurveyStrings
    let onClose: (Bool) -> Void

    @State private var step = 0
    @State private var answers: [String: SurveyAnswerValue] = [:]
    @State private var consent = false
    @State private var sending = false
    @State private var failed = false
    @State private var missing = false
    @State private var done = false

    public init(prompt: SurveyPrompt, strings: ElokoSurveyStrings, onClose: @escaping (Bool) -> Void) {
        self.prompt = prompt
        self.strings = strings
        self.onClose = onClose
    }

    private var questions: [SurveyQuestion] { prompt.survey.questions }
    private var isLast: Bool { step >= questions.count - 1 }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(prompt.survey.title).font(.headline)
                Spacer()
                Button(action: { onClose(done) }) { Text("✕") }
                    .accessibility(label: Text(strings.close))
            }
            if let description = prompt.survey.description {
                Text(description).font(.subheadline).foregroundColor(.secondary)
            }
            if done {
                Text(strings.thanks).font(.body).padding(.vertical, 16)
                Button(action: { onClose(true) }) { primaryLabel(strings.close) }
            } else if !questions.isEmpty {
                ScrollView { questionView(questions[step]) }
                if missing { Text(strings.required).foregroundColor(.red).font(.footnote) }
                if failed { Text(strings.error).foregroundColor(.red).font(.footnote) }
                Button(action: next) {
                    primaryLabel(sending ? strings.sending : (isLast ? strings.submit : strings.next))
                }
                .disabled(sending)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .environment(\.layoutDirection, strings.rightToLeft ? .rightToLeft : .leftToRight)
        .onAppear { prompt.shown() }
    }

    private func primaryLabel(_ text: String) -> some View {
        Text(text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundColor(.white)
            .background(Color.accentColor)
            .cornerRadius(8)
    }

    @ViewBuilder
    private func questionView(_ question: SurveyQuestion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(question.required ? "\(question.label) *" : question.label).font(.body)
            if let scale = question.scale {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(scale.min...max(scale.min, scale.max)), id: \.self) { value in
                            option(String(value), selected: answers[question.id] == .number(value)) {
                                answers[question.id] = .number(value)
                            }
                            .frame(minWidth: 40)
                        }
                    }
                }
                if scale.minLabel != nil || scale.maxLabel != nil {
                    HStack {
                        Text(scale.minLabel ?? "").font(.caption)
                        Spacer()
                        Text(scale.maxLabel ?? "").font(.caption)
                    }
                }
            } else if !question.choices.isEmpty {
                ForEach(question.choices, id: \.id) { choice in
                    option(choice.label, selected: isSelected(question, choice.id)) { toggle(question, choice.id) }
                }
            } else {
                TextField(strings.placeholder, text: Binding(
                    get: { if case .text(let value) = answers[question.id] { return value } else { return "" } },
                    set: { answers[question.id] = .text(String($0.prefix(question.type == "LONG_TEXT" ? 2000 : 300))) }
                ))
                .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            if isLast && prompt.survey.consentRequired {
                Toggle(isOn: $consent) { Text(strings.consent).font(.footnote) }
            }
        }
    }

    private func option(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .padding(.horizontal, 6)
                .foregroundColor(selected ? .white : .primary)
                .background(selected ? Color.accentColor : Color(UIColor.secondarySystemBackground))
                .cornerRadius(8)
        }
        .accessibility(addTraits: selected ? .isSelected : [])
    }

    private func isEmpty(_ value: SurveyAnswerValue?) -> Bool {
        switch value {
        case .none: return true
        case .text(let text)?: return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .choices(let ids)?: return ids.isEmpty
        default: return false
        }
    }

    private func isSelected(_ question: SurveyQuestion, _ id: String) -> Bool {
        switch answers[question.id] {
        case .text(let value): return value == id
        case .choices(let ids): return ids.contains(id)
        default: return false
        }
    }

    private func toggle(_ question: SurveyQuestion, _ id: String) {
        guard question.type == "MULTIPLE_CHOICE" else {
            answers[question.id] = .text(id)
            return
        }
        var ids: [String] = []
        if case .choices(let current) = answers[question.id] { ids = current }
        if let index = ids.firstIndex(of: id) { ids.remove(at: index) } else { ids.append(id) }
        answers[question.id] = ids.isEmpty ? nil : .choices(ids)
    }

    private func next() {
        let question = questions[step]
        if question.required && isEmpty(answers[question.id]) {
            missing = true
            return
        }
        missing = false
        if !isLast {
            step += 1
            return
        }
        sending = true
        failed = false
        let payload = answers.map { SurveyAnswer(questionId: $0.key, value: $0.value) }
        let accepted = consent
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = (try? prompt.submit(payload, consentAccepted: accepted)) != nil
            DispatchQueue.main.async {
                sending = false
                if ok { done = true } else { failed = true }
            }
        }
    }
}
#endif
