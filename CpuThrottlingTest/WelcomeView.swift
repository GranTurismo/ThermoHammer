import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// WELCOME — what ThermoHammer is and why its numbers can be trusted, on six
// pages: what it is, its five sections, the same work on every device, fair
// scoring, the comparison with the same model and the heat test. The pictures
// are drawn live (a TimelineView per picture, only for the pages in view);
// each page plays its entrance as it slides in, and the pictures lag the
// swipe for depth. Shown on first launch; the "?" in the header opens it again.
// Android's ui/screens/WelcomeScreen.kt, the same pages.
// ─────────────────────────────────────────────────────────────────────────────

private struct WelcomePage {
    let kicker, title, body: String
    let accent: Color
    let art: Int
}

struct WelcomeView: View {
    let onDone: () -> Void
    /// The page it opens at (screenshot tests).
    var first = 0

    @State private var page = 0
    @State private var drag: CGFloat = 0
    @State private var starts: [Int: Date] = [:]  // when each page in view began its entrance (it starts as the page slides in)
    @State private var moves = 0                  // page changes so far: only the latest one tidies up
    @Environment(\.dynamicTypeSize) private var type

    /// "phone", "iPad" or "Mac"; the other Apple devices are never described as anything else (App Store guideline 2.3.10).
    private static let pages: [WelcomePage] = {
        let noun = DS.deviceNoun
        return [
            WelcomePage(kicker: "Welcome to ThermoHammer", title: "The benchmark that tells the truth",
                        body: "One test, the same on every device. It shows how fast yours is, and when it gets too hot to keep up.",
                        accent: Forge.phaseMeasured, art: 0),
            WelcomePage(kicker: "1 of 5 · Five sections", title: "One honest score",
                        body: "We test the processor, memory, graphics, everyday apps and AI, and add them up into one number.",
                        accent: Ramp.at(0.25), art: 1),
            WelcomePage(kicker: "2 of 5 · Same work everywhere", title: "The same test on every device",
                        body: "iPhone, iPad and Mac do exactly the same work, so you can compare any two of them.",
                        accent: Forge.phaseCooldown, art: 2),
            WelcomePage(kicker: "3 of 5 · Fair scoring", title: "A fair score for every \(noun)",
                        body: "Every score is worked out on our server. Only fair runs reach the rankings: a cool \(noun), unplugged, with nothing else running.",
                        accent: Forge.phaseCalibration, art: 3),
            WelcomePage(kicker: "4 of 5 · Compared with your model", title: "Is your \(noun) as fast as it should be?",
                        body: "We compare it with others of its model and with your earlier tests. If it's slower, you find out why.",
                        accent: Ramp.at(0.5), art: 4),
            WelcomePage(kicker: "5 of 5 · Heat test", title: "See when it starts to slow down",
                        body: "The heat test works your \(noun) hard for 5 to 30 minutes and shows when it slows down, and by how much.",
                        accent: Ramp.at(0.68), art: 5),
        ]
    }()
    private var pages: [WelcomePage] { Self.pages }

    private var last: Bool { page == pages.count - 1 }

    private func go(_ to: Int) {
        let target = max(0, min(pages.count - 1, to))
        if starts[target] == nil { starts[target] = Date() }
        withAnimation(.spring(response: 0.48, dampingFraction: 0.86)) { page = target; drag = 0 }
        // once it has come to rest, the pages out of view forget theirs: the next visit replays the entrance
        moves += 1
        let move = moves
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            if move == moves && drag == 0 { starts = starts.filter { $0.key == page } }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, Forge.columnWidth)     // a phone-width column on a Mac or an iPad
            let pos = Double(page) - Double(drag / max(w, 1))
            ZStack {
                Forge.bg.ignoresSafeArea()
                RadialGradient(colors: [pages[page].accent.opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: 0.32),
                               startRadius: 0, endRadius: w * 0.95)
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.5), value: page)
                VStack(spacing: 0) {
                    HStack {
                        Image("HammerMark").resizable().interpolation(.high).frame(width: 28, height: 28)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .accessibilityHidden(true)
                        Text("ThermoHammer").dsTitle(17).lineLimit(1).minimumScaleFactor(0.6)
                        Spacer()
                        if !last {
                            Button(action: onDone) {
                                Text("Skip").dsTitle(16, color: Forge.ink1).fixedSize()
                                    .padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(minHeight: 56)
                    .padding(.leading, DS.pad).padding(.trailing, 8)
                    HStack(spacing: 0) {
                        ForEach(pages.indices, id: \.self) { i in
                            pageView(i, rel: CGFloat(Double(i) - pos), short: geo.size.height < 600)
                                .frame(width: w)
                        }
                    }
                    .frame(width: w, alignment: .leading)
                    .offset(x: -CGFloat(page) * w + drag)
                    // in a window wider than the column (a Mac, an iPad) the pages dissolve at its edges instead of being cut
                    .mask(LinearGradient(stops: geo.size.width > w + 1
                                            ? [.init(color: .clear, location: 0), .init(color: .black, location: 20 / w),
                                               .init(color: .black, location: 1 - 20 / w), .init(color: .clear, location: 1)]
                                            : [.init(color: .black, location: 0), .init(color: .black, location: 1)],
                                         startPoint: .leading, endPoint: .trailing))
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { v in
                                let edge = (page == 0 && v.translation.width > 0) || (last && v.translation.width < 0)
                                drag = edge ? v.translation.width * 0.3 : v.translation.width    // rubber band at the ends
                                let next = page + (v.translation.width < 0 ? 1 : -1)              // comes alive as it slides in
                                if pages.indices.contains(next), starts[next] == nil { starts[next] = Date() }
                            }
                            .onEnded { v in
                                let projected = v.predictedEndTranslation.width
                                if projected < -w * 0.35 || v.translation.width < -w * 0.5 { go(page + 1) }
                                else if projected > w * 0.35 || v.translation.width > w * 0.5 { go(page - 1) }
                                else { go(page) }
                            }
                    )
                    VStack(spacing: 14) {
                        dots(pos: pos)
                            .accessibilityElement()
                            .accessibilityLabel("Page \(page + 1) of \(pages.count)")
                        Button(last ? "Get started" : "Next") { if last { onDone() } else { go(page + 1) } }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 16)
                }
                .frame(width: w)
                .clipped()
            }
        }
        .onAppear {
            // simulator checks: `simctl launch … -welcomePage N` opens on page N
            page = first
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-welcomePage"), i + 1 < args.count, let n = Int(args[i + 1]) {
                page = max(0, min(pages.count - 1, n))
            }
            starts = [page: Date()]
            // checks: `-welcomeTour` steps through the pages on its own, to film the transitions
            if args.contains("-welcomeTour") {
                Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { t in if last { t.invalidate() } else { go(page + 1) } }
            }
        }
    }

    @ViewBuilder
    private func pageView(_ i: Int, rel: CGFloat, short: Bool) -> some View {
        if type.isLarge || short {                         // large text, a very small screen: the page scrolls, the picture keeps its size
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: short ? 8 : 16) {
                    art(i, rel).frame(height: short ? 180 : 300)
                    words(i, rel, title: short ? 26 : 32)
                }
                .padding(.horizontal, DS.pad)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                art(i, rel)
                words(i, rel)
            }
            .padding(.horizontal, DS.pad)
        }
    }

    private func art(_ i: Int, _ rel: CGFloat) -> some View {
        ZStack {
            if abs(rel) < 1.2 {                                   // only the pages in view draw
                WelcomeArt(kind: pages[i].art, start: starts[i] ?? .distantFuture)
                    .aspectRatio(1.1, contentMode: .fit)
                    .frame(maxWidth: 440)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // a little behind the swipe (less than the page's margin), gone by the time it would reach the next page
        .offset(x: -rel * 40)
        .scaleEffect(1 - min(1, abs(rel)) * 0.1)
        .opacity(1 - min(1, abs(rel)))
    }

    private func words(_ i: Int, _ rel: CGFloat, title: CGFloat = 32) -> some View {
        let p = pages[i]
        return VStack(alignment: .leading, spacing: 10) {
            Text(p.kicker).dsTitle(15, color: Ramp.mix(p.accent, Forge.ink0, 0.4)).fixedSize(horizontal: false, vertical: true)
            ScreenTitle(p.title, size: title)
            Text(p.body).dsBody(16)
        }
        .padding(.bottom, 12)
        .offset(x: -rel * 24)
        .opacity(1 - min(1, abs(rel)))
        .accessibilityHidden(i != page)
    }

    private func dots(pos: Double) -> some View {
        HStack(spacing: 6) {
            ForEach(pages.indices, id: \.self) { i in
                let near = max(0, 1 - abs(pos - Double(i)))
                Capsule()
                    .fill(near > 0.5 ? pages[i].accent : Forge.ink2.opacity(0.5))
                    .frame(width: 6 + 18 * near, height: 6)
            }
        }
    }
}

// MARK: - the pictures

private func ease(_ x: Double) -> Double { let c = max(0, min(1, x)); return 1 - pow(1 - c, 3) }
/** Progress of a staggered piece: starts at `from` of the entrance, takes `span`. */
private func stage(_ a: Double, _ from: Double, _ span: Double = 0.35) -> Double { ease((a - from) / span) }

private struct WelcomeArt: View {
    let kind: Int
    let start: Date

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let a = ease(tl.date.timeIntervalSince(start) / 1.6)
            Canvas { ctx, full in
                // drawn for a column this wide; in a smaller place the whole drawing shrinks, so its parts never collide
                let k = min(1, full.width / 354)
                let size = CGSize(width: full.width / k, height: full.height / k)
                ctx.scaleBy(x: k, y: k)
                switch kind {
                case 0: reactor(&ctx, size, t, a)
                case 1: sections(&ctx, size, t, a)
                case 2: sameWork(&ctx, size, t, a)
                case 3: server(&ctx, size, t, a)
                case 4: health(&ctx, size, t, a)
                default: heat(&ctx, size, t, a)
                }
            }
        }
    }

    private func label(_ ctx: inout GraphicsContext, _ s: String, _ at: CGPoint, _ color: Color, _ size: CGFloat,
                       bold: Bool = false, anchor: UnitPoint = .topLeading) {
        ctx.draw(Text(s).font(ThermoFont.fixed(size, weight: bold ? .bold : .semibold)).foregroundColor(color),
                 at: at, anchor: anchor)
    }

    /** The app's mark over a soft glow, the five sections closing a ring around it, a calm pulse every few seconds. */
    private func reactor(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, _ a: Double) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let r = min(size.width, size.height) * 0.36
        let gr = r * 1.1 * (0.95 + 0.05 * sin(t * 1.4))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - gr, y: c.y - gr, width: gr * 2, height: gr * 2)),
                 with: .radialGradient(Gradient(colors: [Forge.glow.opacity(0.30 * a), Forge.glow.opacity(0.08 * a), Forge.glow.opacity(0)]),
                                       center: c, startRadius: 0, endRadius: gr))
        // five sections, one arc each, closing the ring one after another
        let colors = [SectionTint.cpu, SectionTint.mem, SectionTint.gpu, SectionTint.ux, SectionTint.ai]
        let rr = r * 0.92
        var back = Path(); back.addArc(center: c, radius: rr, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
        ctx.stroke(back, with: .color(Forge.ink0.opacity(0.06 * a)), lineWidth: 8)
        for i in 0..<colors.count {
            let p = stage(a, 0.15 + Double(i) * 0.1, 0.35)
            let from = -90 + Double(i) * 72 + 3
            var arc = Path()
            arc.addArc(center: c, radius: rr, startAngle: .degrees(from), endAngle: .degrees(from + 66 * p), clockwise: false)
            ctx.stroke(arc, with: .color(colors[i].opacity(p)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
        let w = t.truncatingRemainder(dividingBy: 3.2) / 3.2
        let sr = rr * (1 + 0.25 * w)
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - sr, y: c.y - sr, width: sr * 2, height: sr * 2)),
                   with: .color(DS.mint.opacity((1 - w) * 0.35 * a)), lineWidth: 1.5)
        let m = r * 0.9 * (0.8 + 0.2 * stage(a, 0, 0.5))
        var inner = ctx
        inner.opacity = a
        inner.clip(to: Path(roundedRect: CGRect(x: c.x - m / 2, y: c.y - m / 2, width: m, height: m), cornerRadius: m * 0.22))
        inner.draw(Image("HammerMark"), in: CGRect(x: c.x - m / 2, y: c.y - m / 2, width: m, height: m))
    }

    /** Five tiles light up one after another, each running its own little workload, the total counting up. */
    private func sections(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, _ a: Double) {
        let names = ["Processor", "Memory", "Graphics", "Everyday", "AI"]
        let colors = [SectionTint.cpu, SectionTint.mem, SectionTint.gpu, SectionTint.ux, SectionTint.ai]
        let gap: CGFloat = 10
        let tileW = (size.width - gap * 2) / 3, tileH = (size.height * 0.72 - gap) / 2
        for i in 0..<names.count {
            let p = stage(a, Double(i) * 0.09, 0.4)
            // three on the first row, the rest centred under them
            let inRow = min(3, names.count - i / 3 * 3)
            let x = CGFloat(3 - inRow) * (tileW + gap) / 2 + CGFloat(i % 3) * (tileW + gap)
            let y = CGFloat(i / 3) * (tileH + gap) + (1 - p) * 30
            let rect = CGRect(x: x, y: y, width: tileW, height: tileH)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 14), with: .color(Forge.surface.opacity(p)))
            ctx.stroke(Path(roundedRect: rect, cornerRadius: 14), with: .color(colors[i].opacity(0.55 * p)), lineWidth: 1)
            label(&ctx, names[i], CGPoint(x: x + 12, y: y + 10), colors[i].opacity(p), 13)
            let bars = 7
            let bw = (tileW - 24) / (CGFloat(bars) * 1.6)
            for b in 0..<bars {
                let h = (0.25 + 0.75 * (0.5 + 0.5 * sin(t * (2.2 + Double(i) * 0.3) + Double(b) * 0.9 + Double(i)))) * tileH * 0.42 * p
                ctx.fill(Path(roundedRect: CGRect(x: x + 12 + CGFloat(b) * bw * 1.6, y: y + tileH - 12 - h, width: bw, height: h), cornerRadius: bw / 2),
                         with: .color(colors[i].opacity(0.8 * p)))
            }
        }
        let total = Int(30026 * stage(a, 0.45, 0.55))
        let ty = size.height * 0.80
        label(&ctx, "Your score", CGPoint(x: 0, y: ty - 3), Forge.ink1, 13)
        ctx.draw(Text(DS.points(total)).font(ThermoFont.fixed(32, weight: .semibold)).monospacedDigit().foregroundColor(Forge.ink0),
                 at: CGPoint(x: 0, y: ty + 13), anchor: .topLeading)
    }

    /** The same packets, in the same order, flowing from one test into an iPhone, an iPad and a Mac
     *  (no other platforms named in the Apple apps: App Store guideline 2.3.10). */
    private func sameWork(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, _ a: Double) {
        let packet = [SectionTint.cpu, SectionTint.mem, SectionTint.gpu, SectionTint.ux, SectionTint.ai]
        let src = CGPoint(x: size.width / 2, y: size.height * 0.12)
        let chip = CGRect(x: src.x - 62, y: src.y - 16, width: 124, height: 32)
        ctx.fill(Path(roundedRect: chip, cornerRadius: 10), with: .color(Forge.surface))
        ctx.stroke(Path(roundedRect: chip, cornerRadius: 10), with: .color(Forge.phaseCooldown.opacity(0.6)), lineWidth: 1)
        label(&ctx, "One test", src, Forge.phaseCooldown, 13, anchor: .center)
        let devY = size.height * 0.62
        let xs = [size.width * 0.17, size.width * 0.5, size.width * 0.83]
        let names = ["iPhone", "iPad", "Mac"]
        for k in 0..<3 {
            let p = stage(a, 0.1 + Double(k) * 0.12, 0.45)
            let x = xs[k]
            let p0 = CGPoint(x: src.x, y: src.y + 16), p3 = CGPoint(x: x, y: devY - 58)
            let c1 = CGPoint(x: src.x, y: src.y + 70), c2 = CGPoint(x: x, y: p3.y - 70)
            var path = Path(); path.move(to: p0); path.addCurve(to: p3, control1: c1, control2: c2)
            ctx.stroke(path, with: .color(Forge.ink2.opacity(0.35 * p)), lineWidth: 1.5)
            for j in packet.indices {
                let u = (t * 0.32 + Double(j) / Double(packet.count)).truncatingRemainder(dividingBy: 1)
                let m = 1 - u
                let px = m * m * m * p0.x + 3 * m * m * u * c1.x + 3 * m * u * u * c2.x + u * u * u * p3.x
                let py = m * m * m * p0.y + 3 * m * m * u * c1.y + 3 * m * u * u * c2.y + u * u * u * p3.y
                ctx.fill(Path(roundedRect: CGRect(x: px - 4, y: py - 4, width: 8, height: 8), cornerRadius: 2),
                         with: .color(packet[j].opacity(p * (0.4 + 0.6 * sin(u * .pi)))))
            }
            device(&ctx, k, CGPoint(x: x, y: devY), p)
            label(&ctx, names[k], CGPoint(x: x, y: devY + 72), Forge.ink1.opacity(p), 13, anchor: .center)
            // the same work done on every one: a tick on each screen
            let done = stage(a, 0.55 + Double(k) * 0.08, 0.35), r = 13 * done
            let c = CGPoint(x: x, y: devY - (k == 2 ? 6 : 0))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(DS.mint.opacity(done)))
            var tick = Path()
            tick.move(to: CGPoint(x: c.x - 5, y: c.y)); tick.addLine(to: CGPoint(x: c.x - 1, y: c.y + 4)); tick.addLine(to: CGPoint(x: c.x + 6, y: c.y - 4))
            ctx.stroke(tick, with: .color(Forge.surface.opacity(done)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
    }

    /// 0 iPhone, 1 iPad, 2 Mac.
    private func device(_ ctx: inout GraphicsContext, _ kind: Int, _ c: CGPoint, _ p: Double) {
        let col = Forge.ink1.opacity(0.8 * p)
        if kind < 2 {
            let w: CGFloat = kind == 0 ? 54 : 84
            let r = CGRect(x: c.x - w / 2, y: c.y - 56, width: w, height: 112)
            ctx.fill(Path(roundedRect: r, cornerRadius: kind == 0 ? 12 : 9), with: .color(Forge.surface.opacity(p)))
            ctx.stroke(Path(roundedRect: r, cornerRadius: kind == 0 ? 12 : 9), with: .color(col), lineWidth: 1.5)
            if kind == 0 { ctx.fill(Path(roundedRect: CGRect(x: c.x - 9, y: r.minY + 6, width: 18, height: 5), cornerRadius: 3), with: .color(col)) }
            else { ctx.fill(Path(ellipseIn: CGRect(x: c.x - 2, y: r.minY + 4.5, width: 4, height: 4)), with: .color(col)) }
        } else {
            let r = CGRect(x: c.x - 46, y: c.y - 36, width: 92, height: 60)
            ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Forge.surface.opacity(p)))
            ctx.stroke(Path(roundedRect: r, cornerRadius: 6), with: .color(col), lineWidth: 1.5)
            ctx.fill(Path(roundedRect: CGRect(x: r.minX - 10, y: r.maxY + 2, width: r.width + 20, height: 5), cornerRadius: 3), with: .color(col))
        }
    }

    /** Raw results leave the phone signed, the server scores them, and only clean runs pass its checks. */
    private func server(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, _ a: Double) {
        let phone = CGPoint(x: size.width * 0.16, y: size.height * 0.34)
        let srv = CGPoint(x: size.width * 0.84, y: size.height * 0.34)
        device(&ctx, 0, phone, a)
        for u in 0..<3 {
            let r = CGRect(x: srv.x - 38, y: srv.y - 46 + CGFloat(u) * 32, width: 76, height: 26)
            ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Forge.surface.opacity(a)))
            ctx.stroke(Path(roundedRect: r, cornerRadius: 6), with: .color(Forge.phaseCalibration.opacity(0.6 * a)), lineWidth: 1)
            for l in 0..<3 {
                let on = sin(t * 5 + Double(u) * 1.7 + Double(l) * 2.3) > 0.2
                ctx.fill(Path(ellipseIn: CGRect(x: r.minX + 9.5 + CGFloat(l) * 9, y: r.minY + 10.5, width: 5, height: 5)),
                         with: .color((on ? Forge.phaseMeasured : Forge.ink2).opacity(a)))
            }
        }
        let y = phone.y
        var line = Path(); line.move(to: CGPoint(x: phone.x + 36, y: y)); line.addLine(to: CGPoint(x: srv.x - 46, y: y))
        ctx.stroke(line, with: .color(Forge.ink2.opacity(0.4 * a)),
                   style: StrokeStyle(lineWidth: 1.5, dash: [4, 4], dashPhase: CGFloat(-t * 20)))
        for j in 0..<3 {
            let u = (t * 0.45 + Double(j) / 3).truncatingRemainder(dividingBy: 1)
            let x = phone.x + 36 + u * (srv.x - phone.x - 82)
            ctx.fill(Path(roundedRect: CGRect(x: x - 9, y: y - 6, width: 18, height: 12), cornerRadius: 3),
                     with: .color(Forge.phaseCalibration.opacity(a * sin(u * .pi))))
        }
        let lc = CGPoint(x: size.width / 2, y: y - 22)
        var shackle = Path()
        shackle.addArc(center: CGPoint(x: lc.x, y: lc.y - 4), radius: 7, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        ctx.stroke(shackle, with: .color(Forge.phaseCalibration.opacity(a)), lineWidth: 2)
        ctx.fill(Path(roundedRect: CGRect(x: lc.x - 10, y: lc.y - 4, width: 20, height: 15), cornerRadius: 3), with: .color(Forge.phaseCalibration.opacity(a)))
        label(&ctx, "Scored on our server", CGPoint(x: size.width / 2, y: y + 24), Forge.ink1.opacity(a), 12, anchor: .center)
        let checks = ["Unplugged", "Started cool", "Nothing else running", "No power saving"]
        for (i, text) in checks.enumerated() {
            let p = stage(a, 0.3 + Double(i) * 0.13, 0.3)
            let cy = size.height * 0.62 + CGFloat(i) * 26
            let x0 = size.width * 0.18
            ctx.fill(Path(roundedRect: CGRect(x: x0, y: cy - 10, width: size.width * 0.64, height: 21), cornerRadius: 7), with: .color(Forge.surface.opacity(p)))
            let ok = p >= 1
            ctx.fill(Path(ellipseIn: CGRect(x: x0 + 8, y: cy - 6, width: 12, height: 12)), with: .color((ok ? Forge.phaseMeasured : Forge.ink2).opacity(p)))
            if ok {
                var tick = Path()
                tick.move(to: CGPoint(x: x0 + 11, y: cy)); tick.addLine(to: CGPoint(x: x0 + 13.5, y: cy + 2.5)); tick.addLine(to: CGPoint(x: x0 + 17.5, y: cy - 2.5))
                ctx.stroke(tick, with: .color(Forge.surface), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
            label(&ctx, text, CGPoint(x: x0 + 28, y: cy), (ok ? Forge.ink0 : Forge.ink2).opacity(p), 12, anchor: .leading)
        }
    }

    /** Other units of the model pile up into a curve; this phone's marker slides in and the reason appears. */
    private func health(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, _ a: Double) {
        let base = size.height * 0.62, h = size.height * 0.42
        func curve(_ x: Double) -> Double { exp(-((x - 0.55) * (x - 0.55)) / (2 * 0.12 * 0.12)) }
        let grow = stage(a, 0, 0.5)
        for i in 0..<70 {
            let u = (Double(i) * 0.6180339).truncatingRemainder(dividingBy: 1)
            let col = Int(curve(u) * 9)
            let stack = (i * 7) % (col + 1)
            let fall = stage(a, 0.02 * Double(i % 25), 0.3)
            let dy = base - 6 - CGFloat(stack) * 9 * max(0.15, curve(u)) - (1 - fall) * 120
            ctx.fill(Path(ellipseIn: CGRect(x: u * size.width - 2.6, y: dy - 2.6, width: 5.2, height: 5.2)), with: .color(Forge.ink1.opacity(0.35 * fall)))
        }
        var area = Path(); area.move(to: CGPoint(x: 0, y: base))
        for k in 0...100 { let x = Double(k) / 100; area.addLine(to: CGPoint(x: x * size.width, y: base - curve(x) * h * grow)) }
        area.addLine(to: CGPoint(x: size.width, y: base)); area.closeSubpath()
        ctx.fill(area, with: .linearGradient(Gradient(colors: [DS.mint.opacity(0.26), DS.mint.opacity(0)]),
                                             startPoint: CGPoint(x: 0, y: base - h), endPoint: CGPoint(x: 0, y: base)))
        ctx.fill(Path(CGRect(x: 0.47 * size.width, y: base - h, width: 0.16 * size.width, height: h)), with: .color(DS.mint.opacity(0.12 * grow)))
        var med = Path(); med.move(to: CGPoint(x: 0.55 * size.width, y: base - h * 1.05)); med.addLine(to: CGPoint(x: 0.55 * size.width, y: base))
        ctx.stroke(med, with: .color(Forge.ink0.opacity(0.6 * grow)), lineWidth: 1.5)
        label(&ctx, "Typical", CGPoint(x: 0.55 * size.width, y: base - h * 1.12), Forge.ink1.opacity(grow), 13, anchor: .center)
        var axis = Path(); axis.move(to: CGPoint(x: 0, y: base)); axis.addLine(to: CGPoint(x: size.width, y: base))
        ctx.stroke(axis, with: .color(Forge.ink2), lineWidth: 1)
        let you = 0.08 + (0.36 - 0.08) * stage(a, 0.45, 0.4) + 0.004 * sin(t * 2)
        let ux = you * size.width
        let accent = Ramp.at(0.5)
        var stem = Path(); stem.move(to: CGPoint(x: ux, y: base - h * 0.6)); stem.addLine(to: CGPoint(x: ux, y: base))
        ctx.stroke(stem, with: .color(accent), lineWidth: 2)
        ctx.fill(Path(ellipseIn: CGRect(x: ux - 6, y: base - h * 0.6 - 6, width: 12, height: 12)), with: .color(accent))
        label(&ctx, "You · 86%", CGPoint(x: ux, y: base - h * 0.6 - 17), DS.amber, 13, bold: true, anchor: .center)
        let r = stage(a, 0.8, 0.25)
        let box = CGRect(x: 0, y: base + 18 + (1 - r) * 12, width: size.width, height: 54)
        ctx.fill(Path(roundedRect: box, cornerRadius: 14), with: .color(Forge.surface.opacity(r)))
        ctx.stroke(Path(roundedRect: box, cornerRadius: 14), with: .color(accent.opacity(0.5 * r)), lineWidth: 1)
        label(&ctx, "Graphics 18% slower than others", CGPoint(x: 14, y: box.minY + 8), DS.emberText.opacity(r), 13, bold: true)
        label(&ctx, "It got too hot. Let it cool down first.", CGPoint(x: 14, y: box.minY + 28), Forge.ink1.opacity(r), 13)
    }

    /** Temperature climbs; performance holds, then sags at the onset — drawn as it happens, over and over. */
    private func heat(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, _ a: Double) {
        let top = size.height * 0.1, bottom = size.height * 0.78
        for g in 0...4 {
            var l = Path(); let y = top + (bottom - top) * CGFloat(g) / 4
            l.move(to: CGPoint(x: 0, y: y)); l.addLine(to: CGPoint(x: size.width, y: y))
            ctx.stroke(l, with: .color(Forge.hairline), lineWidth: 1)
        }
        let sweep = min(1, t.truncatingRemainder(dividingBy: 7) / 6)
        let onset = 0.42
        func perf(_ x: Double) -> Double { x < onset ? 0.92 - 0.02 * sin(x * 30) : 0.92 - 0.34 * (1 - exp(-(x - onset) * 6)) - 0.02 * sin(x * 30) }
        func temp(_ x: Double) -> Double { 0.15 + 0.7 * (1 - exp(-x * 3.2)) }
        let n = max(1, Int(120 * sweep * a))
        var tp = Path(), pp = Path()
        for k in 0...n {
            let x = Double(k) / 120
            let px = x * size.width
            let ty = bottom - temp(x) * (bottom - top), py = bottom - perf(x) * (bottom - top)
            if k == 0 { tp.move(to: CGPoint(x: px, y: ty)); pp.move(to: CGPoint(x: px, y: py)) }
            else { tp.addLine(to: CGPoint(x: px, y: ty)); pp.addLine(to: CGPoint(x: px, y: py)) }
        }
        ctx.stroke(tp, with: .color(DS.ember), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 4]))
        ctx.stroke(pp, with: .color(Forge.phaseMeasured), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        if sweep > onset {
            let ox = onset * size.width
            var m = Path(); m.move(to: CGPoint(x: ox, y: top)); m.addLine(to: CGPoint(x: ox, y: bottom))
            ctx.stroke(m, with: .color(DS.ember.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            label(&ctx, "Slows down at 4:12", CGPoint(x: ox + 6, y: top + 2), DS.emberText, 13, bold: true)
        }
        label(&ctx, "Speed", CGPoint(x: 0, y: bottom + 12), Ramp.mix(DS.teal, Forge.ink0, 0.15), 13, bold: true)
        label(&ctx, "Temperature", CGPoint(x: size.width * 0.5, y: bottom + 12), DS.emberText, 13, bold: true)
    }
}
