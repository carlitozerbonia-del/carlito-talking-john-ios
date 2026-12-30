import SwiftUI

struct SnowflakeItem {
    var x: CGFloat
    var y: CGFloat
    var speed: CGFloat
    var radius: CGFloat
    var phase: CGFloat
}

struct FxParticleItem {
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var size: CGFloat
    var life: CGFloat = 1.0
    var color: Color
    var isHeart: Bool
}

struct DropGameItem {
    var xNorm: CGFloat
    var y: CGFloat
    var speed: CGFloat
    var isPepper: Bool
}

struct ContentView: View {
    @StateObject private var audio = AudioEngineManager()

    @State private var editionIdx: Int = 0
    @State private var gameMode: Bool = false

    @State private var reactionType: String = ""
    @State private var reactionTimer: CGFloat = 0
    @State private var lookX: CGFloat = 0
    @State private var lookY: CGFloat = 0

    @State private var snow: [SnowflakeItem] = []
    @State private var fx: [FxParticleItem] = []
    @State private var drops: [DropGameItem] = []

    @State private var dogGameX: CGFloat = 0.5
    @State private var gameScore: Int = 0
    @State private var gameBest: Int = UserDefaults.standard.integer(forKey: "carlito_john_best")
    @State private var gameLives: Int = 3
    @State private var gameOver: Bool = false
    @State private var spawnTimer: CGFloat = 0.4

    @State private var lastDragPos: CGPoint?
    @State private var dragAccum: CGFloat = 0
    @State private var lastPetSfxTime: Date = .distantPast
    @State private var lastFrameDate: Date = Date()

    private let editionLabels = [
        "EDITION: SNOW LIMITED",
        "EDITION: OLD JOHN",
        "EDITION: MODERN",
        "EDITION: DISCO PARTY"
    ]

    private var editionColor: Color {
        switch editionIdx {
        case 0: return Color(red: 0.22, green: 0.74, blue: 0.97)
        case 1: return Color(red: 0.85, green: 0.47, blue: 0.02)
        case 2: return Color(red: 0.61, green: 0.36, blue: 0.90)
        default: return Color(red: 0.93, green: 0.28, blue: 0.60)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top HUD
            HStack {
                Text("CARLITO TALKING JOHN")
                    .font(.system(size: 14.5, weight: .heavy))
                    .foregroundColor(Color(red: 0.0, green: 0.96, blue: 0.83))
                Spacer()
                Button(action: { audio.cyclePitch() }) {
                    Text(audio.pitchLabels[audio.pitchIndex])
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(red: 0.03, green: 0.04, blue: 0.08))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color(red: 1.0, green: 0.89, blue: 0.25))
                        .cornerRadius(6)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color(red: 0.055, green: 0.086, blue: 0.16))

            // Edition + Mini-Game Bar
            HStack(spacing: 8) {
                Button(action: { cycleEdition() }) {
                    Text(editionLabels[editionIdx])
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(editionIdx == 0 ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(editionColor)
                        .cornerRadius(6)
                }
                .layoutPriority(1.3)

                Button(action: { toggleGame() }) {
                    Text(gameMode ? "EXIT GAME" : "GAME: CATCH")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(gameMode ? Color.red : Color.green)
                        .cornerRadius(6)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(red: 0.043, green: 0.067, blue: 0.133))

            // Status Strip
            Text(audio.statusText)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color(red: 0.80, green: 0.84, blue: 0.88))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Color(red: 0.067, green: 0.106, blue: 0.20))

            // Interactive Dog & Mini-Game Canvas
            GeometryReader { geo in
                TimelineView(.animation) { timeline in
                    Canvas { context, size in
                        drawScene(context: &context, size: size, date: timeline.date)
                    }
                    .onChange(of: timeline.date) { newDate in
                        stepSimulation(size: geo.size, date: newDate)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            handleTouch(location: value.location, size: geo.size, isStart: lastDragPos == nil)
                        }
                        .onEnded { _ in
                            lastDragPos = nil
                            dragAccum = 0
                        }
                )
            }

            // Bottom Controls
            VStack(spacing: 7) {
                Button(action: {
                    if gameMode {
                        toggleGame()
                    } else {
                        audio.toggleAutoListen()
                    }
                }) {
                    Text(audio.autoListenEnabled ? "AUTO-LISTEN: ON (3 MIN MAX)" : "AUTO-LISTEN: OFF (TAP TO START)")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(audio.autoListenEnabled ? Color(red: 0.03, green: 0.04, blue: 0.08) : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(audio.autoListenEnabled ? Color(red: 0.0, green: 0.96, blue: 0.83) : Color(red: 0.20, green: 0.25, blue: 0.36))
                        .cornerRadius(8)
                }

                HStack(spacing: 6) {
                    sfxButton("BONE", Color(red: 0.96, green: 0.62, blue: 0.04)) {
                        triggerReaction("bone", "YUM! HAPPY JOHN!")
                        audio.playChomp()
                    }
                    sfxButton("PEPPER", Color(red: 0.94, green: 0.27, blue: 0.27)) {
                        triggerReaction("fire", "HOT! SPICY FIRE!!")
                        audio.playYelp()
                    }
                    sfxButton("SNOW", Color(red: 0.01, green: 0.52, blue: 0.78)) {
                        triggerReaction("snowball", "SPLAT! SNOWBALL FIGHT!")
                        audio.playSnowSplat()
                    }
                    sfxButton("DANCE", Color(red: 0.66, green: 0.33, blue: 0.97)) {
                        triggerReaction("dance", "PARTY TIME! GROOVY JOHN!")
                        audio.playDiscoBeat()
                    }
                }

                HStack(spacing: 6) {
                    sfxButton("BARK", Color(red: 0.0, green: 0.73, blue: 0.98)) {
                        triggerReaction("bark", "WOOF! WOOF!")
                        audio.playBark()
                    }
                    sfxButton("HOWL", Color(red: 0.61, green: 0.36, blue: 0.90)) {
                        triggerReaction("bark", "AWOOOOO!!")
                        audio.playHowl()
                    }
                    sfxButton("BURP", Color(red: 0.06, green: 0.73, blue: 0.51)) {
                        triggerReaction("burp", "BURRRP! TOO MANY BONES!")
                        audio.playBurp()
                    }
                    sfxButton("FART", Color(red: 0.13, green: 0.77, blue: 0.37)) {
                        triggerReaction("dizzy", "WHOOPS! EXCUSE ME!")
                        audio.playFart()
                    }
                }
            }
            .padding(10)
            .background(Color(red: 0.055, green: 0.086, blue: 0.16))
        }
        .background(Color(red: 0.031, green: 0.051, blue: 0.102).ignoresSafeArea())
        .onAppear {
            audio.onSelfTalk = { type, msg in
                triggerReaction(type, msg)
            }
        }
    }

    private func sfxButton(_ title: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(color)
                .cornerRadius(6)
        }
    }

    private func cycleEdition() {
        editionIdx = (editionIdx + 1) % editionLabels.count
        switch editionIdx {
        case 0: triggerReaction("snowball", "SNOW LIMITED EDITION! Brrr!")
        case 1: triggerReaction("bark", "OLD TALKING JOHN CLASSIC!")
        case 2: triggerReaction("giggle", "MODERN CARLITO JOHN!")
        default:
            triggerReaction("dance", "DISCO PARTY EDITION! YEAH!")
            audio.playDiscoBeat()
        }
    }

    private func toggleGame() {
        gameMode.toggle()
        audio.setGamePaused(gameMode)
        if gameMode {
            startMiniGame()
        } else {
            drops.removeAll()
            gameOver = false
        }
    }

    private func startMiniGame() {
        drops.removeAll()
        gameScore = 0
        gameLives = 3
        spawnTimer = 0.4
        dogGameX = 0.5
        gameOver = false
        reactionType = ""
        reactionTimer = 0
    }

    private func triggerReaction(_ type: String, _ msg: String) {
        reactionType = type
        reactionTimer = (type == "dance") ? 2.2 : 1.5
        audio.statusText = msg

        let color: Color
        switch type {
        case "fire": color = .red
        case "bone": color = .yellow
        case "snowball": color = Color(red: 0.88, green: 0.95, blue: 1.0)
        case "dance", "giggle": color = .pink
        case "pet": color = Color(red: 0.98, green: 0.44, blue: 0.52)
        default: color = Color(red: 0.0, green: 0.96, blue: 0.83)
        }

        let count = (type == "pet") ? 6 : 14
        for _ in 0..<count {
            let a = CGFloat.random(in: 0...(2 * .pi))
            let spd = CGFloat.random(in: 80...220)
            fx.append(FxParticleItem(
                x: gameMode ? dogGameX * 360 : 180,
                y: gameMode ? 320 : 220,
                vx: cos(a) * spd,
                vy: sin(a) * spd,
                size: CGFloat.random(in: 5...10),
                color: color,
                isHeart: (type == "pet" || type == "dance")
            ))
        }
    }

    private func handleTouch(location: CGPoint, size: CGSize, isStart: Bool) {
        guard size.width > 0, size.height > 0 else { return }

        if gameMode {
            if gameOver && isStart {
                startMiniGame()
                audio.statusText = "BONE CATCH: Drag John left/right! Avoid peppers!"
                return
            }
            dogGameX = max(0.14, min(0.86, location.x / size.width))
            lastDragPos = location
            return
        }

        lookX = max(-1, min(1, (location.x - size.width * 0.5) / (size.width * 0.35)))
        lookY = max(-1, min(1, (location.y - size.height * 0.45) / (size.height * 0.35)))

        if isStart {
            lastDragPos = location
            dragAccum = 0
            let ny = location.y / size.height
            let dxCenter = abs(location.x - size.width * 0.5)
            if ny < 0.36 {
                triggerReaction("dizzy", "BONK! JOHN IS DIZZY!")
                audio.playYelp()
            } else if ny < 0.56 && dxCenter > size.width * 0.24 {
                triggerReaction("ear", "HEY! DON'T PULL MY EAR!")
                audio.playSqueak()
            } else if ny < 0.55 {
                triggerReaction("bark", "BOOP! WOOF!")
                audio.playBark()
            } else if ny <= 0.74 {
                triggerReaction("giggle", "HEHE! BELLY TICKLE!")
                audio.playSqueak()
            } else {
                triggerReaction("paw", "OUCH! MY PAW!")
                audio.playYelp()
            }
        } else if let prev = lastDragPos {
            let d = hypot(location.x - prev.x, location.y - prev.y)
            dragAccum += d
            lastDragPos = location
            if dragAccum > 55 {
                dragAccum = 0
                triggerReaction("pet", "PURR... JOHN LOVES PETS!")
                if Date().timeIntervalSince(lastPetSfxTime) > 0.9 {
                    lastPetSfxTime = Date()
                    audio.playSqueak()
                }
            }
        }
    }

    private func stepSimulation(size: CGSize, date: Date) {
        let dt = CGFloat(min(0.035, max(0.001, date.timeIntervalSince(lastFrameDate))))
        lastFrameDate = date

        if reactionTimer > 0 {
            reactionTimer -= dt
            if reactionTimer <= 0 { reactionType = "" }
        }

        for i in fx.indices.reversed() {
            fx[i].x += fx[i].vx * dt
            fx[i].y += fx[i].vy * dt
            fx[i].life -= dt * 1.35
            if fx[i].life <= 0 { fx.remove(at: i) }
        }

        if snow.isEmpty && size.width > 0 && size.height > 0 {
            for _ in 0..<45 {
                snow.append(SnowflakeItem(
                    x: CGFloat.random(in: 0...size.width),
                    y: CGFloat.random(in: 0...size.height),
                    speed: CGFloat.random(in: 45...135),
                    radius: CGFloat.random(in: 2.5...5.5),
                    phase: CGFloat.random(in: 0...6.28)
                ))
            }
        }
        let t = CGFloat(date.timeIntervalSinceReferenceDate)
        for i in snow.indices {
            snow[i].y += snow[i].speed * dt
            snow[i].x += sin(t * 1.5 + snow[i].phase) * 22 * dt
            if snow[i].y > size.height {
                snow[i].y = -8
                snow[i].x = CGFloat.random(in: 0...max(1, size.width))
            }
        }

        if gameMode && !gameOver && size.width > 0 && size.height > 0 {
            spawnTimer -= dt
            if spawnTimer <= 0 {
                spawnTimer = max(0.38, 0.92 - CGFloat(gameScore) * 0.002)
                let isPep = Float.random(in: 0...1) < 0.30
                drops.append(DropGameItem(
                    xNorm: CGFloat.random(in: 0.10...0.90),
                    y: -20,
                    speed: (180 + min(220, CGFloat(gameScore) * 1.2)) * (size.height / 600),
                    isPepper: isPep
                ))
            }

            let cx = size.width * dogGameX
            let r = min(size.width, size.height) * 0.145
            let cy = size.height * 0.74

            for i in drops.indices.reversed() {
                drops[i].y += drops[i].speed * dt
                let dx = drops[i].xNorm * size.width - cx
                let dy = drops[i].y - (cy - r * 0.1)
                if hypot(dx, dy) < r * 1.15 {
                    if drops[i].isPepper {
                        gameLives -= 1
                        triggerReaction("fire", "OUCH! SPICY PEPPER! Lives: \(gameLives)")
                        audio.playYelp()
                        if gameLives <= 0 {
                            gameOver = true
                            audio.statusText = "GAME OVER! Score: \(gameScore) | Tap to retry!"
                        }
                    } else {
                        gameScore += 10
                        if gameScore > gameBest {
                            gameBest = gameScore
                            UserDefaults.standard.set(gameBest, forKey: "carlito_john_best")
                        }
                        triggerReaction("bone", "NICE CATCH! Score: \(gameScore)")
                        audio.playChomp()
                    }
                    drops.remove(at: i)
                } else if drops[i].y > size.height + 40 {
                    drops.remove(at: i)
                }
            }
        }
    }

    private func drawScene(context: inout GraphicsContext, size: CGSize, date: Date) {
        let w = size.width
        let h = size.height
        let animTime = CGFloat(date.timeIntervalSinceReferenceDate)

        // Backdrop by edition
        if editionIdx == 0 {
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h * 0.72)),
                         with: .linearGradient(Gradient(colors: [Color(red: 0.04, green: 0.11, blue: 0.23), Color(red: 0.11, green: 0.31, blue: 0.54)]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.72)))
            context.fill(Path(CGRect(x: 0, y: h * 0.71, width: w, height: h * 0.29)),
                         with: .color(Color(red: 0.88, green: 0.95, blue: 1.0)))
        } else if editionIdx == 1 {
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h * 0.72)),
                         with: .linearGradient(Gradient(colors: [Color(red: 0.23, green: 0.16, blue: 0.09), Color(red: 0.42, green: 0.27, blue: 0.14)]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.72)))
            context.fill(Path(CGRect(x: 0, y: h * 0.71, width: w, height: h * 0.29)),
                         with: .color(Color(red: 0.36, green: 0.23, blue: 0.12)))
        } else if editionIdx == 2 {
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h * 0.72)),
                         with: .linearGradient(Gradient(colors: [Color(red: 0.04, green: 0.08, blue: 0.17), Color(red: 0.09, green: 0.14, blue: 0.28)]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.72)))
            context.fill(Path(CGRect(x: 0, y: h * 0.71, width: w, height: h * 0.29)),
                         with: .color(Color(red: 0.06, green: 0.10, blue: 0.20)))
        } else {
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h * 0.72)),
                         with: .linearGradient(Gradient(colors: [Color(red: 0.10, green: 0.02, blue: 0.20), Color(red: 0.23, green: 0.03, blue: 0.39)]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.72)))
            context.fill(Path(CGRect(x: 0, y: h * 0.71, width: w, height: h * 0.29)),
                         with: .color(Color(red: 0.12, green: 0.04, blue: 0.21)))

            // Disco spotlights
            let sweep1 = sin(animTime * 2.2) * w * 0.25
            let sweep2 = cos(animTime * 2.5) * w * 0.25
            var b1 = Path()
            b1.move(to: CGPoint(x: w * 0.5, y: 20))
            b1.addLine(to: CGPoint(x: w * 0.2 + sweep1, y: h * 0.75))
            b1.addLine(to: CGPoint(x: w * 0.5 + sweep1, y: h * 0.75))
            b1.closeSubpath()
            context.fill(b1, with: .color(Color.pink.opacity(0.22)))

            var b2 = Path()
            b2.move(to: CGPoint(x: w * 0.5, y: 20))
            b2.addLine(to: CGPoint(x: w * 0.5 + sweep2, y: h * 0.75))
            b2.addLine(to: CGPoint(x: w * 0.8 + sweep2, y: h * 0.75))
            b2.closeSubpath()
            context.fill(b2, with: .color(Color.cyan.opacity(0.22)))

            // Disco ball
            var cord = Path()
            cord.move(to: CGPoint(x: w * 0.5, y: 0))
            cord.addLine(to: CGPoint(x: w * 0.5, y: 36))
            context.stroke(cord, with: .color(.gray), lineWidth: 2)
            context.fill(Path(ellipseIn: CGRect(x: w * 0.5 - 18, y: 34, width: 36, height: 36)),
                         with: .radialGradient(Gradient(colors: [.white, .gray]), center: CGPoint(x: w * 0.5 - 6, y: 46), startRadius: 2, endRadius: 22))
        }

        // Mic level bar
        if audio.autoListenEnabled && !gameMode {
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: 4)), with: .color(Color.white.opacity(0.12)))
            context.fill(Path(CGRect(x: 0, y: 0, width: w * CGFloat(audio.micMeter), height: 4)),
                         with: .color(audio.micMeter > 0.27 ? Color(red: 0, green: 0.96, blue: 0.83) : .cyan))
        }

        // Edition watermark
        if !gameMode {
            let tag = editionIdx == 0 ? "LIMITED SNOW EDITION"
                    : (editionIdx == 1 ? "OLD JOHN CLASSIC"
                    : (editionIdx == 2 ? "MODERN EDITION" : "DISCO PARTY EDITION"))
            context.draw(Text(tag).font(.system(size: 13, weight: .bold)).foregroundColor(editionColor),
                         at: CGPoint(x: w * 0.5, y: 24))
        }

        let breathe = sin(animTime * 2.6) * 3
        var cx = gameMode ? (w * dogGameX) : (w * 0.5)
        var cy = gameMode ? (h * 0.74) : (h * 0.49 + breathe)
        let r = min(w, h) * (gameMode ? 0.145 : 0.24)

        if reactionType == "dance" || (editionIdx == 3 && !gameMode) {
            cy -= abs(sin(animTime * 9)) * 10
            cx += sin(animTime * 4.5) * 7
        } else if reactionType == "paw" {
            cy -= sin(min(1, reactionTimer / 1.5) * .pi) * 24
        } else if reactionType == "snowball" || reactionType == "fire" {
            cx += sin(animTime * 42) * 5
        } else if reactionType == "dizzy" {
            cx += sin(animTime * 11) * 7
        }

        // Shadow
        context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.95, y: cy + r * 1.38, width: r * 1.9, height: r * 0.24)),
                     with: .color(Color.black.opacity(0.42)))

        let bodyLight: Color = editionIdx == 0 ? Color(red: 0.99, green: 0.83, blue: 0.30)
                : (editionIdx == 1 ? Color(red: 0.76, green: 0.47, blue: 0.20)
                : (editionIdx == 3 ? Color(red: 0.96, green: 0.45, blue: 0.71) : Color(red: 0.96, green: 0.62, blue: 0.04)))
        let bodyDark: Color = editionIdx == 0 ? Color(red: 0.71, green: 0.33, blue: 0.04)
                : (editionIdx == 1 ? Color(red: 0.47, green: 0.21, blue: 0.06)
                : (editionIdx == 3 ? Color(red: 0.62, green: 0.09, blue: 0.30) : Color(red: 0.57, green: 0.25, blue: 0.05)))

        // Wagging tail
        let wagSpeed: CGFloat = (reactionType == "giggle" || reactionType == "dance" || reactionType == "pet") ? 18 : 7
        let wag = sin(animTime * wagSpeed) * 18
        var tail = Path()
        tail.move(to: CGPoint(x: cx + r * 0.52, y: cy + r * 0.92))
        tail.addLine(to: CGPoint(x: cx + r * 1.15, y: cy + r * 0.45 + wag))
        context.stroke(tail, with: .color(bodyDark), style: StrokeStyle(lineWidth: r * 0.16, lineCap: .round))

        // Body
        let bodyRect = CGRect(x: cx - r * 0.70, y: cy + r * 0.35, width: r * 1.40, height: r * 1.11)
        context.fill(Path(roundedRect: bodyRect, cornerRadius: r * 0.46),
                     with: .radialGradient(Gradient(colors: [bodyLight, bodyDark]), center: CGPoint(x: cx - r * 0.2, y: cy + r * 0.65), startRadius: 5, endRadius: r * 1.1))

        context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.39, y: cy + r * 0.56, width: r * 0.78, height: r * 0.76)),
                     with: .color(editionIdx == 0 ? .white : Color(red: 1.0, green: 0.95, blue: 0.78)))

        // Paws
        context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.62, y: cy + r * 1.26, width: r * 0.44, height: r * 0.28)), with: .color(bodyLight))
        context.fill(Path(ellipseIn: CGRect(x: cx + r * 0.18, y: cy + r * 1.26, width: r * 0.44, height: r * 0.28)), with: .color(bodyLight))

        // Scarf / Collar
        if editionIdx == 0 {
            context.fill(Path(roundedRect: CGRect(x: cx - r * 0.62, y: cy + r * 0.32, width: r * 1.24, height: r * 0.24), cornerRadius: 10), with: .color(.red))
            context.fill(Path(roundedRect: CGRect(x: cx + r * 0.14, y: cy + r * 0.48, width: r * 0.30, height: r * 0.48), cornerRadius: 8), with: .color(.red))
        } else {
            let collarColor: Color = editionIdx == 1 ? .red : (editionIdx == 3 ? .yellow : Color(red: 0, green: 0.96, blue: 0.83))
            context.fill(Path(roundedRect: CGRect(x: cx - r * 0.54, y: cy + r * 0.34, width: r * 1.08, height: r * 0.16), cornerRadius: 8), with: .color(collarColor))
            context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.12, y: cy + r * 0.44, width: r * 0.24, height: r * 0.24)), with: .color(editionIdx == 3 ? .cyan : .yellow))
        }

        // Ears
        let earPerk = CGFloat(audio.micMeter) * 14
        let earWiggle = (reactionType == "ear") ? sin(animTime * 28) * 18 : 0
        let bounce = sin(animTime * 4) * 5 - earPerk + earWiggle
        var lEar = Path()
        lEar.move(to: CGPoint(x: cx - r * 0.76, y: cy - r * 0.48))
        lEar.addLine(to: CGPoint(x: cx - r * 1.30, y: cy + r * 0.28 + bounce))
        lEar.addLine(to: CGPoint(x: cx - r * 0.78, y: cy + r * 0.38))
        lEar.closeSubpath()
        context.fill(lEar, with: .color(bodyDark))

        var rEar = Path()
        rEar.move(to: CGPoint(x: cx + r * 0.76, y: cy - r * 0.48))
        rEar.addLine(to: CGPoint(x: cx + r * 1.30, y: cy + r * 0.28 + bounce))
        rEar.addLine(to: CGPoint(x: cx + r * 0.78, y: cy + r * 0.38))
        rEar.closeSubpath()
        context.fill(rEar, with: .color(bodyDark))

        // Head
        let headLight: Color = (reactionType == "fire") ? Color(red: 0.97, green: 0.44, blue: 0.44) : bodyLight
        let headDark: Color = (reactionType == "fire") ? Color(red: 0.60, green: 0.11, blue: 0.11) : bodyDark
        context.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r * 1.15, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(colors: [headLight, headDark]), center: CGPoint(x: cx - r * 0.25, y: cy - r * 0.45), startRadius: 5, endRadius: r * 1.25))

        // Snow Beanie
        if editionIdx == 0 {
            var hat = Path()
            hat.addArc(center: CGPoint(x: cx, y: cy - r * 0.89), radius: r * 0.84, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            hat.closeSubpath()
            context.fill(hat, with: .color(.red))
            context.fill(Path(roundedRect: CGRect(x: cx - r * 0.90, y: cy - r * 0.95, width: r * 1.80, height: r * 0.20), cornerRadius: 8), with: .color(.white))
            context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.18, y: cy - r * 1.82, width: r * 0.36, height: r * 0.36)), with: .color(.white))
        }

        // Muzzle
        context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.60, y: cy - r * 0.05, width: r * 1.20, height: r * 0.72)),
                     with: .color(editionIdx == 0 ? .white : Color(red: 1.0, green: 0.95, blue: 0.78)))

        // Eyes or Sunglasses
        let eyeY = cy - r * 0.35
        let eyeDx = r * 0.38
        let eyeScale: CGFloat = (editionIdx == 1) ? 1.22 : 1.0
        if editionIdx == 3 {
            context.fill(Path(roundedRect: CGRect(x: cx - eyeDx - r * 0.26, y: eyeY - r * 0.16, width: r * 0.52, height: r * 0.32), cornerRadius: 7), with: .color(.black))
            context.fill(Path(roundedRect: CGRect(x: cx + eyeDx - r * 0.26, y: eyeY - r * 0.16, width: r * 0.52, height: r * 0.32), cornerRadius: 7), with: .color(.black))
            var bridge = Path()
            bridge.move(to: CGPoint(x: cx - eyeDx + r * 0.24, y: eyeY))
            bridge.addLine(to: CGPoint(x: cx + eyeDx - r * 0.24, y: eyeY))
            context.stroke(bridge, with: .color(.black), lineWidth: 3)
        } else {
            let er = r * 0.20 * eyeScale
            context.fill(Path(ellipseIn: CGRect(x: cx - eyeDx - er, y: eyeY - er, width: er * 2, height: er * 2)), with: .color(.white))
            context.fill(Path(ellipseIn: CGRect(x: cx + eyeDx - er, y: eyeY - er, width: er * 2, height: er * 2)), with: .color(.white))
            let pr = r * 0.11
            context.fill(Path(ellipseIn: CGRect(x: cx - eyeDx + lookX * 5 - pr, y: eyeY + lookY * 5 - pr, width: pr * 2, height: pr * 2)), with: .color(.black))
            context.fill(Path(ellipseIn: CGRect(x: cx + eyeDx + lookX * 5 - pr, y: eyeY + lookY * 5 - pr, width: pr * 2, height: pr * 2)), with: .color(.black))
        }

        // Nose
        context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.19, y: cy - r * 0.03, width: r * 0.38, height: r * 0.21)), with: .color(.black))

        // Mouth
        let openAmt = max(CGFloat(audio.mouthOpen), reactionTimer > 0 ? 0.55 : 0.08)
        let mH = r * (0.08 + openAmt * 0.34)
        context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.28, y: cy + r * 0.26, width: r * 0.56, height: mH)),
                     with: .color(Color(red: 0.50, green: 0.11, blue: 0.11)))
        if openAmt > 0.25 {
            context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.16, y: cy + r * 0.26 + mH * 0.55, width: r * 0.32, height: mH * 0.45 + 6)),
                         with: .color(.pink))
        }

        // Special Overlays (Fire, Dizzy, Snowball)
        if reactionType == "fire" {
            let flicker = sin(animTime * 35) * 10
            var flame = Path()
            flame.move(to: CGPoint(x: cx - r * 0.20, y: cy + r * 0.42))
            flame.addLine(to: CGPoint(x: cx + r * 0.20, y: cy + r * 0.42))
            flame.addLine(to: CGPoint(x: cx + flicker, y: cy + r * 1.45))
            flame.closeSubpath()
            context.fill(flame, with: .color(Color.red.opacity(0.85)))
        } else if reactionType == "dizzy" {
            for i in 0..<3 {
                let a = animTime * 5 + CGFloat(i) * (.pi * 2 / 3)
                let sx = cx + cos(a) * r * 0.72
                let sy = cy - r * 1.25 + sin(a) * r * 0.18
                context.fill(Path(ellipseIn: CGRect(x: sx - 6, y: sy - 6, width: 12, height: 12)), with: .color(.yellow))
            }
        } else if reactionType == "snowball" {
            context.fill(Path(ellipseIn: CGRect(x: cx - r * 0.45, y: cy - r * 0.15, width: r * 0.42, height: r * 0.42)), with: .color(.white.opacity(0.85)))
        }

        // Falling Mini-Game Items & HUD
        if gameMode {
            for d in drops {
                let dx = d.xNorm * w
                let dy = d.y
                if d.isPepper {
                    context.fill(Path(ellipseIn: CGRect(x: dx - 11, y: dy - 16, width: 22, height: 32)), with: .color(.red))
                    context.fill(Path(CGRect(x: dx - 3, y: dy - 22, width: 6, height: 9)), with: .color(.green))
                } else {
                    context.fill(Path(roundedRect: CGRect(x: dx - 16, y: dy - 6, width: 32, height: 12), cornerRadius: 4), with: .color(.yellow))
                }
            }
            context.draw(Text("SCORE: \(gameScore)  BEST: \(gameBest)").font(.system(size: 14, weight: .bold)).foregroundColor(.yellow),
                         at: CGPoint(x: 110, y: 24))
            let hearts = String(repeating: "♥ ", count: max(0, gameLives))
            context.draw(Text(hearts).font(.system(size: 16, weight: .bold)).foregroundColor(.pink),
                         at: CGPoint(x: w - 45, y: 24))

            if gameOver {
                context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(Color.black.opacity(0.70)))
                context.draw(Text("GAME OVER!").font(.system(size: 28, weight: .heavy)).foregroundColor(.red), at: CGPoint(x: w * 0.5, y: h * 0.42))
                context.draw(Text("SCORE: \(gameScore)   BEST: \(gameBest)").font(.system(size: 18, weight: .bold)).foregroundColor(.white), at: CGPoint(x: w * 0.5, y: h * 0.50))
                context.draw(Text("TAP TO PLAY AGAIN").font(.system(size: 16, weight: .bold)).foregroundColor(Color(red: 0, green: 0.96, blue: 0.83)), at: CGPoint(x: w * 0.5, y: h * 0.58))
            }
        }

        // Particles
        for p in fx {
            context.fill(Path(ellipseIn: CGRect(x: p.x - p.size, y: p.y - p.size, width: p.size * 2, height: p.size * 2)),
                         with: .color(p.color.opacity(Double(max(0, p.life)))))
        }

        // Snowflakes
        if editionIdx == 0 {
            for s in snow {
                context.fill(Path(ellipseIn: CGRect(x: s.x - s.radius, y: s.y - s.radius, width: s.radius * 2, height: s.radius * 2)),
                             with: .color(Color.white.opacity(0.82)))
            }
        }
    }
}
