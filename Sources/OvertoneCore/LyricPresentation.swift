import Foundation

enum LyricTypeface: String, CaseIterable, Identifiable {
    case theme, serif, sans, rounded, monospaced

    var id: Self { self }

    var title: String {
        switch self {
        case .theme: "Шрифт темы"
        case .serif: "С засечками"
        case .sans: "Без засечек"
        case .rounded: "Скруглённый"
        case .monospaced: "Моноширинный"
        }
    }
}

enum LyricStyle: String, CaseIterable, Identifiable {
    case nocturne, chorus, cascade, solo, runningOrder, callAndResponse
    case swell, downbeat, tide, typewriter, fold
    case reflection, orbit, aperture, projector, constellation, wideAngle
    case afterimage, parallax, terraces, refraction, horizon
    case letterpress, linerNotes, highlighter, broadside, telegram
    case storyboard, dialogue, marquee, contactSheet

    var id: Self { self }

    static func restore(_ value: String?) -> Self {
        value.flatMap(Self.init(rawValue:)) ?? .nocturne
    }

    var title: String {
        switch self {
        case .nocturne: "Ноктюрн"
        case .chorus: "Хор"
        case .cascade: "Каскад"
        case .solo: "Соло"
        case .runningOrder: "Партитура"
        case .callAndResponse: "Перекличка"
        case .swell: "Размах"
        case .downbeat: "Удар"
        case .tide: "Прилив"
        case .typewriter: "Машинка"
        case .fold: "Сгиб"
        case .reflection: "Отражение"
        case .orbit: "Орбита"
        case .aperture: "Диафрагма"
        case .projector: "Проектор"
        case .constellation: "Созвездие"
        case .wideAngle: "Широкий угол"
        case .afterimage: "Послесвечение"
        case .parallax: "Параллакс"
        case .terraces: "Террасы"
        case .refraction: "Призма"
        case .horizon: "Горизонт"
        case .letterpress: "Высокая печать"
        case .linerNotes: "Вкладыш"
        case .highlighter: "Маркер"
        case .broadside: "Афиша"
        case .telegram: "Телеграмма"
        case .storyboard: "Раскадровка"
        case .dialogue: "Диалог"
        case .marquee: "Табло"
        case .contactSheet: "Фотоплёнка"
        }
    }
}

enum LyricStyleGroup: String, CaseIterable, Identifiable {
    case typography, motion, optics, depth, print, scenes

    var id: Self { self }

    var title: String {
        switch self {
        case .typography: "Типографика"
        case .motion: "Движение"
        case .optics: "Свет и оптика"
        case .depth: "Глубина"
        case .print: "Бумага"
        case .scenes: "Сцены"
        }
    }

    var styles: [LyricStyle] {
        switch self {
        case .typography: [.nocturne, .chorus, .cascade, .solo, .runningOrder, .callAndResponse]
        case .motion: [.swell, .downbeat, .tide, .typewriter, .fold]
        case .optics: [.reflection, .orbit, .aperture, .projector, .constellation, .wideAngle]
        case .depth: [.afterimage, .parallax, .terraces, .refraction, .horizon]
        case .print: [.letterpress, .linerNotes, .highlighter, .broadside, .telegram]
        case .scenes: [.storyboard, .dialogue, .marquee, .contactSheet]
        }
    }
}

struct LyricFrame {
    let position: Double
    let active: LyricLine?
    let previous: LyricLine?
    let upcoming: LyricLine?
    let currentWordIndex: Int?
    let currentWord: LyricWord?
    let wordProgress: Double
    let lineProgress: Double

    init(sheet: LyricSheet, position: Double) {
        let time = position.isFinite ? max(0, position) : 0
        self.position = time
        let lines = sheet.lines
        let boundary = sheet.firstIndex(after: time)
        let activeIndex = sheet.activeIndex(at: time).flatMap { lines[$0].text.isEmpty ? nil : $0 }
        let active = activeIndex.map { lines[$0] }
        self.active = active
        previous = lines[..<(activeIndex ?? boundary)].last { !$0.text.isEmpty }
        upcoming = lines[boundary...].first { !$0.text.isEmpty }
        currentWordIndex = active?.words.lastIndex { $0.start <= time && time < $0.end }
        currentWord = currentWordIndex.flatMap { active?.words[$0] }
        wordProgress = currentWord?.progress(at: time) ?? 0
        if let activeIndex, let active {
            let end = active.end ?? lines.dropFirst(activeIndex + 1).first?.start
                ?? active.words.last?.end ?? active.start + 4
            lineProgress = min(1, (time - active.start) / max(0.01, end - active.start))
        } else {
            lineProgress = 0
        }
    }
}
