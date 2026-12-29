// Sovereign mind: the language model that is built into the phone (Apple Intelligence).
// Nothing leaves the phone and nothing has to be paid for. Foundation Models has no
// Objective-C side, so this is a library of its own, loaded when it is first needed
// (SovereignPoint.m). Phones without the model never load it.
import Foundation
import FoundationModels
import Translation

@objc(SovereignMind) public final class SovereignMind: NSObject {

    /// "ready", or why not: "phone" (cannot), "off" (Apple Intelligence is off), "loading", "old" (iOS).
    @objc public static func state() -> String {
        guard #available(iOS 26.0, *) else { return "old" }
        switch SystemLanguageModel(guardrails: .permissiveContentTransformations).availability {
        case .available: return "ready"
        case .unavailable(.deviceNotEligible): return "phone"
        case .unavailable(.appleIntelligenceNotEnabled): return "off"
        case .unavailable(.modelNotReady): return "loading"
        case .unavailable: return "phone"
        }
    }

    /// One question, one answer in plain words. Not in a shape the model is held to: with one, the
    /// filter for sensitive matters is the strict one, and that refused an interview about
    /// mathematics. done: the answer, or nil and why. Main thread.
    @objc public static func ask(_ prompt: String, instructions: String, done: @escaping (String?, String?) -> Void) {
        guard #available(iOS 26.0, *) else { done(nil, "old"); return }
        Task {
            do {
                let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
                let answer = try await session.respond(to: prompt, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 360))
                let text = answer.content
                await MainActor.run { done(text, nil) }
            } catch {
                let why = String(describing: error)
                await MainActor.run { done(nil, why) }
            }
        }
    }

    /// From one language into another with the phone's own translator (Translation has no Objective-C
    /// side either). `from` has a language for each text. done comes once for each, in order: the
    /// translation, or nil and why. No texts: which of the languages it can do, as "here" (the
    /// translator), "model" (only the language model), or nil and "add" (it could be downloaded) or
    /// "no". Any thread in, main thread out.
    @objc public static func translate(_ texts: [String], from: [String], to: String, done: @escaping (Int, String?, String?) -> Void) {
        guard #available(iOS 26.0, *) else { for i in from.indices { DispatchQueue.main.async { done(i, nil, "old") } }; return }
        let target = Locale.Language(identifier: to)
        Task {
            var sessions: [String: TranslationSession] = [:]
            for (i, code) in from.enumerated() {
                let source = Locale.Language(identifier: code)
                var answer: String?, why: String?
                if texts.isEmpty {
                    if await session(source, target) != nil { answer = "here" }
                    else if speaks(source), speaks(target) { answer = "model" }
                    else { why = await LanguageAvailability().status(from: source, to: target) == .unsupported ? "no" : "add" }
                } else {
                    do {
                        if sessions[code] == nil { sessions[code] = await session(source, target) }
                        if let s = sessions[code] { answer = try await s.translate(texts[i]).targetText } else { why = "add" }
                    } catch { why = String(describing: error) }
                }
                let (a, w) = (answer, why)
                await MainActor.run { done(i, a, w) }
            }
        }
    }

    // With Apple Intelligence the good one needs no download (iOS 26.4). Else a language that was
    // downloaded in the Translate app.
    @available(iOS 26.0, *)
    private static func session(_ source: Locale.Language, _ target: Locale.Language) async -> TranslationSession? {
        if #available(iOS 26.4, *) {
            for how in [TranslationSession.Strategy.highFidelity, .lowLatency]
            where await LanguageAvailability(preferredStrategy: how).status(from: source, to: target) == .installed {
                return TranslationSession(installedSource: source, target: target, preferredStrategy: how)
            }
            return nil
        }
        return await LanguageAvailability().status(from: source, to: target) == .installed ? TranslationSession(installedSource: source, target: target) : nil
    }

    @available(iOS 26.0, *)
    private static func speaks(_ language: Locale.Language) -> Bool {
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        return model.isAvailable && model.supportedLanguages.contains { $0.languageCode == language.languageCode }
    }
}
