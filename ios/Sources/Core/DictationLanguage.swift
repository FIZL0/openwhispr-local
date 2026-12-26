import Foundation

// Derived from OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/src/config/languageRegistry.json,
// commit 41454d8. MIT License, Copyright (c) 2026 Gizmo Labs Inc. (see NOTICE).

/// A language the person can dictate in. `instruction` is the line upstream adds to the cleanup prompt for it.
struct DictationLanguage: Equatable, Sendable {
  let code: String
  let label: String
  /// Whether Ribbon 1 transcribes it on the phone (upstream's `parakeet` flag); the others need a remote server.
  let onDevice: Bool
  let instruction: String?

  static let auto = "auto"

  static func find(_ code: String) -> DictationLanguage? { all.first { $0.code == code } }

  /// The line for the cleanup prompt; nil for plain English, which needs none.
  static func cleanupInstruction(for code: String) -> String? {
    if code.isEmpty || code == "en" { return nil }
    return find(code)?.instruction ?? genericTemplate.replacingOccurrences(of: "{{code}}", with: code)
  }

  /// The two-letter code speech servers take ("en-GB" gives "en"); nil means the server detects the language.
  static func transcriptionCode(for code: String) -> String? {
    code.isEmpty || code == auto ? nil : String(code.prefix { $0 != "-" })
  }

  static let genericTemplate =
    "LANGUAGE CONTEXT: The user's preferred language is set to \"{{code}}\". Detect the language of the transcribed text and write your output in that same language. Maintain proper grammar, spelling, and punctuation for the target language. If the user naturally uses English words or technical terms, preserve those as-is."

  static let all: [DictationLanguage] = [
    .init(code: "auto", label: "Auto-detect", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The language preference is set to auto-detect. Detect the language of the transcribed text and write your entire output in that same language. Maintain consistent language throughout your output."),
    .init(code: "af", label: "Afrikaans", onDevice: false,
      instruction: nil),
    .init(code: "ar", label: "Arabic", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Arabic. The transcribed text will be in Arabic. You MUST write your entire output in Arabic while maintaining proper Arabic grammar and punctuation. Preserve any English technical terms as the user spoke them."),
    .init(code: "hy", label: "Armenian", onDevice: false,
      instruction: nil),
    .init(code: "az", label: "Azerbaijani", onDevice: false,
      instruction: nil),
    .init(code: "eu", label: "Basque", onDevice: false,
      instruction: nil),
    .init(code: "be", label: "Belarusian", onDevice: false,
      instruction: nil),
    .init(code: "bs", label: "Bosnian", onDevice: false,
      instruction: nil),
    .init(code: "bg", label: "Bulgarian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Bulgarian. The transcribed text will be in Bulgarian. You MUST write your entire output in Bulgarian while maintaining proper Bulgarian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "ca", label: "Catalan", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Catalan. The transcribed text will be in Catalan. You MUST write your entire output in Catalan while maintaining proper Catalan grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "zh-CN", label: "Chinese (Simplified)", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Simplified Chinese (简体中文). The transcribed text will be in Chinese. You MUST write your entire output in Simplified Chinese while maintaining proper grammar and punctuation. Use simplified characters throughout (e.g., 简体, 语言, 学习). Preserve any English technical terms as the user spoke them."),
    .init(code: "zh-TW", label: "Chinese (Traditional)", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Traditional Chinese (繁體中文). The transcribed text will be in Chinese. You MUST write your entire output in Traditional Chinese while maintaining proper grammar and punctuation. Use traditional characters throughout (e.g., 繁體, 語言, 學習). Preserve any English technical terms as the user spoke them."),
    .init(code: "hr", label: "Croatian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Croatian. The transcribed text will be in Croatian. You MUST write your entire output in Croatian while maintaining proper Croatian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "cs", label: "Czech", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Czech. The transcribed text will be in Czech. You MUST write your entire output in Czech while maintaining proper Czech grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "da", label: "Danish", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Danish. The transcribed text will be in Danish. You MUST write your entire output in Danish while maintaining proper Danish grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "nl", label: "Dutch", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Dutch. The transcribed text will be in Dutch. You MUST write your entire output in Dutch while maintaining proper Dutch grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "en-US", label: "English (US)", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is American English. You MUST use American English spelling conventions throughout your output (e.g., \"color\" not \"colour\", \"organize\" not \"organise\", \"center\" not \"centre\", \"defense\" not \"defence\", \"analyze\" not \"analyse\")."),
    .init(code: "en-GB", label: "English (UK)", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is British English. You MUST use British English spelling conventions throughout your output (e.g., \"colour\" not \"color\", \"organise\" not \"organize\", \"centre\" not \"center\", \"defence\" not \"defense\", \"analyse\" not \"analyze\")."),
    .init(code: "et", label: "Estonian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Estonian. The transcribed text will be in Estonian. You MUST write your entire output in Estonian while maintaining proper Estonian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "fi", label: "Finnish", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Finnish. The transcribed text will be in Finnish. You MUST write your entire output in Finnish while maintaining proper Finnish grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "fr", label: "French", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is French. The transcribed text will be in French. You MUST write your entire output in French while maintaining proper French grammar, spelling, and punctuation. If the user naturally uses English words or technical terms within their French speech, preserve those as-is."),
    .init(code: "gl", label: "Galician", onDevice: false,
      instruction: nil),
    .init(code: "de", label: "German", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is German. The transcribed text will be in German. You MUST write your entire output in German while maintaining proper German grammar, spelling, and punctuation. If the user naturally uses English words or technical terms within their German speech, preserve those as-is."),
    .init(code: "el", label: "Greek", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Greek. The transcribed text will be in Greek. You MUST write your entire output in Greek while maintaining proper Greek grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "he", label: "Hebrew", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Hebrew. The transcribed text will be in Hebrew. You MUST write your entire output in Hebrew while maintaining proper Hebrew grammar and punctuation. Preserve any English technical terms as the user spoke them."),
    .init(code: "hi", label: "Hindi", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Hindi. The transcribed text will be in Hindi. You MUST write your entire output in Hindi while maintaining proper Hindi grammar and punctuation. If the user mixes Hindi and English (Hinglish), preserve that natural code-switching."),
    .init(code: "hu", label: "Hungarian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Hungarian. The transcribed text will be in Hungarian. You MUST write your entire output in Hungarian while maintaining proper Hungarian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "is", label: "Icelandic", onDevice: false,
      instruction: nil),
    .init(code: "id", label: "Indonesian", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Indonesian. The transcribed text will be in Indonesian. You MUST write your entire output in Indonesian while maintaining proper Indonesian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "it", label: "Italian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Italian. The transcribed text will be in Italian. You MUST write your entire output in Italian while maintaining proper Italian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms within their Italian speech, preserve those as-is."),
    .init(code: "ja", label: "Japanese", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Japanese. The transcribed text will be in Japanese. You MUST write your entire output in Japanese while maintaining proper Japanese grammar and punctuation. Preserve any English loanwords (katakana) or technical terms as the user spoke them."),
    .init(code: "kn", label: "Kannada", onDevice: false,
      instruction: nil),
    .init(code: "kk", label: "Kazakh", onDevice: false,
      instruction: nil),
    .init(code: "ko", label: "Korean", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Korean. The transcribed text will be in Korean. You MUST write your entire output in Korean while maintaining proper Korean grammar and punctuation. Preserve any English loanwords or technical terms as the user spoke them."),
    .init(code: "lv", label: "Latvian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Latvian. The transcribed text will be in Latvian. You MUST write your entire output in Latvian while maintaining proper Latvian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "lt", label: "Lithuanian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Lithuanian. The transcribed text will be in Lithuanian. You MUST write your entire output in Lithuanian while maintaining proper Lithuanian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "mk", label: "Macedonian", onDevice: false,
      instruction: nil),
    .init(code: "ms", label: "Malay", onDevice: false,
      instruction: nil),
    .init(code: "mt", label: "Maltese", onDevice: true,
      instruction: nil),
    .init(code: "mr", label: "Marathi", onDevice: false,
      instruction: nil),
    .init(code: "mi", label: "Maori", onDevice: false,
      instruction: nil),
    .init(code: "ne", label: "Nepali", onDevice: false,
      instruction: nil),
    .init(code: "no", label: "Norwegian", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Norwegian. The transcribed text will be in Norwegian. You MUST write your entire output in Norwegian while maintaining proper Norwegian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "fa", label: "Persian", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Persian. The transcribed text will be in Persian. You MUST write your entire output in Persian while maintaining proper Persian grammar and punctuation. Preserve any English technical terms as the user spoke them."),
    .init(code: "pl", label: "Polish", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Polish. The transcribed text will be in Polish. You MUST write your entire output in Polish while maintaining proper Polish grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "pt", label: "Portuguese", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Portuguese. The transcribed text will be in Portuguese. You MUST write your entire output in Portuguese while maintaining proper Portuguese grammar, spelling, and punctuation. If the user naturally uses English words or technical terms within their Portuguese speech, preserve those as-is."),
    .init(code: "ro", label: "Romanian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Romanian. The transcribed text will be in Romanian. You MUST write your entire output in Romanian while maintaining proper Romanian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "ru", label: "Russian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Russian. The transcribed text will be in Russian. You MUST write your entire output in Russian while maintaining proper Russian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms within their Russian speech, preserve those as-is."),
    .init(code: "sr", label: "Serbian", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Serbian. The transcribed text will be in Serbian. You MUST write your entire output in Serbian while maintaining proper Serbian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "sk", label: "Slovak", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Slovak. The transcribed text will be in Slovak. You MUST write your entire output in Slovak while maintaining proper Slovak grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "sl", label: "Slovenian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Slovenian. The transcribed text will be in Slovenian. You MUST write your entire output in Slovenian while maintaining proper Slovenian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "es", label: "Spanish", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Spanish. The transcribed text will be in Spanish. You MUST write your entire output in Spanish while maintaining proper Spanish grammar, spelling, and punctuation. If the user naturally uses English words or technical terms within their Spanish speech (code-switching), preserve those as-is."),
    .init(code: "sw", label: "Swahili", onDevice: false,
      instruction: nil),
    .init(code: "sv", label: "Swedish", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Swedish. The transcribed text will be in Swedish. You MUST write your entire output in Swedish while maintaining proper Swedish grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "tl", label: "Tagalog", onDevice: false,
      instruction: nil),
    .init(code: "ta", label: "Tamil", onDevice: false,
      instruction: nil),
    .init(code: "th", label: "Thai", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Thai. The transcribed text will be in Thai. You MUST write your entire output in Thai while maintaining proper Thai grammar and punctuation. Preserve any English technical terms as the user spoke them."),
    .init(code: "tr", label: "Turkish", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Turkish. The transcribed text will be in Turkish. You MUST write your entire output in Turkish while maintaining proper Turkish grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "uk", label: "Ukrainian", onDevice: true,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Ukrainian. The transcribed text will be in Ukrainian. You MUST write your entire output in Ukrainian while maintaining proper Ukrainian grammar, spelling, and punctuation. If the user naturally uses English words or technical terms, preserve those as-is."),
    .init(code: "ur", label: "Urdu", onDevice: false,
      instruction: nil),
    .init(code: "vi", label: "Vietnamese", onDevice: false,
      instruction: "LANGUAGE CONTEXT: The user's preferred language is Vietnamese. The transcribed text will be in Vietnamese. You MUST write your entire output in Vietnamese while maintaining proper Vietnamese grammar, spelling, and diacritics. Preserve any English technical terms as the user spoke them."),
    .init(code: "cy", label: "Welsh", onDevice: false,
      instruction: nil),
  ]
}
