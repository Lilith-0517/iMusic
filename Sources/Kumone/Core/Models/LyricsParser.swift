import Foundation

/// One timed word (or short run) inside a lyric line: the service's own verbatim
/// (`yrc`) timing, or — when the song only has line (`lrc`) timing — a share
/// of the line spread across its characters, see `LyricsParser.spreadWords`.
struct LyricWord: Hashable {
    let text: String
    let start: TimeInterval
    let duration: TimeInterval
    var end: TimeInterval { start + duration }

    func replacingText(_ text: String) -> LyricWord {
        LyricWord(text: text, start: start, duration: duration)
    }
}

struct LyricLine: Identifiable, Hashable {
    let id: Int
    let time: TimeInterval
    /// When the line's singing ends: the `yrc` line duration, or for an
    /// `lrc` line the next line's start, capped at six seconds.
    let end: TimeInterval
    let text: String
    var translation: String?
    var romaji: String?
    /// Base text split so each reading sits over the kanji it belongs to.
    /// Nil when there is nothing to annotate.
    var furigana: [RubySegment]?
    /// Per-word timings for karaoke highlighting — measured for a `yrc`
    /// line, spread across the characters for an `lrc` one — whose text
    /// joined is exactly `text`, so the wipe maps one opacity to one
    /// character. Nil when the line has nothing to sing (no letters).
    var words: [LyricWord]?
}

struct ParsedLyrics: Hashable {
    var lines: [LyricLine] = []
    var isInstrumental = false
    var contributor: String?
    var translationContributor: String?

    var isEmpty: Bool { lines.isEmpty }

    /// Index of the active line for a playback position.
    func activeIndex(at time: TimeInterval) -> Int? {
        guard !lines.isEmpty else { return nil }
        var low = 0, high = lines.count - 1, result: Int? = nil
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].time <= time {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }
}

enum LyricsParser {
    /// Parses an LRC body into (time, text) pairs. Handles multiple timestamps
    /// per line and both `.` / `:` millisecond separators.
    static func parseLRC(_ lrc: String) -> [(time: TimeInterval, text: String)] {
        var result: [(TimeInterval, String)] = []
        let timeTag = #/\[(\d+):(\d+)(?:[.:](\d+))?\]/#

        for rawLine in lrc.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let matches = line.matches(of: timeTag)
            guard !matches.isEmpty else { continue }
            guard let lastMatch = matches.last else { continue }
            let content = String(line[lastMatch.range.upperBound...])
                .trimmingCharacters(in: .whitespaces)
            for match in matches {
                let min = Double(match.output.1) ?? 0
                let sec = Double(match.output.2) ?? 0
                var frac = 0.0
                if let msStr = match.output.3, let ms = Double(msStr) {
                    frac = ms / pow(10, Double(msStr.count))
                }
                result.append((min * 60 + sec + frac, content))
            }
        }
        return result.sorted { $0.0 < $1.0 }
    }

    /// Parses the service's verbatim `yrc` lyrics: each content line is
    /// `[lineStartMs,lineDurMs](wStartMs,wDurMs,0)word(...)word…`. JSON metadata
    /// (credits) lines at the top don't match the `[num,num]` head and are
    /// skipped. A blank token — the gap between two words — rides on the word
    /// before it, so the words' text joined is the line's text.
    static func parseYRC(_ yrc: String) -> [LyricLine] {
        let lineTag = #/^\[(\d+),(\d+)\]/#
        let wordTag = #/\((\d+),(\d+),\d+\)([^(]*)/#
        var lines: [LyricLine] = []
        for raw in yrc.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let head = line.firstMatch(of: lineTag) else { continue }
            let lineStart = (Double(head.output.1) ?? 0) / 1000
            let lineDuration = (Double(head.output.2) ?? 0) / 1000
            var words: [LyricWord] = []
            for w in line.matches(of: wordTag) {
                let piece = String(w.output.3)
                if piece.allSatisfy(\.isWhitespace) {
                    if let last = words.indices.last {
                        words[last] = words[last].replacingText(words[last].text + piece)
                    }
                    continue
                }
                let start = (Double(w.output.1) ?? 0) / 1000
                let duration = (Double(w.output.2) ?? 0) / 1000
                words.append(LyricWord(text: piece, start: start, duration: duration))
            }
            if let first = words.indices.first {
                words[first] = words[first].replacingText(
                    String(words[first].text.drop(while: \.isWhitespace)))
            }
            if let last = words.indices.last {
                words[last] = words[last].replacingText(
                    trimmingTrailingWhitespace(words[last].text))
            }
            words.removeAll { $0.text.isEmpty }
            let text = words.map(\.text).joined()
            guard !text.isEmpty else { continue }
            let end = lineDuration > 0 ? lineStart + lineDuration : (words.last?.end ?? lineStart)
            lines.append(LyricLine(id: lines.count, time: lineStart, end: end, text: text, words: words))
        }
        return lines
    }

    /// Lyrics embedded in an imported audio file: timed LRC when the
    /// file carries timestamps, otherwise plain lines given a steady
    /// cadence so the lyric view can still present them in order.
    static func parseEmbedded(_ text: String) -> ParsedLyrics {
        let timed = parse(LyricResponse(
            lrc: .init(lyric: text), tlyric: nil, romalrc: nil,
            yrc: nil, ytlrc: nil, yromalrc: nil,
            lyricUser: nil, transUser: nil, nolyric: nil, uncollected: nil
        ))
        if !timed.lines.isEmpty { return timed }
        let plainLines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var out = ParsedLyrics()
        out.lines = plainLines.indices.map { index in
            let start = TimeInterval(index) * 4
            return LyricLine(id: index, time: start, end: start + 4,
                             text: plainLines[index],
                             words: spreadWords(plainLines[index], from: start, to: start + 4))
        }
        return out
    }

    static func parse(_ response: LyricResponse) -> ParsedLyrics {
        var out = ParsedLyrics()
        out.contributor = response.lyricUser?.nickname
        out.translationContributor = response.transUser?.nickname

        var main = parseLRC(response.lrc?.lyric ?? "")

        // Instrumental marker handling (mirrors YesPlayMusic).
        let instrumentalMarker = "纯音乐，请欣赏"
        if !main.isEmpty, main.count <= 10, main.contains(where: { $0.text.contains(instrumentalMarker) }) {
            out.isInstrumental = true
            main.removeAll { line in
                line.text.contains(instrumentalMarker)
                    || line.text.range(of: #"^作(词|曲)\s*[:：]"#, options: .regularExpression) != nil
            }
            if main.isEmpty {
                return out
            }
        }
        main.removeAll { $0.text.range(of: #"^作(词|曲)\s*[:：]\s*无$"#, options: .regularExpression) != nil }

        // Prefer verbatim (word-by-word) lines when the song has them — some
        // ship them without an lrc body. Otherwise each lrc line gets its
        // time spread across its characters, so the wipe runs there too.
        var lines = parseYRC(response.yrc?.lyric ?? "")
        if lines.isEmpty {
            lines = main.indices.map { index in
                let (time, text) = main[index]
                // A line is sung until the next one starts; the last line, or
                // one before a long break, for six seconds.
                let next = index + 1 < main.count ? main[index + 1].time : .infinity
                let end = min(max(next, time), time + 6)
                return LyricLine(id: index, time: time, end: end, text: text,
                                 words: spreadWords(text, from: time, to: end))
            }
        }
        guard !lines.isEmpty else { return out }

        func merge(_ body: String?, into keyPath: WritableKeyPath<LyricLine, String?>) {
            guard let body, !body.isEmpty else { return }
            let secondary = parseLRC(body).filter { !$0.text.isEmpty }
            guard !secondary.isEmpty else { return }
            // A line and a secondary line pair up when each is the other's
            // nearest in time, within 1.5 s. Verbatim (yrc) lines can start a
            // few hundred ms off the lrc grid a translation follows, so the
            // window is wide; the mutual check keeps a secondary line whose
            // own line is missing off a neighbour, and one from serving two.
            func nearest(to time: TimeInterval, in times: [TimeInterval]) -> Int? {
                var best: Int?
                for (index, candidate) in times.enumerated() {
                    if let current = best, abs(times[current] - time) <= abs(candidate - time) { continue }
                    best = index
                }
                return best
            }
            let lineTimes = lines.map(\.time)
            let secondaryTimes = secondary.map(\.time)
            let lineForSecondary = secondaryTimes.map { nearest(to: $0, in: lineTimes) }
            for (index, time) in lineTimes.enumerated() {
                guard let match = nearest(to: time, in: secondaryTimes),
                      lineForSecondary[match] == index,
                      abs(secondaryTimes[match] - time) < 1.5 else { continue }
                lines[index][keyPath: keyPath] = secondary[match].text
            }
        }

        merge(response.ytlrc?.lyric ?? response.tlyric?.lyric, into: \.translation)
        merge(response.yromalrc?.lyric ?? response.romalrc?.lyric, into: \.romaji)

        // Displayed lyric text carries no punctuation — the clean look
        // of upstream's plain LRC lines — so space it out here, at the
        // one funnel every platform's lyrics pass through, before
        // romaji and furigana are derived from the text. Each mark
        // becomes a space so the phrase break it marked survives.
        // Timed words keep their timings: a word that held only
        // punctuation becomes a gap word. Credit lines (「混音：…」)
        // are exempt — their text stays exactly as written.
        var inHeaderBlock = true
        lines = lines.map { line in
            let trimmed = line.text.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                if isCreditLine(line.text, inHeaderBlock: inHeaderBlock) { return line }
                inHeaderBlock = false
            }
            return spacingOutPunctuation(line)
        }

        // Readings are only meaningful for Japanese lyrics: fill the romaji
        // gaps the service left, annotate the kanji, and drop stray annotations on
        // everything else. Both are done here rather than in the view so a line
        // is analysed once per track instead of once per frame.
        if RomajiTranscriber.isJapanese(lines.map(\.text)) {
            for i in lines.indices {
                if lines[i].romaji == nil {
                    lines[i].romaji = RomajiTranscriber.transcribe(lines[i].text)
                }
                lines[i].furigana = Furigana.segments(for: lines[i].text)
            }
        } else {
            for i in lines.indices {
                lines[i].romaji = nil
            }
        }

        out.lines = lines
        return out
    }

    /// Spreads a line's time across its characters for a song without word
    /// timing of its own, so the karaoke wipe still runs: each Chinese,
    /// Japanese or Korean character is a word of its own, anything else
    /// splits on whitespace (the gap rides on the word before it), and 85 %
    /// of the line — singing takes most of it, not the pause before the next
    /// line — is shared out by letter count. Nil when there is nothing to
    /// sing, or no time to sing it in.
    static func spreadWords(_ text: String, from start: TimeInterval, to end: TimeInterval) -> [LyricWord]? {
        var units: [String] = []
        var current = ""
        func flush() {
            guard !current.isEmpty else { return }
            units.append(current)
            current = ""
        }
        for character in text {
            if character.isWhitespace {
                if current.isEmpty, let last = units.indices.last {
                    units[last].append(character)
                } else {
                    current.append(character)
                    if !current.allSatisfy(\.isWhitespace) { flush() }
                }
            } else if isCJK(character) {
                flush()
                units.append(String(character))
            } else {
                current.append(character)
            }
        }
        flush()

        let weights = units.map { $0.filter { $0.isLetter || $0.isNumber }.count }
        let total = weights.reduce(0, +)
        guard total > 0, end > start else { return nil }
        let span = (end - start) * 0.85
        var at = start
        var words: [LyricWord] = []
        for (unit, weight) in zip(units, weights) {
            let duration = span * Double(weight) / Double(total)
            words.append(LyricWord(text: unit, start: at, duration: duration))
            at += duration
        }
        return words
    }

    /// Chinese, Japanese and Korean characters are each sung as a word of
    /// their own.
    private static func isCJK(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        if Kana.isKanji(scalar) || Kana.isKana(scalar) { return true }
        switch scalar.value {
        case 0x1100...0x11FF,   // hangul jamo
             0x3130...0x318F,   // hangul compatibility jamo
             0xA960...0xA97F,   // hangul jamo extended-A
             0xAC00...0xD7AF,   // hangul syllables
             0xD7B0...0xD7FF:   // hangul jamo extended-B
            return true
        default:
            return false
        }
    }

    /// Punctuation spaced out of displayed lyric text: CJK marks,
    /// quotes and brackets, and the common ASCII marks.
    private static let lyricPunctuation = CharacterSet(charactersIn:
        "，。、；：？！·…—「」『』【】（）《》〈〉“”‘’" + ",.;:?!'\"()[]{}" + "～~・")

    /// Each punctuation mark becomes a space, so the phrase break
    /// it marked survives as a gap in the text.
    private static func replacingPunctuationWithSpace(from text: String) -> String {
        let scalars = Array(text.unicodeScalars)
        var result = ""
        result.reserveCapacity(text.count)
        for index in scalars.indices {
            let scalar = scalars[index]
            if lyricPunctuation.contains(scalar),
               !isContractionApostrophe(scalar, in: scalars, at: index) {
                result.append(" ")
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    /// An apostrophe — straight (') or curly (’) — sitting between
    /// two letters is part of a word, not punctuation: wasn't,
    /// it's, don't keep theirs exactly as written. Anywhere else
    /// (quoting a word, leading, trailing) it spaces out like
    /// every other mark.
    private static func isContractionApostrophe(_ scalar: Unicode.Scalar,
                                                in scalars: [Unicode.Scalar],
                                                at index: Int) -> Bool {
        guard scalar.value == 0x27 || scalar.value == 0x2019 else { return false }
        guard index > 0, index + 1 < scalars.count else { return false }
        return CharacterSet.letters.contains(scalars[index - 1])
            && CharacterSet.letters.contains(scalars[index + 1])
    }

    /// Runs of spaces squeezed to a single space; a space at either
    /// end is kept (trimming a whole line happens at the line level).
    private static func collapsingSpaceRuns(in text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        var lastWasSpace = false
        for character in text {
            if character == " " {
                if lastWasSpace { continue }
                lastWasSpace = true
            } else {
                lastWasSpace = false
            }
            result.append(character)
        }
        return result
    }

    /// Staff-credit roles named in the header lines of a song
    /// (lyrics, arrangement, mixing, the video artist…).
    private static let creditKeywords = [
        "作词", "作曲", "编曲", "混音", "制作", "监制", "出品", "和声",
        "录音", "母带", "视频", "绘图", "题字", "策划", "文案", "海报",
        "封面", "吉他", "贝斯", "鼓", "笛子", "二胡", "古筝", "琵琶",
        "弦乐", "合成器", "编写", "Vocal", "OP", "SP",
    ]

    /// A credit line — “混音：_Cuttlefish” — keeps its text exactly
    /// as written, colon included: spacing its punctuation out
    /// would glue the label and the name together. A line counts as
    /// a credit when the label before its colon is short (≤ 10
    /// characters) and names a credit role; in the header block —
    /// before the first real lyric line — any short-label colon
    /// line counts.
    private static func isCreditLine(_ text: String, inHeaderBlock: Bool) -> Bool {
        guard let colon = text.firstIndex(where: { $0 == "：" || $0 == ":" }) else { return false }
        let label = String(text[..<colon])
        guard !label.isEmpty, label.count <= 10 else { return false }
        if creditKeywords.contains(where: { label.contains($0) }) { return true }
        return inHeaderBlock
    }

    /// Punctuation spaced out, whitespace runs collapsed to single
    /// spaces and the ends trimmed — for untimed text (a line without
    /// word timings, a translation, a romaji line).
    private static func cleanedLyricText(_ text: String) -> String {
        replacingPunctuationWithSpace(from: text)
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func cleanedOrNil(_ text: String?) -> String? {
        guard let text else { return nil }
        let cleaned = cleanedLyricText(text)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func spacingOutPunctuation(_ line: LyricLine) -> LyricLine {
        var words = line.words
        var text = line.text
        if let timedWords = line.words {
            var kept: [LyricWord] = []
            for word in timedWords {
                let spaced = collapsingSpaceRuns(in: replacingPunctuationWithSpace(from: word.text))
                if spaced.isEmpty { continue }
                if spaced.allSatisfy(\.isWhitespace) {
                    // A word that held only punctuation becomes a gap
                    // word, so its timing and the visual break both
                    // survive; it merges into an adjacent gap, and a
                    // leading gap is trimmed away.
                    guard let last = kept.last, !last.text.hasSuffix(" ") else { continue }
                    kept.append(word.replacingText(" "))
                } else {
                    var wordText = spaced
                    if kept.last?.text.hasSuffix(" ") == true, wordText.hasPrefix(" ") {
                        wordText = String(wordText.dropFirst())
                    }
                    kept.append(word.replacingText(wordText))
                }
            }
            // The line's text starts and ends with a sung word: no
            // trailing gap word, no stray space at either end.
            while let last = kept.last, last.text.allSatisfy(\.isWhitespace) { kept.removeLast() }
            if let last = kept.last, last.text.hasSuffix(" ") {
                kept[kept.count - 1] = last.replacingText(String(last.text.dropLast()))
            }
            if let first = kept.first, first.text.hasPrefix(" ") {
                kept[0] = first.replacingText(String(first.text.dropFirst()))
            }
            words = kept
            text = kept.map(\.text).joined()
        } else {
            text = cleanedLyricText(line.text)
        }
        return LyricLine(
            id: line.id, time: line.time, end: line.end, text: text,
            translation: cleanedOrNil(line.translation),
            romaji: cleanedOrNil(line.romaji),
            furigana: line.furigana, words: words
        )
    }

    private static func trimmingTrailingWhitespace(_ text: String) -> String {
        var trimmed = Substring(text)
        while let last = trimmed.last, last.isWhitespace { trimmed.removeLast() }
        return String(trimmed)
    }
}
